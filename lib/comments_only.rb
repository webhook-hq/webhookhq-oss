require "open3"
require "prism"

# Tells whether a branch changed nothing but comments, as evidence that a documentation pull
# request (the TomDoc conversions, #20) didn't change behaviour. Each changed Ruby file's syntax
# tree is compared without comments, positions or layout; any other change counts: code, a
# string or heredoc, a magic comment (frozen_string_literal, encoding), the __END__ section, an
# added, deleted or renamed file, a file mode, or a file that isn't Ruby. Plain Ruby, no Rails.
module CommentsOnly
  Error = Class.new(StandardError)

  # Magic comments change what the code means, so they're compared like code.
  MAGIC_COMMENTS = /\A(?:frozen[-_]string[-_]literal|encoding|coding|warn[-_]indent|shareable[-_]constant[-_]value)\z/i

  # Conversions remove their files from this list (lib/conventions.rb), the one change besides
  # comments allowed; adding to it isn't.
  PENDING_FILE = "lib/conventions.rb"
  PENDING_LIST = /(TOMDOC_PENDING = %w\[)(.*?)(\])/m

  module_function

  # Public: Lists what a branch changed besides comments, from where it left the base to its
  # last commit (uncommitted changes don't count).
  #
  # base - The String revision the branch started from, such as "main".
  # root - The String path of the git checkout (default: the current directory).
  #
  # Examples
  #
  #   CommentsOnly.problems("main")
  #   # => ["app/models/share.rb: code changed", "docs/FEATURES.md: not a Ruby file"]
  #
  # Returns an Array of Strings, one per file, empty when only comments changed.
  # Raises CommentsOnly::Error if base isn't a revision or git fails.
  def problems(base, root: Dir.pwd)
    from = git(root, "merge-base", base, "HEAD").strip
    changes = git(root, "diff", "--raw", "-z", "--no-renames", "--no-abbrev", from, "HEAD").split("\0")
    changes.each_slice(2).map { |info, path| [ path, problem(root, info, path) ] }.sort.map { |path, text| "#{path}: #{text}" if text }.compact
  end

  # Public: Tells whether two versions of a Ruby file are the same code once comments, positions
  # and layout are left out.
  #
  # before - The String source of the old version.
  # after  - The String source of the new version.
  #
  # Examples
  #
  #   CommentsOnly.same_code?("x = 1\n", "# One.\nx = 1 # still one\n")
  #   # => true
  #
  # Returns true if they're the same code, false if not or if either doesn't parse.
  def same_code?(before, after)
    old_tree, new_tree = [ before, after ].map { |source| Prism.parse(source) }
    return false unless old_tree.success? && new_tree.success?

    fingerprint(old_tree) == fingerprint(new_tree)
  end

  # Internal: Says what's wrong with one changed file, from a git diff --raw line.
  #
  # root - The String path of the git checkout.
  # info - The String ":old_mode new_mode old_sha new_sha status" part of the line.
  # path - The String path of the file.
  #
  # Returns a String, or nil when only comments changed.
  def problem(root, info, path)
    old_mode, new_mode, old_sha, new_sha, status = info.delete_prefix(":").split
    case status
    when "A" then "added"
    when "D" then "deleted"
    else
      if status != "M" || old_mode != new_mode then "mode changed"
      elsif !path.end_with?(".rb") then "not a Ruby file"
      else code_problem(path, git(root, "cat-file", "blob", old_sha), git(root, "cat-file", "blob", new_sha))
      end
    end
  end

  # Internal: Compares two versions of a Ruby file, letting the pending TomDoc list shrink.
  #
  # path   - The String path of the file.
  # before - The String source of the old version.
  # after  - The String source of the new version.
  #
  # Returns a String, or nil when only comments changed.
  def code_problem(path, before, after)
    old_list, new_list = [ before, after ].map { |source| source[PENDING_LIST, 2]&.split }
    if path == PENDING_FILE && old_list && new_list
      return "adds to Conventions::TOMDOC_PENDING" unless (new_list - old_list).empty?

      before, after = [ before, after ].map { |source| source.sub(PENDING_LIST, '\\1\\3') }
    end
    "code changed" unless same_code?(before, after)
  end

  # Internal: Picks the parts of a parse result that decide what the code does.
  #
  # result - The Prism::ParseResult of a file.
  #
  # Returns an Array that is equal for files with the same code.
  def fingerprint(result)
    magic = result.magic_comments.map { |comment| [ comment.key, comment.value ] }.select { |key, _| key.match?(MAGIC_COMMENTS) }
    [ shape(result.value), magic, result.data_loc&.slice ]
  end

  # Internal: Turns a node into plain values: its class, its flags (but not the one marking a new
  # line, and so safe navigation and exclusive ranges still count) and its fields, without node
  # ids or locations.
  #
  # value - The Prism::Node, an Array of them, or a field's plain value.
  #
  # Returns an Array for a node or a list, otherwise the value itself.
  def shape(value)
    case value
    when Prism::Node
      fields = value.deconstruct_keys(nil).except(:node_id).reject { |key, field| key.end_with?("_loc") || field.is_a?(Prism::Location) }
      [ value.class, value.send(:flags) & ~Prism::NodeFlags::NEWLINE, fields.transform_values { |field| shape(field) } ]
    when Array then value.map { |item| shape(item) }
    else value
    end
  end

  def git(root, *args)
    output, error, status = Open3.capture3("git", "-C", root, *args, binmode: true)
    raise Error, "git #{args.join(" ")}: #{error.strip}" unless status.success?

    output
  end
end

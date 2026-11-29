require "rails_helper"
require "comments_only"

RSpec.describe CommentsOnly do
  describe ".same_code?" do
    original = <<~RUBY
      class Share
        # Builds the link.
        def link(token) = "https://app.webhookhq.test/share/\#{token&.strip}"

        def message
          <<~TEXT
            Hello

            there
          TEXT
        end
      end
    RUBY

    {
      "a comment changed, added, moved or removed" => original.sub("# Builds the link.", "# Public: Builds the link.\n  #\n  # Returns a String.")
        .sub("def message", "# The email text.\n  def message # trailing"),
      "a first comment shaped like a magic comment" => "# Public: A link to shared events.\n#{original}",
      "a block comment" => "=begin\nOld notes.\n=end\n#{original}",
      "indentation and blank lines outside strings" => original.sub("\n\n", "\n\n\n").gsub("  def", "    def")
    }.transform_values { |changed| [ original, changed ] }.each do |change, (before, after)|
      it("accepts #{change}") { expect(described_class.same_code?(before, after)).to be true }
    end

    {
      "a changed method" => original.sub("(token)", "(token, expires_in)"),
      "safe navigation dropped" => original.sub("token&.strip", "token.strip"),
      "a changed string" => original.sub("/share/", "/shares/"),
      "a blank line inside a heredoc" => original.sub("Hello\n\n", "Hello\n"),
      "a frozen_string_literal comment" => "# frozen_string_literal: true\n\n#{original}",
      "an encoding comment" => "# encoding: ascii-8bit\n#{original}",
      "a commented-out line of code" => original.sub("def link", "# def link"),
      "an added __END__ section" => "#{original}__END__\nnew data\n",
      "code that doesn't parse" => original.sub("end\nend", "end")
    }.transform_values { |changed| [ original, changed ] }.each do |change, (before, after)|
      it("rejects #{change}") { expect(described_class.same_code?(before, after)).to be false }
    end
  end

  describe ".problems" do
    let(:repo) { Pathname(Dir.mktmpdir) }

    before do
      git "init", "--quiet", "--initial-branch=main"
      write "app/models/share.rb", "class Share\n  # Builds the link.\n  def link = url\nend\n"
      write "app/models/bin.rb", "class Bin\nend\n"
      write "README.md", "Hi\n"
      commit
      git "switch", "--quiet", "-c", "agent/22-tomdoc"
    end

    after { FileUtils.rm_rf(repo) }

    def git(*args)
      system("git", "-C", repo.to_s, "-c", "user.name=Spec", "-c", "user.email=spec@example.com", "-c", "commit.gpgsign=false",
        "-c", "core.hooksPath=/dev/null", *args, exception: true, out: File::NULL, err: File::NULL)
    end

    def write(path, content)
      repo.join(path).dirname.mkpath
      repo.join(path).write(content)
    end

    def commit
      git "add", "--all"
      git "commit", "--quiet", "--allow-empty", "-m", "change"
    end

    def problems = described_class.problems("main", root: repo.to_s)

    it "passes a branch that changed only comments, over several commits" do
      write "app/models/share.rb", "class Share\n  # Public: Builds the link.\n  def link = url\nend\n"
      commit
      write "app/models/share.rb", "# A link to a shared event.\nclass Share\n  # Public: Builds the link.\n  #\n  # Returns a String.\n  def link = url\nend\n"
      commit

      expect(problems).to eq []
    end

    it "lists every file that changed more than comments" do
      write "app/models/share.rb", "class Share\n  # Builds the link.\n  def link = path\nend\n"
      { "app/models/token.rb" => "# A token.\n", "docs/FEATURES.md" => "# Features\n" }.each { |path, content| write path, content }
      repo.join("app/models/bin.rb").delete
      commit

      expect(problems).to eq [ "app/models/bin.rb: deleted", "app/models/share.rb: code changed", "app/models/token.rb: added", "docs/FEATURES.md: added" ]
    end

    it "flags a changed file mode and a file that isn't Ruby" do
      repo.join("app/models/bin.rb").chmod(0o755)
      write "README.md", "Hello\n"
      commit

      expect(problems).to eq [ "README.md: not a Ruby file", "app/models/bin.rb: mode changed" ]
    end

    context "with the pending TomDoc list" do
      def pending_list(files, code = "") = "module Conventions\n  TOMDOC_PENDING = %w[\n    #{files.join("\n    ")}\n  ].freeze\n#{code}end\n"

      def convert(files, code = "")
        write "lib/conventions.rb", pending_list(files, code)
        commit
        problems
      end

      before do
        git "switch", "--quiet", "main"
        write "lib/conventions.rb", pending_list(%w[app/models/bin.rb app/models/share.rb])
        commit
        git "switch", "--quiet", "-c", "agent/23-tomdoc"
      end

      it "lets a conversion remove files from it, but not add to it or change other code" do
        results = [ convert(%w[app/models/share.rb]), convert(%w[app/models/share.rb app/models/token.rb]), convert(%w[app/models/share.rb], "  X = 1\n") ]

        expect(results).to eq [ [], [ "lib/conventions.rb: adds to Conventions::TOMDOC_PENDING" ], [ "lib/conventions.rb: code changed" ] ]
      end
    end

    it "compares with where the branch started, so later changes on the base don't count" do
      git "switch", "--quiet", "main"
      write "app/models/bin.rb", "class Bin\n  def slug = id\nend\n"
      commit
      git "switch", "--quiet", "agent/22-tomdoc"

      expect(problems).to eq []
    end

    it "raises when the base isn't a revision" do
      expect { described_class.problems("nope", root: repo.to_s) }.to raise_error(CommentsOnly::Error, /nope/)
    end

    def script(*args)
      output, status = Open3.capture2e(RbConfig.ruby, Rails.root.join("script/comments_only").to_s, *args, chdir: repo.to_s)
      [ output.lines.last.to_s.strip, status.exitstatus ]
    end

    it "exits 0 from script/comments_only when only comments changed" do
      write "app/models/bin.rb", "# A bin.\nclass Bin\nend\n"
      commit

      expect(script("main")).to eq [ "Comments only: nothing but comments changed since main", 0 ]
    end

    it "exits 1 from script/comments_only when more changed, or the base is unknown" do
      write "app/models/bin.rb", "# A bin.\nclass Bin\n  def slug = id\nend\n"
      commit

      expect([ script("main"), script("nope").last ]).to eq [ [ "Comments only: 1 file changes more than comments", 1 ], 1 ]
    end
  end
end

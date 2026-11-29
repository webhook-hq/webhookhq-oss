# Checks the project conventions from CLAUDE.md that RuboCop and the specs don't: tokens instead of
# hard-coded colours, WHQ_ variables read through WhqEnv, pure React components, prefixed Stimulus
# controllers, tenant-scoped queries, the decisions index. Plain Ruby, no Rails, so
# bin/conventions runs in well under a second.
#
# A line can opt out of one rule with a comment naming it: `conventions:allow <rule>`.
require "digest"
require "prism"

module Conventions
  Violation = Data.define(:rule, :path, :line, :message) do
    def to_s = "#{path}:#{line}: #{rule}: #{message}"
  end

  # Names read by Rails, Puma or Bundler under fixed names, and set by CI.
  TOOL_VARIABLES = %w[
    RAILS_ENV PORT RAILS_MAX_THREADS RAILS_LOG_LEVEL WEB_CONCURRENCY SOLID_QUEUE_IN_PUMA TZ
    SECRET_KEY_BASE_DUMMY BUNDLE_GEMFILE PIDFILE CI BINDING
  ].freeze

  # A rule matched line by line, comments left out: files (globs), skip (globs), a pattern and the message.
  LineRule = Data.define(:name, :files, :skip, :pattern, :message) do
    def initialize(skip: [], **) = super
  end

  # Public: Matches a view line that references a Stimulus controller without the allowed prefix:
  # in data-controller or data-action (attributes or ERB data hashes), or in its target, value,
  # param and class attributes. turbo-mount-<component> controllers keep the library's names.
  #
  # prefix - The String prefix every identifier must start with ("whq").
  #
  # Examples
  #
  #   Conventions.unprefixed_stimulus("whq").match?(%(data-controller="clipboard")) # => true
  #   Conventions.unprefixed_stimulus("whq").match?(%(data-controller="whq-clipboard")) # => false
  #
  # Returns a Regexp.
  def self.unprefixed_stimulus(prefix)
    other = /(?!(?:#{prefix}|turbo-mount)-)/
    other_key = /(?!(?:#{prefix}|turbo_mount)_)/
    token = /["'](?:[^"']*\s)?/
    Regexp.union(
      /\bcontroller(?:=|:\s*)#{token}#{other}[a-z]/,
      /\baction(?:=|:\s*)#{token}(?:[\w:.@-]+->)?#{other}[a-z][\w-]*#/,
      /\bdata-#{other}[a-z][\w-]*-(?:target|value|param|class)=/,
      /(?<![\w:])#{other_key}[a-z][a-z_]*_(?:target|value|param):\s/
    )
  end

  LINE_RULES = [
    LineRule.new(
      name: "inline-style",
      files: %w[app/views/**/*.erb],
      skip: %w[app/views/layouts/mailer.* app/views/**/*mailer/**/*],
      pattern: /(?<![\w-])style(\s*=\s*["']|:\s*["'])/,
      message: "no inline styles in views; add a wh- class built from --wh-* tokens"
    ),
    LineRule.new(
      name: "hard-coded-colour",
      files: %w[app/javascript/**/*.{css,js,jsx,ts,tsx}],
      skip: %w[app/javascript/styles/shared/tokens.css],
      pattern: /(?<![\w.&#-])#(?:\h{8}|\h{6}|\h{3,4})\b|\b(?:rgba?|hsla?)\(/,
      message: "use a --wh-* token (or theme.useToken() in components); colours come from theme.json"
    ),
    LineRule.new(
      name: "tailwind-apply",
      files: %w[app/javascript/styles/**/*.css],
      pattern: /@apply\b/,
      message: "reusable styles are plain CSS classes, never Tailwind @apply"
    ),
    LineRule.new(
      name: "env-prefix",
      files: %w[app/**/*.{rb,erb,rake} config/**/*.{rb,yml} lib/**/*.{rb,rake} bin/*],
      skip: %w[config/whq_env.rb],
      pattern: /\bENV(?:\[|\.fetch\(|\.key\?\()\s*["'](?!(?:#{TOOL_VARIABLES.join("|")})["'])/,
      message: "app variables are WHQ_<NAME>, read with WhqEnv.fetch or WhqEnv.secret (config/whq_env.rb)"
    ),
    LineRule.new(
      name: "rails-credentials",
      files: %w[app/**/*.{rb,erb} config/**/*.{rb,yml} lib/**/*.rb],
      pattern: /Rails\.application\.credentials/,
      message: "there are no Rails credentials; secrets come from WHQ_ variables (WhqEnv.secret)"
    ),
    LineRule.new(
      name: "tenant-scope",
      files: %w[app/controllers/**/*.rb],
      pattern: /\bOrganization\.(?:find|find_by|find_by!|where|all)\b/,
      message: "load organizations through current_user.memberships (current_organization), never Organization.find"
    ),
    LineRule.new(
      name: "static-component-import",
      files: %w[app/javascript/{entrypoints,controllers,lib}/**/*.{js,jsx,ts,tsx}],
      pattern: /^\s*import\b[^(]*\bfrom\s+["'][^"']*\/components\//,
      message: "components are lazy-loaded; a static import pulls React and Ant Design into the main bundle"
    ),
    LineRule.new(
      name: "pure-component",
      files: %w[app/javascript/components/**/*.{js,jsx,ts,tsx}],
      pattern: /\bfetch\(|\bTurbo\.visit\b|\bwindow\.location\b|\bXMLHttpRequest\b|csrf/i,
      message: "components are pure UI; requests and navigation belong in the component's Stimulus controller"
    ),
    LineRule.new(
      name: "stimulus-prefix",
      files: %w[app/views/**/*.erb],
      pattern: unprefixed_stimulus("whq"),
      message: "app Stimulus controllers are whq-<name> (app/javascript/controllers/whq_<name>_controller.js)"
    )
  ].freeze

  # Every migration that has been merged, with its digest (migrations_locked). Production runs a
  # migration once and never looks at its file again, so a locked file never changes.
  MIGRATIONS_LOCK = "db/migrations.lock"

  # The folders whose migrations are locked.
  MIGRATION_FOLDERS = %w[db/migrate db/audit_migrate].freeze

  # Stimulus controller folders and the prefix their files carry (stimulus_files_prefixed).
  STIMULUS_FOLDERS = {
    "app/javascript/controllers" => "whq_"
  }.freeze

  # Ruby files whose documentation comments follow TomDoc (tomdoc_returns).
  TOMDOC_FILES = %w[app/**/*.rb lib/**/*.rb config/**/*.rb].freeze

  # Methods Ruby makes private on its own.
  ALWAYS_PRIVATE = %i[initialize initialize_copy initialize_clone initialize_dup respond_to_missing?].freeze

  # Calls that change the visibility of the methods after them, or of the methods they name.
  VISIBILITY_CALLS = %i[public private protected module_function private_class_method public_class_method].freeze

  # Comment lines that are instructions to a tool, not documentation.
  DIRECTIVE = /\A\s*#\s*(?:rubocop:|conventions:allow\b|frozen_string_literal:|typed:)/

  module_function

  # Public: Checks a project against every convention.
  #
  # root - The String path of the project (default: the current directory).
  #
  # Examples
  #
  #   Conventions.check.map(&:to_s)
  #   # => ["app/views/pages/show.html.erb:2: inline-style: no inline styles in views; ..."]
  #
  # Returns an Array of Violations, empty when the project follows the conventions.
  def check(root = Dir.pwd)
    Dir.chdir(root) do
      LINE_RULES.flat_map { |rule| check_lines(rule) } +
        stylesheets_imported + env_example_complete + decisions_indexed +
        stimulus_files_prefixed + migrations_locked + tomdoc_returns
    end
  end

  # Public: Checks that each Stimulus controller file carries its folder's prefix, so its
  # identifier shows it's the app's (whq-). Controllers in
  # controllers/turbo_mount/ keep turbo-mount's names.
  #
  # Returns an Array of Violations.
  def stimulus_files_prefixed
    STIMULUS_FOLDERS.flat_map do |folder, prefix|
      Dir["#{folder}/**/*_controller.js"].sort.filter_map do |path|
        next if path.start_with?("#{folder}/turbo_mount/") || File.basename(path).start_with?(prefix)

        Violation.new("stimulus-prefix", path, 1, "name it #{prefix}#{File.basename(path)}, so it registers as #{prefix.tr("_", "-")}<name>")
      end
    end
  end

  # Public: Checks that migrations already merged are unchanged and that each new one is listed in
  # db/migrations.lock and runs after them. Production records a migration as run and never reads
  # its file again: an edited migration changes structure.sql and the specs, but never production.
  #
  # Examples
  #
  #   Conventions.migrations_locked.map(&:to_s)
  #   # => ["db/migrate/20261026100004_create_memberships.rb:1: migrations-locked: this migration has run ..."]
  #
  # Returns an Array of Violations.
  def migrations_locked
    return [] unless File.exist?(MIGRATIONS_LOCK)

    locked = File.readlines(MIGRATIONS_LOCK).filter_map { |line| line.split.reverse if line.match?(/\A\h+\s+\S/) }.to_h
    latest = locked.keys.map { |path| File.basename(path)[/\A\d+/] }.max.to_s
    files = MIGRATION_FOLDERS.flat_map { |folder| Dir["#{folder}/*.rb"] }.sort

    changed = locked.filter_map do |path, digest|
      next if File.exist?(path) && migration_digest(path) == digest

      Violation.new("migrations-locked", path, 1, "this migration has run in production, so it can't change or go; add a new migration instead (db/CLAUDE.md)")
    end
    added = (files - locked.keys).map do |path|
      if File.basename(path)[/\A\d+/] <= latest
        Violation.new("migrations-locked", path, 1, "give it a timestamp after #{latest}, the newest merged migration (bin/rails g migration)")
      else
        Violation.new("migrations-locked", path, 1, "add `#{migration_digest(path)}  #{path}` to #{MIGRATIONS_LOCK}")
      end
    end
    changed + added
  end

  # Public: Digests a migration file for db/migrations.lock.
  #
  # path - The String path of the migration.
  #
  # Examples
  #
  #   Conventions.migration_digest("db/migrate/20261026100004_create_memberships.rb")
  #   # => "3f0c9a1d5e7b2c48"
  #
  # Returns the String of 16 hex characters.
  def migration_digest(path) = Digest::SHA256.file(path).hexdigest[0, 16]

  def check_lines(rule)
    paths(rule.files, rule.skip).flat_map do |path|
      source = File.readlines(path)
      code(path, source).each_with_index.filter_map do |text, index|
        next if allowed?(source[index], rule.name) || !text.match?(rule.pattern)

        number = index + 1
        Violation.new(rule.name, path, number, rule.message)
      end
    end
  end

  # Public: Blanks out a file's comments: /* */ in CSS and JavaScript, // lines in JavaScript,
  # # lines in Ruby and YAML, <%# %> in ERB.
  #
  # path  - The String path, whose extension says the language.
  # lines - The Array of the file's line Strings.
  #
  # Returns an Array of line Strings, one per line of the file.
  def code(path, lines)
    case File.extname(path)
    when ".css", ".js", ".jsx", ".ts", ".tsx"
      text = lines.join.gsub(%r{/\*.*?\*/}m) { |comment| comment.gsub(/[^\n]/, " ") }
      text.lines.map { |line| line.lstrip.start_with?("//") ? "\n" : line }
    when ".erb"
      lines.join.gsub(/<%#.*?%>/m) { |comment| comment.gsub(/[^\n]/, " ") }.lines
    else
      lines.map { |line| line.lstrip.start_with?("#") ? "\n" : line }
    end
  end

  # Public: Checks that docs/decisions/README.md links every decision record.
  #
  # Returns an Array of Violations.
  def decisions_indexed
    index = "docs/decisions/README.md"
    return [] unless File.exist?(index)

    listed = File.read(index)
    Dir["docs/decisions/[0-9]*.md"].sort.filter_map do |path|
      next if listed.include?("(#{File.basename(path)})")

      Violation.new("decisions-index", path, 1, "link it from #{index}")
    end
  end

  # Public: Checks that the app's entry point imports every app component stylesheet, or it
  # never loads.
  #
  # Returns an Array of Violations.
  def stylesheets_imported
    entry = "app/javascript/entrypoints/application.css"
    imports = File.read(entry)
    Dir["app/javascript/styles/app/components/*.css"].sort.filter_map do |path|
      next if imports.include?("components/#{File.basename(path)}")

      Violation.new("stylesheet-imported", path, 1, "import it in #{entry} (layer components)")
    end
  end

  # Public: Checks that .env.example lists every variable the app reads, so a fresh .env has
  # them all.
  #
  # Returns an Array of Violations.
  def env_example_complete
    listed = File.read(".env.example")
    paths(%w[app/**/*.{rb,erb} config/**/*.{rb,yml} lib/**/*.rb]).flat_map do |path|
      File.foreach(path).with_index(1).filter_map do |text, number|
        name = text[/WhqEnv\.(?:fetch|secret)\(\s*"([A-Z0-9_]+)"/, 1]
        next unless name && !listed.match?(/^#?\s*WHQ_#{name}=/)

        Violation.new("env-example", path, number, "add WHQ_#{name} to .env.example")
      end
    end
  end

  # Public: Checks that every documented public method in TOMDOC_FILES has a TomDoc Returns or
  # Raises line.
  #
  # Returns an Array of Violations.
  def tomdoc_returns = paths(TOMDOC_FILES).flat_map { |path| undocumented_returns(path) }

  # Public: Finds the documented public methods of a Ruby file that don't say what they return.
  #
  # path - The String path of the Ruby file.
  #
  # Returns an Array of Violations.
  def undocumented_returns(path)
    lines = File.readlines(path)
    public_method_lines(Prism.parse(lines.join).value).sort.filter_map do |number|
      comment = doc_comment(lines, number)
      next if comment.empty? || comment.any? { |text| text.match?(/\A\s*#\s*(?:Returns|Raises)\b/) }
      next if allowed?(lines[number - 1], "tomdoc-returns")

      Violation.new("tomdoc-returns", path, number,
        "say what a documented public method returns: add a Returns (or Raises) line (TomDoc, whq-docs skill)")
    end
  end

  # Public: Finds the comment lines right above a line, tool directives left out.
  #
  # lines  - The Array of the file's line Strings.
  # number - The Integer line number (1-based) of the method definition.
  #
  # Returns an Array of comment line Strings, empty when the method has no documentation.
  def doc_comment(lines, number)
    above = lines.first(number - 1).reverse.take_while { |text| text.lstrip.start_with?("#") }
    above.reverse.grep_v(DIRECTIVE)
  end

  # Public: Finds where the public methods of a Prism syntax tree are defined. Follows private
  # and protected sections, private def, private :name, private_class_method, class << self and
  # module_function; def self. methods stay public in a private section. Class, module and block
  # bodies each start out public.
  #
  # node - The Prism::Node to search.
  #
  # Returns an Array of Integer line numbers.
  def public_method_lines(node)
    scope = { visibility: :public, instance: {}, singleton: {}, defs: [], nested: [] }
    visit_methods(node, scope)
    scope[:defs].filter_map do |method|
      overrides = method[:singleton] ? scope[:singleton] : scope[:instance]
      visibility = overrides.fetch(method[:name], method[:visibility])
      visibility = :private if !method[:singleton] && ALWAYS_PRIVATE.include?(method[:name])
      method[:line] if visibility == :public
    end + scope[:nested]
  end

  # Internal: Records the method definitions in one scope (a class, module or block body) in
  # order, so a visibility call applies to the definitions after it.
  #
  # node  - The Prism::Node to search.
  # scope - The Hash public_method_lines collects the scope's definitions in.
  #
  # Returns nothing.
  def visit_methods(node, scope)
    case node
    when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::BlockNode
      scope[:nested].concat(public_method_lines(node.body)) if node.body
    when Prism::DefNode
      scope[:defs] << method_definition(node, node.receiver ? :public : scope[:visibility], singleton: !node.receiver.nil?)
    when Prism::CallNode
      if node.receiver.nil? && VISIBILITY_CALLS.include?(node.name)
        visibility_call(node, scope)
      else
        node.compact_child_nodes.each { |child| visit_methods(child, scope) }
      end
    else
      node.compact_child_nodes.each { |child| visit_methods(child, scope) }
    end
  end

  # Internal: Applies a visibility call. private, protected, public and module_function on their
  # own change the section; with arguments (a def or names) they change only those methods. The
  # *_class_method calls change singleton methods.
  #
  # node  - The Prism::CallNode of the call.
  # scope - The Hash of the scope the call is in.
  #
  # Returns nothing.
  def visibility_call(node, scope)
    visibility = { private: :private, protected: :protected, private_class_method: :private }.fetch(node.name, :public)
    singleton = node.name.end_with?("_class_method")
    arguments = node.arguments&.arguments || []
    scope[:visibility] = visibility if arguments.empty? && !singleton
    arguments.each do |argument|
      case argument
      when Prism::DefNode
        scope[:defs] << method_definition(argument, visibility, singleton: singleton || !argument.receiver.nil?)
      when Prism::SymbolNode, Prism::StringNode
        scope[singleton ? :singleton : :instance][argument.unescaped.to_sym] = visibility
      end
    end
  end

  def method_definition(node, visibility, singleton:)
    { name: node.name, line: node.location.start_line, singleton:, visibility: }
  end

  def paths(globs, skip = [])
    Dir.glob(globs).select { |path| File.file?(path) }.reject { |path| skip.any? { |glob| File.fnmatch?(glob, path, File::FNM_PATHNAME | File::FNM_EXTGLOB) } }.sort
  end

  def allowed?(text, rule)
    text.match?(/conventions:allow\s+#{Regexp.escape(rule)}\b/)
  end
end

require "rails_helper"
require "conventions"

RSpec.describe Conventions do
  let(:root) { Pathname(Dir.mktmpdir) }

  before do
    write "app/javascript/entrypoints/application.css", ""
    write ".env.example", "WHQ_DOMAIN=webhookhq.test\n"
  end

  after { FileUtils.rm_rf(root) }

  def write(path, content)
    root.join(path).dirname.mkpath
    root.join(path).write(content)
  end

  def violations = described_class.check(root)

  def rules = violations.map(&:rule)

  it "passes a project that follows the conventions" do
    expect(violations).to be_empty
  end

  {
    "inline-style" => [ "app/views/pages/show.html.erb", %(<p style="color: red">Hi</p>), %(<p class="wh-note">Hi</p>) ],
    "hard-coded-colour" => [ "app/javascript/styles/app/components/note.css", ".wh-note { color: #ff0000; }",
      ".wh-note { color: var(--wh-color-error); }" ],
    "tailwind-apply" => [ "app/javascript/styles/app/components/note.css", ".wh-note { @apply p-4; }", ".wh-note { padding: var(--wh-padding); }" ],
    "env-prefix" => [ "app/models/thing.rb", %(ENV.fetch("DOMAIN")), %(ENV.fetch("RAILS_MAX_THREADS")) ],
    "rails-credentials" => [ "config/initializers/thing.rb", "Rails.application.credentials.dig(:smtp)", %(WhqEnv.secret("APP_SECRETS")) ],
    "tenant-scope" => [ "app/controllers/things_controller.rb", "Organization.find_by!(slug: params[:slug])",
      "current_user.memberships.find_by!(slug: params[:slug])" ],
    "static-component-import" => [ "app/javascript/controllers/thing_controller.js", %(import Input from "../components/Input"),
      %(const Input = () => import("../components/Input")) ],
    "pure-component" => [ "app/javascript/components/Thing.jsx", %(fetch("/things")), "props.onSave(value)" ]
  }.each do |rule, (path, bad, good)|
    it "#{rule}: flags #{bad}" do
      write path, "#{bad}\n"

      expect(rules).to include(rule)
    end

    it "#{rule}: accepts #{good}" do
      write path, "#{good}\n"

      expect(rules).not_to include(rule)
    end
  end

  describe "migrations-locked" do
    let(:merged) { "db/migrate/20261026100004_create_memberships.rb" }

    before do
      write merged, "class CreateMemberships < ActiveRecord::Migration[8.1]; end\n"
      write "db/migrations.lock", "# digest  path\n#{described_class.migration_digest(root.join(merged))}  #{merged}\n"
    end

    it "accepts unchanged merged migrations" do
      expect(rules).not_to include("migrations-locked")
    end

    it "flags an edited merged migration" do
      write merged, "class CreateMemberships < ActiveRecord::Migration[8.1]; def change = add_column(:memberships, :x, :date); end\n"

      expect(violations.map(&:path)).to eq [ merged ]
    end

    it "flags a deleted merged migration" do
      root.join(merged).delete

      expect(rules).to eq [ "migrations-locked" ]
    end

    it "asks for a new migration to be locked, giving its line" do
      write "db/audit_migrate/20261101090000_add_note_to_versions.rb", "class AddNoteToVersions; end\n"

      expect(violations.map(&:message)).to contain_exactly(a_string_matching(/add `\h{16}  db\/audit_migrate\/20261101090000_add_note_to_versions\.rb` to db\/migrations\.lock/))
    end

    it "flags a new migration dated before the newest merged one" do
      write "db/migrate/20261026090000_add_note_to_memberships.rb", "class AddNoteToMemberships; end\n"

      expect(violations.map(&:message)).to contain_exactly(a_string_including("after 20261026100004"))
    end

    it "accepts a new migration once it's locked" do
      added = "db/migrate/20261101090000_add_note_to_memberships.rb"
      write added, "class AddNoteToMemberships; end\n"
      root.join("db/migrations.lock").open("a") { |file| file.puts "#{described_class.migration_digest(root.join(added))}  #{added}" }

      expect(rules).not_to include("migrations-locked")
    end

    context "with an empty lock and no migrations, as a fresh schema starts" do
      before do
        root.join(merged).delete
        write "db/migrations.lock", "# digest  path\n"
      end

      it "accepts it" do
        expect(rules).not_to include("migrations-locked")
      end

      it "asks for the first migration to be locked" do
        write "db/migrate/20261201090000_add_note_to_memberships.rb", "class AddNoteToMemberships; end\n"

        expect(violations.map(&:message)).to contain_exactly(a_string_matching(/\Aadd `\h{16}  db\/migrate\/20261201090000_add_note_to_memberships\.rb`/))
      end
    end
  end

  describe "stimulus-prefix" do
    {
      "app/views/pages/show.html.erb" => [
        %(<div data-controller="clipboard">), %(<div data-controller="whq-tabs clipboard">), %(<div data-controller="whqws-currency">),
        %(<%= form_with data: { controller: "confirm" } do %>), %(<button data-action="clipboard#copy">),
        %(<form data-action="submit->confirm#ask">), %(<%= f.radio_button :size, data: { action: "onboarding#toggle" } %>),
        %(<p data-clipboard-target="button">), %(<p data-toast-dismiss-after-value="0">), %(<%= tag.form data: { confirm_message_value: "Sure?" } %>)
      ]
    }.each do |path, lines|
      lines.each do |bad|
        it "flags #{bad} in #{path}" do
          write path, "#{bad}\n"

          expect(rules).to include("stimulus-prefix")
        end
      end
    end

    {
      "app/views/pages/show.html.erb" => [
        %(<div data-controller="whq-clipboard" data-whq-clipboard-text-value="x"><button data-action="whq-clipboard#copy">),
        %(<%= form_with data: { controller: "whq-confirm", action: "submit->whq-confirm#ask", whq_confirm_message_value: "Sure?" } do %>),
        %(<div data-controller="turbo-mount-input" data-turbo-mount-input-props-value="{}">),
        %(<form action="/sign-in#top"><%= f.text_field :header_value, value: pair["value"] %>),
        %(<%= render "shared/switcher", trigger_class: "wh-button" %> <a data-turbo-action="advance" data-turbo-frame="event">),
        %(<html data-color-scheme="auto">)
      ]
    }.each do |path, lines|
      lines.each do |good|
        it "accepts #{good} in #{path}" do
          write path, "#{good}\n"

          expect(rules).not_to include("stimulus-prefix")
        end
      end
    end

    it "requires each folder's prefix on controller files, except turbo-mount's" do
      %w[controllers/clipboard controllers/menu_whq controllers/whq_tabs controllers/turbo_mount/input].each do |name|
        write "app/javascript/#{name}_controller.js", ""
      end

      expect(violations.map(&:path)).to eq %w[app/javascript/controllers/clipboard_controller.js app/javascript/controllers/menu_whq_controller.js]
    end
  end

  it "leaves comments out" do
    write "app/javascript/styles/app/base/note.css", "/* Never #ff0000. */\n.wh-note {}\n"
    write "app/models/thing.rb", "# ENV.fetch(\"DOMAIN\") would be wrong here\n"

    expect(violations).to be_empty
  end

  it "lets a line opt out of one rule by name" do
    write "app/views/pages/show.html.erb", %(<p style="width: 1px">Hi</p> <%# conventions:allow inline-style %>\n)

    expect(violations).to be_empty
  end

  it "reports where and why" do
    write "app/views/pages/show.html.erb", "<p>Hi</p>\n<p style=\"color: red\">Hi</p>\n"

    expect(violations.map(&:to_s)).to eq [
      "app/views/pages/show.html.erb:2: inline-style: no inline styles in views; add a wh- class built from --wh-* tokens"
    ]
  end

  it "requires every component stylesheet to be imported" do
    write "app/javascript/styles/app/components/note.css", ".wh-note {}\n"
    missing = rules
    write "app/javascript/entrypoints/application.css", %(@import "../styles/app/components/note.css" layer(components);\n)

    expect([ missing, rules ]).to eq [ %w[stylesheet-imported], [] ]
  end

  it "requires every WhqEnv variable in .env.example" do
    write "config/initializers/thing.rb", %(WhqEnv.fetch("SMTP_HOST", "localhost")\n)
    missing = rules
    write ".env.example", "WHQ_DOMAIN=webhookhq.test\n# WHQ_SMTP_HOST=localhost\n"

    expect([ missing, rules ]).to eq [ %w[env-example], [] ]
  end

  it "requires the decisions index to link every record" do
    write "docs/decisions/README.md", "| [0001](0001-webhooks-only.md) | Webhooks only |\n"
    write "docs/decisions/0001-webhooks-only.md", "# 0001. Webhooks only\n"
    write "docs/decisions/0002-rails.md", "# 0002. Rails\n"

    expect(violations.map(&:to_s)).to eq [ "docs/decisions/0002-rails.md:1: decisions-index: link it from docs/decisions/README.md" ]
  end

  describe "tomdoc-returns" do
    def tomdoc_lines(source)
      write "app/models/share.rb", source
      violations.select { |violation| violation.rule == "tomdoc-returns" }.map(&:line)
    end

    it "flags a documented public method without a Returns or Raises line, and says where" do
      write "app/models/share.rb", "class Share\n  # Public: Builds the link.\n  def link = url\nend\n"

      expect(violations.map(&:to_s)).to eq [
        "app/models/share.rb:3: tomdoc-returns: say what a documented public method returns: " \
        "add a Returns (or Raises) line (TomDoc, whq-docs skill)"
      ]
    end

    {
      "accepts a Returns or a Raises line" => [ [], <<~RUBY ],
        class Share
          # Builds the link.
          #
          # Returns the URL String.
          def link = url

          # Expires the share.
          #
          # Raises ActiveRecord::RecordInvalid if it can't be saved.
          def expire! = update!(expired: true)
        end
      RUBY
      "leaves undocumented methods, directive-only comments and comments apart from the method alone" => [ [], <<~RUBY ],
        class Share
          def link = url

          # rubocop:disable Metrics/AbcSize
          def recipients = []

          # Something about the next group.

          def token = nil
        end
      RUBY
      "skips private and protected sections, private def and private :name" => [ [ 21 ], <<~RUBY ],
        class Share
          # Builds the link.
          def link = url
          private :link

          # Builds the path.
          private def path = "/"

          protected

          # Compares tokens.
          def same?(other) = token == other.token

          private

          # Signs the token.
          def sign = token
          public

          # Public again.
          def visible = true
        end
      RUBY
      "keeps def self. public in a private section, unless private_class_method hides it" => [ [ 5 ], <<~RUBY ],
        class Share
          private

          # Finds a share.
          def self.lookup(token) = find_by(token:)

          # Builds a token.
          def self.token = SecureRandom.hex
          private_class_method :token
        end
      RUBY
      "follows visibility inside class << self, blocks and module_function, and keeps initialize private" => [ [ 5, 18, 23 ], <<~RUBY ]
        module Sharing
          extend ActiveSupport::Concern
          class_methods do
            # Finds a share.
            def lookup(token) = find_by(token:)
          end

          class << self
            private

            # Builds a token.
            def token = SecureRandom.hex
          end

          module_function

          # Signs a value.
          def sign(value) = value
        end

        module Tokens
          # Makes one.
          def self.make = 1

          # Sets things up.
          def initialize = nil
        end
      RUBY
    }.each do |description, (lines, source)|
      it(description) { expect(tomdoc_lines(source)).to eq lines }
    end

    it "lets a method opt out by name" do
      expect(tomdoc_lines("class Share\n  # Builds the link.\n  def link = url # conventions:allow tomdoc-returns\nend\n")).to eq []
    end
  end
end

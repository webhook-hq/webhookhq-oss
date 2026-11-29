require "rails_helper"

RSpec.describe ApplicationFormBuilder, type: :helper do
  let(:account_class) do
    Class.new do
      include ActiveModel::Model
      attr_accessor :email, :password, :bio

      def self.model_name = ActiveModel::Name.new(self, nil, "Account")
    end
  end
  let(:account) { account_class.new(email: "dev@example.com", password: "secret", bio: "Hi") }

  def render_field(record = account)
    helper.form_with(model: record, url: "/accounts") { |f| yield f }
  end

  def props_of(html, component)
    node = Nokogiri::HTML.fragment(html).at_css("[data-controller='turbo-mount-#{component}']")
    JSON.parse(node["data-turbo-mount-#{component}-props-value"])
  end

  def hidden_field_of(html, component)
    Nokogiri::HTML.fragment(html).at_css("[data-controller='turbo-mount-#{component}'] input[type=hidden]")
  end

  it "mounts an Ant Design input with the field's current value and attributes" do
    props = props_of(render_field { |f| f.email_field(:email, autocomplete: "email") }, "input")

    expect(props).to include("id" => "account_email", "type" => "email", "defaultValue" => "dev@example.com", "autoComplete" => "email")
  end

  it "leaves the name off the component, so only the Rails field submits" do
    expect(props_of(render_field { |f| f.email_field(:email) }, "input")).not_to have_key("name")
  end

  it "renders the Rails field as a hidden input for the component's controller to update" do
    field = hidden_field_of(render_field { |f| f.email_field(:email) }, "input")

    expect(field.to_h).to include("name" => "account[email]", "value" => "dev@example.com", "data-turbo-mount-input-target" => "field")
  end

  it "gives the component its own element to render into" do
    html = Nokogiri::HTML.fragment(render_field { |f| f.email_field(:email) })

    expect(html.at_css("[data-turbo-mount-input-target='mount']")).to be_present
  end

  it "never sends a password value to the browser" do
    props = props_of(render_field { |f| f.password_field(:password) }, "password")

    expect(props).not_to have_key("defaultValue")
  end

  it "leaves the hidden password field empty" do
    expect(hidden_field_of(render_field { |f| f.password_field(:password) }, "password")["value"]).to be_nil
  end

  it "marks fields with validation errors" do
    account.errors.add(:email, :blank)
    html = render_field { |f| f.text_field(:email) }

    expect(props_of(html, "input")).to include("status" => "error")
  end

  it "renders text areas as Ant Design text areas" do
    props = props_of(render_field { |f| f.text_area(:bio, rows: 4) }, "text-area")

    expect(props).to include("defaultValue" => "Hi", "rows" => 4)
  end

  it "renders selects as Ant Design selects with their options" do
    props = props_of(render_field { |f| f.select(:email, [ %w[Dev dev@example.com], %w[Ops ops@example.com] ]) }, "select")

    expect(props).to include("defaultValue" => "dev@example.com", "options" => [ { "label" => "Dev", "value" => "dev@example.com" }, { "label" => "Ops", "value" => "ops@example.com" } ])
  end
end

require "capybara/cuprite"
require "net/http"

# System specs drive the app in headless Chrome (Cuprite, through Ferrum like BrowserCheck), with
# the app served by Puma in this process. Chrome maps the app's hosts to that server, so pages run
# on app.<domain> and the bare domain's redirects on <domain> exactly as in development. JavaScript errors fail
# the spec. The options go through driven_by: Rails registers its own :cuprite driver there,
# replacing any Capybara.register_driver(:cuprite) (which is how the host mapping and js_errors
# were silently lost until a subdomain missing from /etc/hosts failed to resolve).
CUPRITE_OPTIONS = BrowserCheck.browser_options(
  host_rules: "MAP *.#{Rails.configuration.x.domain} 127.0.0.1, MAP #{Rails.configuration.x.domain} 127.0.0.1"
).merge(js_errors: true)

Capybara.server = :puma, { Silent: true }
Capybara.server_host = "127.0.0.1"
Capybara.always_include_port = true
Capybara.default_max_wait_time = 5
Capybara.enable_aria_label = true # key-value rows label their inputs with aria-label

# Interacting with the app the way a person does, including the Ant Design fields that
# ApplicationFormBuilder mounts with turbo-mount (their hidden Rails field is what gets submitted).
module SystemHelpers
  # Through the real sign-in form (Warden's login_as stores the whole user in the cookie session
  # here, which breaks on the next request).
  def sign_in(user, password: "correct horse battery staple")
    visit_app "/sign-in"
    fill_in_field "Email", with: user.email
    fill_in_field "Password", with: password
    click_button "Sign in"
    expect(page).to have_no_current_path("/sign-in")
  end

  def visit_app(path) = visit("http://#{Rails.configuration.x.hosts.app}#{path}")

  # Select-all is Cmd+A on macOS and Ctrl+A on Linux (CI).
  SELECT_ALL = [ RUBY_PLATFORM.include?("darwin") ? :command : :control, "a" ].freeze

  # An Ant Design text field, found by its label like a native one.
  def fill_in_field(label, with:)
    field = find_field(label)
    field.send_keys(SELECT_ALL, :backspace) if field.value.present?
    field.send_keys(with)
  end

  # An Ant Design select: open it, type to search, pick the option.
  def choose_option(label, option)
    select = find("label", text: label, exact_text: true).ancestor(".wh-field").find(".ant-select")
    select.click
    page.send_keys(option) # a searchable select focuses its search box when opened
    options = all(".ant-select-dropdown:not(.ant-select-dropdown-hidden) .ant-select-item-option", text: option, minimum: 1)
    (options.find { |item| item.text == option } || options.first).click # "India", not "British Indian Ocean Territory"
  end

  # An Ant Design date picker: type the date the way the picker shows it, then Enter.
  def fill_in_date(label, date)
    field = find_field(label)
    field.click
    field.send_keys(date.iso8601, :enter)
  end

  # Empties an Ant Design date picker with its clear button, shown while the pointer is over it.
  def clear_date(label)
    picker = find_field(label).ancestor(".ant-picker")
    picker.hover
    picker.find(".ant-picker-clear").click
  end

  # A notice: a toast under the top bar. An error or warning: inline at the top of the page.
  def expect_toast(text) = expect(page).to(have_css(".wh-toasts .wh-message--toast[role=status]", text:))
  def expect_alert(text) = expect(page).to(have_css(".wh-main > .wh-message--inline[role=alert]", text:))

  # A webhook through the real ingest host, the way a provider sends it; then process it, as
  # bin/events would.
  def send_webhook(endpoint, body, headers = {})
    request = Net::HTTP::Post.new("/#{endpoint.organization.slug}/#{endpoint.slug}",
      { "Host" => Rails.configuration.x.hosts.ingest, "Content-Type" => "application/json" }.merge(headers))
    request.body = body.to_json
    server = Capybara.current_session.server
    Net::HTTP.start(server.host, server.port) { |http| http.request(request) }
  end
end

RSpec.configure do |config|
  config.include SystemHelpers, type: :system
  config.before(type: :system) { driven_by :cuprite, screen_size: [ 1280, 900 ], options: CUPRITE_OPTIONS.deep_dup }
end

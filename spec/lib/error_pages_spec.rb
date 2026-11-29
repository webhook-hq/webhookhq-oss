require "rails_helper"

# Error pages and JSON errors show the request id, so a customer can quote it (ErrorPages).
RSpec.describe ErrorPages do
  let(:app) { described_class.new(Rails.public_path.to_s) }
  let(:hosts) { Rails.configuration.x.hosts }

  def render(status, accept, host: hosts.root)
    env = Rack::MockRequest.env_for("http://#{host}/#{status}", "HTTP_ACCEPT" => accept, "action_dispatch.request_id" => "3f2a-id")
    _status, headers, body = app.call(env)
    [ headers, body.join ]
  end

  it "shows the branded page with the request id and the support email" do
    headers, html = render(500, "text/html")
    email = Rails.configuration.x.support_email

    expect([ html, headers[Rack::CONTENT_LENGTH].to_i ]).to match([
      include("Something went wrong", 'class="mark"', "<code>3f2a-id</code>", %(href="mailto:#{email}")).and(exclude("{{")), html.bytesize
    ])
  end

  it "links home to the dashboard on the app host, from every host" do
    _headers, root_page = render(404, "text/html")
    _headers, app_page = render(404, "text/html", host: hosts.app)

    expect([ root_page, app_page ]).to match([ include(%(href="http://#{hosts.app}/">Go to your dashboard)),
                                             include(%(href="/">Go to your dashboard)) ])
  end

  it "allows only the page's own styles" do
    headers, html = render(404, "text/html")
    css = html[%r{<style>(.*?)</style>}m, 1]

    expect(headers["content-security-policy"]).to start_with("default-src 'none'; style-src 'sha256-#{Digest::SHA256.base64digest(css)}';")
  end

  it "adds it to JSON errors" do
    _headers, json = render(404, "application/json")

    expect(JSON.parse(json)).to eq("status" => 404, "error" => "Not Found", "request_id" => "3f2a-id")
  end

  it "has a place for it on every page" do
    pages = %w[400 404 406-unsupported-browser 422 500].map { Rails.public_path.join("#{it}.html").read }

    expect(pages).to all(include(ErrorPages::PLACEHOLDER, "{{home_url}}", "{{support_email}}", 'class="mark"'))
  end

  it "writes the pages from script/error_pages" do
    output = IO.popen([ Rails.root.join("script/error_pages").to_s, "--check" ], err: [ :child, :out ], &:read)

    expect([ output, $?.success? ]).to eq([ "Error pages are up to date\n", true ])
  end
end

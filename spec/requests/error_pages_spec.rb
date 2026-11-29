require "rails_helper"

# The branded error pages as Rails serves them, under the test environment's (production's)
# Content Security Policy: their inline styles must be allowed, or they show unstyled (ErrorPages).
RSpec.describe "Error pages" do
  around do |example|
    config = Rails.application.env_config
    detailed = config["action_dispatch.show_detailed_exceptions"]
    config["action_dispatch.show_detailed_exceptions"] = false # the public page, as in production
    example.run
  ensure
    config["action_dispatch.show_detailed_exceptions"] = detailed
  end

  # The status, the page with its request id, and whether the policy allows exactly its styles.
  def served(text)
    css = response.body[%r{<style>(.*?)</style>}m, 1].to_s
    style_src = response.headers["content-security-policy"].to_s[/style-src ([^;]+)/, 1].to_s.split
    [ response.status, response.body.include?(text) && response.body.include?("<code>#{response.headers["X-Request-Id"]}</code>"),
      style_src == [ "'sha256-#{Digest::SHA256.base64digest(css)}'" ] ]
  end

  it "shows a missing page on the bare domain with the request id, styled" do
    get "/no-such-page"

    expect(served("We can't find that page")).to eq([ 404, true, true ])
  end

  it "shows a missing app page with a link to the dashboard, styled" do
    host! app_host
    get "/a/b/c/d/e/f/g/h"

    expect(served(%(href="/">Go to your dashboard))).to eq([ 404, true, true ])
  end

  it "tells an old browser it isn't supported, styled" do
    host! app_host
    get "/sign-in", headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/90.0.4430.93 Safari/537.36" }

    expect(served("Your browser isn't supported")).to eq([ 406, true, true ])
  end
end

require "rails_helper"

# The web app manifest, linked from app pages only, so the app can be installed (app/views/pwa).
RSpec.describe "Web app manifest" do
  # The icons by purpose, each only if its file exists.
  def icons(manifest) = manifest["icons"].to_h { [ it["purpose"], Rails.public_path.join(it["src"].delete_prefix("/")).file? && it["src"] ] }

  it "describes the app with icons that exist, and sets no cookie" do
    host! app_host
    get "/manifest.json"

    expect([ response.status, response.headers["set-cookie"], response.parsed_body.values_at("name", "theme_color"), icons(response.parsed_body) ])
      .to eq([ 200, nil, %w[WebhookHQ #18181b], { "any" => "/icon-bracket.png", "maskable" => "/icon-bracket-maskable.png" } ])
  end

  it "is linked from app pages, and the policy lets them load it" do
    host! app_host
    get "/sign-in"
    policy = response.headers["content-security-policy"]

    expect([ Nokogiri::HTML(response.body).at_css("link[rel=manifest]")&.[]("href"), policy[/default-src [^;]+/], policy.include?("manifest-src") ])
      .to eq([ "/manifest.json", "default-src 'self'", false ])
  end

  it "isn't on the bare domain" do
    get "/manifest.json"

    expect(response).to have_http_status(:not_found)
  end
end

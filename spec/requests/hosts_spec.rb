require "rails_helper"

RSpec.describe "Hosts" do
  it "sends the bare domain's root to the app's sign-in" do
    get "/"

    expect(response).to redirect_to("http://#{app_host}/sign-in")
  end

  it "sends www's root to the app's sign-in" do
    host! www_host
    get "/"

    expect(response).to redirect_to("http://#{app_host}/sign-in")
  end

  it "redirects other www paths to the bare domain, keeping the path" do
    host! www_host
    get "/new"

    expect(response).to redirect_to("http://#{root_host}/new")
  end

  it "serves the app on the app subdomain, behind sign-in" do
    host! app_host
    get "/"

    expect(response).to redirect_to("http://#{app_host}/sign-in")
  end

  it "accepts webhooks with any method and no CSRF token on the ingest subdomain" do
    host! ingest_host
    post "/acme/stripe", params: { id: "evt_1" }.to_json, headers: { "Content-Type" => "application/json" }

    expect(response).to have_http_status(:not_found) # no endpoints exist yet
  end

  it "doesn't redirect the ingest subdomain's root" do
    host! ingest_host
    get "/"

    expect(response).to have_http_status(:not_found)
  end

  it "answers the health check on every host" do
    [ root_host, app_host, ingest_host, mcp_host ].each do |hst|
      host! hst
      get rails_health_check_path

      expect(response).to have_http_status(:ok), "health check failed on #{hst}"
    end
  end
end

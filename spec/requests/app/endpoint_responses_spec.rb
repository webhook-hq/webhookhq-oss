require "rails_helper"

RSpec.describe "Custom responses" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production"), slug: "twilio") }
  let(:response_path) { "/acme/production/endpoints/twilio/response" }

  before do
    create(:membership, organization:, user: (user = create(:user)), role: "owner")
    host! app_host
    sign_in user
  end

  def save(**attributes) = patch(response_path, params: { endpoint: { response_status: "", response_delay_ms: "", response_body: "", **attributes } })

  it "saves a status, headers, body and delay" do
    save(response_status: "201", response_delay_ms: "2000", response_body: "<Response/>",
         response_header_pairs: [ { name: "Content-Type", value: "text/xml" } ])

    expect(endpoint.reload.slice(:response_status, :response_delay_ms, :response_body, :response_headers).values)
      .to eq([ 201, 2000, "<Response/>", { "Content-Type" => "text/xml" } ])
  end

  it "explains values it can't use" do
    save(response_status: "700", response_delay_ms: "60000", response_header_pairs: [ { name: "Location", value: "https://evil.example" } ])

    expect(flash[:alert]).to include("Status code must be between 200 and 599", "Delay must be 0 to 5,000 ms", "can't set Location")
  end

  it "resets to the default" do
    endpoint.update!(response_status: 500)
    delete response_path

    expect(endpoint.reload.custom_response?).to be(false)
  end
end

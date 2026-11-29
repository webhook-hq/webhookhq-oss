require "rails_helper"

RSpec.describe "Signature debugger" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production")) }
  let(:endpoint_path) { "/acme/production/endpoints/#{endpoint.slug}" }
  let(:body) { '{"id":"evt_1","type":"invoice.paid"}' }

  before do
    create(:membership, organization:, user: (user = create(:user)), role: "owner")
    host! app_host
    sign_in user
  end

  def stripe_event(secret: "whsec_live", at: Time.current)
    signature = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{at.to_i}.#{body}")
    create(:event, endpoint:, body:, received_at: at, headers: { "Stripe-Signature" => "t=#{at.to_i},v1=#{signature}" })
  end

  it "saves the secret encrypted" do
    patch "#{endpoint_path}/signature", params: { endpoint: { signature_scheme: "stripe", signing_secret: "whsec_live" } }
    stored = Endpoint.connection.select_value("SELECT signing_secret FROM endpoints WHERE id = #{Endpoint.connection.quote(endpoint.id)}")

    expect([ endpoint.reload.checks_signatures?, stored.include?("whsec_live") ]).to eq([ true, false ])
  end

  it "shows a valid signature on the event" do
    endpoint.update!(signature_scheme: "stripe", signing_secret: "whsec_live")
    get "#{endpoint_path}/events/#{stripe_event.id}"

    expect(response.body).to include("Valid signature", "Stripe signature")
  end

  # A webhook Vizion signed for the path /acme/<endpoint>/updates.
  def vizion_event
    created = Time.current.to_i * 1000
    digest = "SHA-256=#{Digest::SHA256.hexdigest(body)}"
    string = "(request-target): post /acme/#{endpoint.slug}/updates\n(created): #{created}\ndigest: #{digest}"
    signature = "Signature keyId=hmac-key-1,signature=#{OpenSSL::HMAC.hexdigest("SHA256", "viz", string)},algorithm=SHA-256," \
                "created=#{created},headers=(request-target) (created) digest"
    create(:event, endpoint:, body:, path: "updates", http_method: "POST", headers: { "Digest" => digest, "X-Vizion-Signature" => signature })
  end

  it "checks a Vizion signature against the path the webhook was sent to" do
    endpoint.update!(signature_scheme: "vizion", signing_secret: "viz")
    get "#{endpoint_path}/events/#{vizion_event.id}"

    expect(response.body).to include("Valid signature", "Vizion signature")
  end

  it "explains a wrong secret" do
    endpoint.update!(signature_scheme: "stripe", signing_secret: "whsec_live")
    get "#{endpoint_path}/events/#{stripe_event(secret: "whsec_test").id}"

    expect(response.body).to include("Signature doesn&#39;t match", "test and live mode differ")
  end

  it "nudges to add a secret when the event looks signed" do
    get "#{endpoint_path}/events/#{stripe_event.id}"

    expect(response.body).to include("Signed by Stripe", "Add the signing secret")
  end
end

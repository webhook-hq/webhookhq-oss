require "rails_helper"

# config/initializers/omniauth.rb: ID tokens from multi-tenant providers (Microsoft's "common"
# endpoint) are checked against the issuer template filled in with the token's own tenant.
RSpec.describe OpenIDConnectTenantIssuer do
  let(:template) { "https://login.microsoftonline.com/{tenantid}/v2.0" }
  let(:tenant) { "72f988bf-86f1-41af-91ab-2d7cd011db47" }
  let(:strategy) { OmniAuth::Strategies::OpenIDConnect.new(nil, issuer: template, client_options: { identifier: "client" }) }
  let(:id_token) { instance_double(OpenIDConnect::ResponseObject::IdToken, verify!: true) }

  def token(claims) = JSON::JWT.new(claims).to_s

  before do
    allow(strategy).to receive_messages(decode_id_token: id_token, params: {}, stored_nonce: "nonce")
  end

  it "checks the issuer for the token's tenant" do
    strategy.send(:verify_id_token!, token(tid: tenant))

    expect(id_token).to have_received(:verify!).with(hash_including(issuer: "https://login.microsoftonline.com/#{tenant}/v2.0"))
  end

  it "rejects a token without a tenant" do
    expect { strategy.send(:verify_id_token!, token(tid: "../evil")) }.to raise_error(OpenIDConnect::ResponseObject::IdToken::InvalidIssuer)
  end

  it "keeps the template for the next sign-in" do
    strategy.send(:verify_id_token!, token(tid: tenant))

    expect(strategy.options.issuer).to eq(template)
  end
end

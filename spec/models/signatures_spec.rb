require "rails_helper"

RSpec.describe Signatures do
  let(:body) { '{"id":"evt_1","type":"invoice.paid"}' }
  let(:received_at) { Time.zone.at(1_800_000_000) }

  def hmac_hex(secret, payload) = OpenSSL::HMAC.hexdigest("SHA256", secret, payload)

  describe "Stripe" do
    let(:secret) { "whsec_test123" }

    def headers(at: received_at.to_i, secret: self.secret) = { "Stripe-Signature" => "t=#{at},v1=#{hmac_hex(secret, "#{at}.#{body}")}" }

    it "accepts a valid signature" do
      expect(described_class.verify("stripe", secret, headers, body, received_at).status).to eq(:valid)
    end

    it "explains a signature made too long before it arrived" do
      result = described_class.verify("stripe", secret, headers(at: received_at.to_i - 600), body, received_at)

      expect([ result.status, result.explanation ]).to match([ :expired, include("10 minutes before") ])
    end

    it "spots a secret pasted without its whsec_ prefix" do
      expect(described_class.verify("stripe", "test123", headers, body, received_at).explanation).to include("missing its whsec_ prefix")
    end

    it "spots a secret with a trailing newline" do
      expect(described_class.verify("stripe", "#{secret}\n", headers, body, received_at).explanation).to include("line break")
    end

    it "explains a wrong secret and shows what was expected" do
      result = described_class.verify("stripe", "whsec_other", headers, body, received_at)

      expect([ result.status, result.explanation, result.details[:expected] ])
        .to eq([ :invalid, "It doesn't match this secret. #{described_class.scheme("stripe").secret_help}", hmac_hex("whsec_other", "#{received_at.to_i}.#{body}") ])
    end
  end

  it "verifies GitHub" do
    headers = { "X-Hub-Signature-256" => "sha256=#{hmac_hex("s3cret", body)}" }

    expect(described_class.verify("github", "s3cret", headers, body, received_at).status).to eq(:valid)
  end

  it "verifies Shopify" do
    headers = { "X-Shopify-Hmac-Sha256" => Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", "shpss", body)) }

    expect(described_class.verify("shopify", "shpss", headers, body, received_at).status).to eq(:valid)
  end

  it "verifies Slack" do
    headers = { "X-Slack-Signature" => "v0=#{hmac_hex("slk", "v0:#{received_at.to_i}:#{body}")}", "X-Slack-Request-Timestamp" => received_at.to_i.to_s }

    expect(described_class.verify("slack", "slk", headers, body, received_at).status).to eq(:valid)
  end

  it "verifies Standard Webhooks (Svix headers too)" do
    key = SecureRandom.bytes(24)
    signature = Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", key, "msg_1.#{received_at.to_i}.#{body}"))
    headers = { "Svix-Id" => "msg_1", "Svix-Timestamp" => received_at.to_i.to_s, "Svix-Signature" => "v1,bogus v1,#{signature}" }

    expect(described_class.verify("standard", "whsec_#{Base64.strict_encode64(key)}", headers, body, received_at).status).to eq(:valid)
  end

  # Vizion signs like HTTP Signatures: the headers named in headers=, one per line as "name: value",
  # HMAC-SHA256 in hex, with the body covered by a SHA-256 Digest header.
  describe "Vizion" do
    let(:target) { "post /acme/vizion-prod" }
    let(:created) { received_at.to_i * 1000 }

    def headers(secret: "viz", body: self.body, digest_body: body)
      sent = { "Host" => "in.webhookhq.test", "Content-Type" => "application/json", "Digest" => "SHA-256=#{Digest::SHA256.hexdigest(digest_body)}" }
      string = [ "(request-target): #{target}", "(created): #{created}", "host: in.webhookhq.test", "content-type: application/json",
                 "digest: #{sent["Digest"]}" ].join("\n")
      sent.merge("X-Vizion-Signature" => "Signature keyId=hmac-key-1,signature=#{hmac_hex(secret, string)},algorithm=SHA-256," \
                                         "created=#{created},expires=#{created + 300_000},headers=(request-target) (created) host content-type digest")
    end

    def verify(headers, body: self.body, secret: "viz") = described_class.verify("vizion", secret, headers, body, received_at, sent_to: target)

    it "verifies the signed headers and the body's digest" do
      expect(verify(headers).status).to eq(:valid)
    end

    it "explains a wrong secret" do
      expect(verify(headers, secret: "other")).to have_attributes(status: :invalid, explanation: include("Vizion"))
    end

    it "says when the body doesn't match its digest, though the signature does" do
      expect(verify(headers, body: '{"tampered":true}')).to have_attributes(status: :invalid, explanation: include("Digest"))
    end

    it "is detected from its header" do
      expect(described_class.detect(headers)).to eq("vizion")
    end
  end

  it "says when there's no signature" do
    expect(described_class.verify("github", "s3cret", {}, body, received_at).status).to eq(:missing)
  end

  it "detects the provider from the headers" do
    expect([ { "Stripe-Signature" => "t=1" }, { "X-Hub-Signature-256" => "x" }, { "webhook-signature" => "v1,x" }, {} ].map { |h| described_class.detect(h) })
      .to eq([ "stripe", "github", "standard", nil ])
  end
end

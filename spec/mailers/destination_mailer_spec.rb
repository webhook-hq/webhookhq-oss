require "rails_helper"

RSpec.describe DestinationMailer do
  let(:endpoint) do
    organization = create(:organization, slug: "acme", time_zone: "UTC")
    create(:endpoint, workspace: create(:workspace, organization:, slug: "production"), name: "Stripe")
  end
  let(:destination) do
    create(:destination, endpoint:, name: "Orders API", url: "https://bot:hunter2@api.acme.dev/hooks/secret-path?token=abc123",
                         failing_since: Time.utc(2026, 10, 31, 22, 5), consecutive_failures: 12)
  end
  let(:user) { create(:user, name: "Priya Raman", email: "priya@acme.dev", time_zone: nil) }

  def parts(message) = [ message.html_part.body.to_s, message.text_part.body.to_s ]

  describe "#paused" do
    let(:message) { described_class.with(destination:, user:, waiting: 212, last_failure: "HTTP 503").paused }

    it "names the destination by label and host, and goes to the user" do
      expect([ message.to, message.subject ]).to eq([ [ "priya@acme.dev" ], "Deliveries to Orders API are paused" ])
    end

    it "says what failed, since when, what's waiting and for how long, in both parts" do
      expect(parts(message)).to all(include("Stripe", "Orders API", "api.acme.dev", "Oct 31, 2026 22:05:00 UTC", "HTTP 503",
                                            "212 deliveries", "30 days"))
    end

    it "links to the endpoint's settings on the app host" do
      expect(parts(message)).to all(include("#{Rails.configuration.x.hosts.app}/acme/production/endpoints/#{endpoint.slug}/edit#destinations"))
    end

    it "never shows the URL's credentials, path or query" do
      expect(parts(message).join + message.subject).not_to include("hunter2", "secret-path", "abc123", "bot:")
    end
  end

  describe "#resumed" do
    let(:message) { described_class.with(destination:, user:, released: 1).resumed }

    it "names the destination and how many waiting deliveries are being sent" do
      expect([ message.to, message.subject, *parts(message) ])
        .to match([ [ "priya@acme.dev" ], "Deliveries to Orders API have resumed", include("api.acme.dev", "1 waiting delivery"),
                    include("api.acme.dev", "1 waiting delivery") ])
    end

    it "never shows the URL's credentials, path or query" do
      expect(parts(message).join).not_to include("hunter2", "secret-path", "abc123")
    end
  end
end

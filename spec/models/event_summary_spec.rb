require "rails_helper"

RSpec.describe EventSummary do
  it "reads Stripe's event type from the body" do
    expect(described_class.for({ "Stripe-Signature" => "t=1,v1=x" }, '{"type":"invoice.paid"}')).to eq(event_type: "invoice.paid", source: "Stripe")
  end

  it "reads GitHub's event and action" do
    expect(described_class.for({ "X-Github-Event" => "pull_request" }, '{"action":"opened"}')).to eq(event_type: "pull_request.opened", source: "GitHub")
  end

  it "reads Shopify's topic from the header" do
    expect(described_class.for({ "X-Shopify-Topic" => "orders/create" }, "{}")).to eq(event_type: "orders/create", source: "Shopify")
  end

  it "finds a type in common body fields from anyone" do
    expect(described_class.for({}, '{"event":"user.created"}')).to eq(event_type: "user.created", source: nil)
  end

  it "finds a type inside a common envelope object when the top level has none" do
    body = '{"meta":{"solution":"track","event_type":"shipment_created","version":"1.0"},"payload":{"shipment":{"status":"preparing"}}}'

    expect(described_class.for({}, body)).to eq(event_type: "shipment_created", source: nil)
  end

  it "looks in metadata, header, event and context envelopes too" do
    bodies = [ '{"metadata":{"type":"order.paid"}}', '{"header":{"eventType":"invoice.sent"}}', '{"event":{"type":"message"}}', '{"context":{"topic":"user/deleted"}}' ]

    expect(bodies.map { described_class.for({}, it)[:event_type] }).to eq(%w[order.paid invoice.sent message user/deleted])
  end

  it "prefers a top-level type over an envelope's" do
    expect(described_class.for({}, '{"type":"event_callback","event":{"type":"message"}}')[:event_type]).to eq("event_callback")
  end

  it "finds an event-only name in any other top-level object, such as data or payload" do
    bodies = [ '{"data":{"event_type":"shipment.delivered","id":"x"}}', '{"payload":{"eventName":"device.offline"}}' ]

    expect(bodies.map { described_class.for({}, it)[:event_type] }).to eq(%w[shipment.delivered device.offline])
  end

  it "never takes a plain type or kind from the resource (data or payload)" do
    expect(described_class.for({}, '{"data":{"type":"card"},"payload":{"kind":"book"}}')[:event_type]).to be_nil
  end

  it "prefers an envelope's type over one found in data" do
    expect(described_class.for({}, '{"data":{"event_type":"from.data"},"meta":{"type":"from.meta"}}')[:event_type]).to eq("from.meta")
  end

  # Headers => [ sender, body, type ] for providers recognised by a signature or event header.
  def provider_headers = { { "X-Razorpay-Signature" => "a" } => [ "Razorpay", '{"event":"payment.captured"}', "payment.captured" ],
                { "Paypal-Transmission-Id" => "a" } => [ "PayPal", '{"event_type":"PAYMENT.CAPTURE.COMPLETED"}', "PAYMENT.CAPTURE.COMPLETED" ],
                { "X-Square-Hmacsha256-Signature" => "a" } => [ "Square", '{"type":"payment.updated"}', "payment.updated" ],
                { "X-Zm-Signature" => "a" } => [ "Zoom", '{"event":"meeting.started"}', "meeting.started" ],
                { "Linear-Event" => "Issue", "Linear-Signature" => "a" } => [ "Linear", "{}", "Issue" ],
                { "X-Atlassian-Webhook-Identifier" => "a" } => [ "Jira", '{"webhookEvent":"jira:issue_created"}', "jira:issue_created" ],
                { "Sentry-Hook-Resource" => "issue" } => [ "Sentry", "{}", "issue" ],
                { "X-Netlify-Event" => "deploy_succeeded" } => [ "Netlify", "{}", "deploy_succeeded" ] }

  it "recognises Razorpay and other providers by their signature or event headers" do
    senders = provider_headers

    expect(senders.to_h { |headers, (_, body, _)| [ headers, described_class.for(headers, body).values_at(:source, :event_type) ] })
      .to eq(senders.transform_values { |sender, _, type| [ sender, type ] })
  end

  it "recognises Vizion by its signature header, with payload_type as the event" do
    expect(described_class.for({ "X-Vizion-Signature" => "Signature keyId=hmac-key-1" }, '{"payload_type":"reference_update","payload":{}}'))
      .to eq(event_type: "reference_update", source: "Vizion")
  end

  # Portcast pushes the same body as its GET endpoints, with no event field: tracking updates and
  # terminal data are told apart by their top-level keys (its Push API docs).
  it "names Portcast's pushes by their shape: terminal data or a tracking update" do
    headers = { "X-Portcast-Signature" => "v1=a,v2=b", "X-Portcast-Push-Timestamp" => "2026-08-05T09:31:44Z" }
    terminal = '{"bill_of_lading_bookmark":{},"container_metadata":{},"journey":{}}'
    tracking = '{"obj":{"type":"ocean"},"container_event_list":[]}'

    expect([ described_class.for(headers, terminal), described_class.for(headers, tracking) ])
      .to eq([ { event_type: "terminal_data", source: "Portcast" }, { event_type: "tracking_update", source: "Portcast" } ])
  end

  it "falls back to a known User-Agent when no header gives the sender away" do
    agents = { "GitHub-Hookshot/7b3c1a" => "GitHub", "Stripe/1.0 (+https://stripe.com/docs/webhooks)" => "Stripe",
               "Shopify-Captain-Hook" => "Shopify", "Razorpay-Webhook/v1" => "Razorpay", "curl/8.4.0" => nil }

    expect(agents.keys.to_h { [ it, described_class.for({ "User-Agent" => it }, "{}")[:source] ] }).to eq(agents)
  end

  it "trusts a provider header over the User-Agent" do
    expect(described_class.for({ "X-Razorpay-Signature" => "a", "User-Agent" => "Stripe/1.0" }, "{}")[:source]).to eq("Razorpay")
  end

  it "leaves both empty when it can't tell" do
    expect(described_class.for({}, "From=%2B1555&Body=Hi")).to eq(event_type: nil, source: nil)
  end
end

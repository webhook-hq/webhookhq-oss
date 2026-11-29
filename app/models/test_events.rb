# Signed test events: realistic samples of Stripe, GitHub and Shopify webhooks, signed with a
# secret the way the provider signs them (Signatures), so an app's verification runs as in
# production. Fresh ids and timestamps every time.
#
#   TestEvents.build("stripe", "invoice.paid", secret: "whsec_...")
#   # => { method: "POST", headers: {...}, body: "{...}" }
module TestEvents
  PROVIDERS = {
    "stripe" => { name: "Stripe", types: %w[checkout.session.completed invoice.paid invoice.payment_failed customer.subscription.created payment_intent.succeeded charge.refunded] },
    "github" => { name: "GitHub", types: %w[push pull_request.opened issues.opened ping] },
    "shopify" => { name: "Shopify", types: %w[orders/create orders/paid customers/create app/uninstalled] }
  }.freeze

  module_function

  def name(provider) = PROVIDERS.fetch(provider)[:name]
  def types(provider) = PROVIDERS.fetch(provider)[:types]

  # Public: Builds a sample body, as editable JSON.
  #
  # provider - The provider's key String ("stripe", "github" or "shopify").
  # type     - The event type String, one of the provider's types.
  #
  # Returns the pretty-printed JSON String.
  def body(provider, type) = JSON.pretty_generate(public_send(:"#{provider}_body", type))

  # Public: Builds a test request, signed the way the provider signs it.
  #
  # provider - The provider's key String ("stripe", "github" or "shopify").
  # type     - The event type String, one of the provider's types.
  # secret   - The signing secret String.
  # body     - The body String to sign, edited or not (default: a fresh sample).
  #
  # Examples
  #
  #   TestEvents.build("github", "push", secret: "s3cret")
  #   # => { method: "POST", headers: { "Content-Type" => "application/json", "X-GitHub-Event" => "push", ... }, body: "{...}" }
  #
  # Returns a Hash with :method, :headers and :body.
  def build(provider, type, secret:, body: self.body(provider, type))
    headers = public_send(:"#{provider}_headers", type, secret.to_s, body)
    { method: "POST", headers: { "Content-Type" => "application/json" }.merge(headers), body: }
  end

  def stripe_headers(_type, secret, body)
    timestamp = Time.current.to_i
    signature = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{body}")
    { "User-Agent" => "Stripe/1.0 (+https://stripe.com/docs/webhooks)", "Stripe-Signature" => "t=#{timestamp},v1=#{signature}" }
  end

  def github_headers(type, secret, body)
    { "User-Agent" => "GitHub-Hookshot/0b8e2f1", "X-GitHub-Event" => type.split(".").first, "X-GitHub-Delivery" => SecureRandom.uuid,
      "X-GitHub-Hook-ID" => rand(100_000_000..999_999_999).to_s, "X-Hub-Signature-256" => "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", secret, body)}" }
  end

  def shopify_headers(type, secret, body)
    { "X-Shopify-Topic" => type, "X-Shopify-Shop-Domain" => "webhookhq-test.myshopify.com", "X-Shopify-API-Version" => "2026-10",
      "X-Shopify-Webhook-Id" => SecureRandom.uuid, "X-Shopify-Triggered-At" => Time.current.utc.iso8601(6),
      "X-Shopify-Hmac-Sha256" => Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", secret, body)) }
  end

  def stripe_body(type)
    object = case type
    when "checkout.session.completed"
      { id: id("cs_test"), object: "checkout.session", amount_total: 4900, currency: "usd", customer: id("cus"), mode: "subscription",
        payment_status: "paid", status: "complete", subscription: id("sub"), customer_details: { email: "jenny.rosen@example.com", name: "Jenny Rosen" } }
    when "invoice.paid", "invoice.payment_failed"
      paid = type == "invoice.paid"
      { id: id("in"), object: "invoice", amount_due: 2900, amount_paid: paid ? 2900 : 0, currency: "usd", customer: id("cus"),
        customer_email: "jenny.rosen@example.com", status: paid ? "paid" : "open", attempt_count: paid ? 1 : 2, subscription: id("sub") }
    when "customer.subscription.created"
      { id: id("sub"), object: "subscription", customer: id("cus"), status: "active", current_period_end: 1.month.from_now.to_i,
        items: { object: "list", data: [ { id: id("si"), price: { id: id("price"), unit_amount: 2900, currency: "usd", recurring: { interval: "month" } } } ] } }
    when "payment_intent.succeeded"
      { id: id("pi"), object: "payment_intent", amount: 4900, amount_received: 4900, currency: "usd", customer: id("cus"), status: "succeeded" }
    else
      { id: id("ch"), object: "charge", amount: 4900, amount_refunded: 4900, currency: "usd", refunded: true, customer: id("cus") }
    end
    { id: id("evt"), object: "event", api_version: "2026-09-30", created: Time.current.to_i, livemode: false, type:,
      data: { object: }, pending_webhooks: 1, request: { id: id("req"), idempotency_key: SecureRandom.uuid } }
  end

  def github_body(type)
    repository = { id: 1_296_269, name: "hello-world", full_name: "octocat/hello-world", private: false, html_url: "https://github.com/octocat/hello-world" }
    sender = { login: "octocat", id: 1, type: "User" }
    case type
    when "push"
      sha = SecureRandom.hex(20)
      { ref: "refs/heads/main", before: SecureRandom.hex(20), after: sha, repository:, sender:, pusher: { name: "octocat", email: "octocat@github.com" },
        commits: [ { id: sha, message: "Fix the webhook handler", timestamp: Time.current.iso8601, author: { name: "Mona Lisa", email: "mona@github.com" },
                     added: [], removed: [], modified: [ "app/webhooks/handler.rb" ] } ] }
    when "pull_request.opened"
      { action: "opened", number: 42, repository:, sender:,
        pull_request: { id: rand(1_000_000..9_999_999), number: 42, state: "open", title: "Verify webhook signatures", user: sender,
                        head: { ref: "verify-signatures" }, base: { ref: "main" }, html_url: "https://github.com/octocat/hello-world/pull/42" } }
    when "issues.opened"
      { action: "opened", repository:, sender:, issue: { id: rand(1_000_000..9_999_999), number: 7, title: "Webhooks arrive twice", state: "open", user: sender } }
    else
      { zen: "Keep it logically awesome.", hook_id: rand(100_000_000..999_999_999), repository:, sender: }
    end
  end

  def shopify_body(type)
    customer = { id: rand(6_000_000_000..6_999_999_999), email: "bob.norman@example.com", first_name: "Bob", last_name: "Norman" }
    case type
    when "orders/create", "orders/paid"
      { id: rand(5_500_000_000..5_599_999_999), name: "#1001", email: customer[:email], created_at: Time.current.iso8601, currency: "USD",
        total_price: "49.00", subtotal_price: "45.00", total_tax: "4.00", financial_status: type == "orders/paid" ? "paid" : "pending",
        customer:, line_items: [ { id: rand(13_000_000_000..13_999_999_999), title: "Webhook mug", quantity: 1, price: "45.00", sku: "MUG-001" } ] }
    when "customers/create"
      customer.merge(created_at: Time.current.iso8601, orders_count: 0, state: "enabled", verified_email: true)
    else
      { id: rand(1_000_000..9_999_999), name: "WebhookHQ test shop", domain: "webhookhq-test.myshopify.com" }
    end
  end

  def id(prefix) = "#{prefix}_#{SecureRandom.alphanumeric(24)}"
end

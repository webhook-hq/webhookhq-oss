require "rails_helper"

RSpec.describe "Instant bins" do
  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
  end

  def create_bin
    host! app_host
    post "/bins"
    response.location
  end

  def deliver_to(bin, body: '{"type":"invoice.paid"}')
    host! ingest_host
    post "/b/#{bin.slug}", params: body, headers: { "Content-Type" => "application/json" }
    response.status
  end

  # The token from the notice the bin's page shows once, right after it's made.
  def token_shown(body = response.body) = body[/id="bin-token".*?data-whq-clipboard-text-value="([^"]+)"/m, 1]

  # The page without what changes on every request (CSRF tokens, CSP nonces) or names the slug.
  def page_without(slug) = response.body.gsub(slug, "SLUG").gsub(/(nonce|content|value)="[^"]*"/, '\\1=""')

  # The bin made by create_bin, its token as shown once, and a browser that never saw it.
  def bin_and_token_in_a_fresh_session
    get create_bin
    token = token_shown
    reset!
    host! app_host
    [ Endpoint.sole, token ]
  end

  def enter_token(bin_or_slug, token)
    post "/bins/#{bin_or_slug.try(:slug) || bin_or_slug}/access", params: { token: }
  end

  it "makes a bin without an account and sends this browser to its page, without a token in the URL" do
    viewer = create_bin
    get viewer

    expect([ viewer, response.status, response.body ]).to match([ end_with("/bins/#{Endpoint.sole.slug}"), 200, include(Endpoint.sole.url, "Waiting for the first webhook") ])
  end

  it "shows the token once, right after the bin is made" do
    get create_bin
    first = token_shown
    get "/bins/#{Endpoint.sole.slug}"

    expect([ Bin.find(Endpoint.sole.slug, first), response.body ]).to match([ Endpoint.sole, exclude(first, "Save this token") ])
  end

  it "asks for the token in a browser that didn't make the bin" do
    bin, token = bin_and_token_in_a_fresh_session
    get "/bins/#{bin.slug}"

    expect([ response.status, response.body ]).to match([ 200, include("Enter this bin").and(exclude(bin.url, token)) ])
  end

  it "looks the same for a bin that doesn't exist as for one this browser has no token for" do
    bin, = bin_and_token_in_a_fresh_session
    pages = [ bin.slug, "nosuchbin1" ].map { |slug| get("/bins/#{slug}") && [ response.status, page_without(slug) ] }

    expect(pages.uniq.size).to eq(1)
  end

  it "opens the bin once its token is entered, and remembers it in the session" do
    bin, token = bin_and_token_in_a_fresh_session
    enter_token(bin, token)
    redirect = response.location
    get redirect

    expect([ redirect, response.status, response.body ]).to match([ end_with("/bins/#{bin.slug}"), 200, include(bin.url, "Waiting for the first webhook") ])
  end

  it "refuses a wrong token with the same neutral answer as a bin that doesn't exist" do
    bin, = bin_and_token_in_a_fresh_session
    answers = [ bin.slug, "nosuchbin1" ].map { |slug| enter_token(slug, "wrong") && [ response.status, page_without(slug) ] }

    expect([ answers.uniq.size, answers.first ]).to match([ 1, [ 422, include("Check it and try again", "Enter this bin") ] ])
  end

  it "logs a refused token by id, never the token" do
    bin, = bin_and_token_in_a_fresh_session
    lines = capture_log { enter_token(bin, "wrong-token-123") }

    expect(lines.join("\n")).to include("Bin token refused reason=wrong_token endpoint_id=#{bin.id}").and(exclude("wrong-token-123"))
  end

  it "limits token tries per IP address" do
    bin, token = bin_and_token_in_a_fresh_session
    10.times { enter_token(bin, "wrong") }
    lines = capture_log { enter_token(bin, token) }

    expect([ response.status, response.body, lines.join("\n") ])
      .to match([ 429, include("Too many tries"), include("Bin token tries rate limited") ])
  end

  it "says an expired bin expired only to someone with its token" do
    bin, token = bin_and_token_in_a_fresh_session
    bin.update!(expires_at: 1.minute.ago)
    statuses = [ "wrong", token ].map { |try| enter_token(bin, try) }

    expect([ statuses, response.body ]).to match([ [ 422, 410 ], include("This bin has expired") ])
  end

  it "shows an expired bin as expired to the browser that made it" do
    create_bin
    Endpoint.sole.update!(expires_at: 1.minute.ago)
    get "/bins/#{Endpoint.sole.slug}"

    expect(response).to have_http_status(:gone)
  end

  it "ignores a token in the URL" do
    bin, token = bin_and_token_in_a_fresh_session
    get "/bins/#{bin.slug}", params: { token: }

    expect(response.body).to include("Enter this bin").and(exclude(bin.url))
  end

  it "keeps tokens out of every link and redirect" do
    redirect = create_bin
    get redirect
    token = token_shown
    pages = [ "", "/events/#{deliver_to(Endpoint.sole) && Event.sole.id}" ].map { |path| host!(app_host) && get(redirect + path) && response.body }

    expect([ redirect, *pages, get("/bins/new") && response.body ].join).to exclude("token=", token)
  end

  it "catches webhooks at in.<domain>/b/<slug>" do
    create_bin
    bin = Endpoint.sole

    expect([ deliver_to(bin), Event.sole.endpoint_id, bin.url ]).to match([ 200, bin.id, end_with("/b/#{bin.slug}") ])
  end

  it "tells a browser that opens the capture URL where to see the bin, and still stores the GET" do
    create_bin
    host! ingest_host
    get "/b/#{(bin = Endpoint.sole).slug}", headers: { "Accept" => "text/html,application/xhtml+xml" }

    expect([ response.status, response.media_type, response.body, Event.sole.http_method ])
      .to match([ 200, "text/plain", include("Received by WebhookHQ", "http://#{app_host}/bins/#{bin.slug}"), "GET" ])
  end

  it "answers a provider's GET to the capture URL with the usual empty 200" do
    create_bin
    host! ingest_host
    get "/b/#{Endpoint.sole.slug}", headers: { "Accept" => "*/*" }

    expect([ response.status, response.body ]).to eq([ 200, "" ])
  end

  it "shows the bin's viewer URL, without the token, next to its capture URL" do
    get create_bin
    bin = Endpoint.sole

    expect(Nokogiri::HTML(response.body).css(".wh-bin-urls code").map(&:text)).to eq([ bin.url, "http://#{app_host}/bins/#{bin.slug}" ])
  end

  it "takes 100 webhooks a day, then answers 429" do
    create_bin
    bin = Endpoint.sole
    statuses = Array.new(Bin::DAILY_LIMIT + 1) { deliver_to(bin) }

    expect([ statuses.tally, Event.count, response.headers["Retry-After"].to_i ]).to match([ { 200 => 100, 429 => 1 }, 100, be_positive ])
  end

  def view_bin_with_event(event_page: false)
    viewer = create_bin
    deliver_to(Endpoint.sole)
    host! app_host
    get(event_page ? "#{viewer}/events/#{Event.sole.id}" : viewer)
    [ response.status, response.body ]
  end

  def an_event_page_without_members_actions
    match([ 200, include("invoice.paid", Event.sole.id).and(exclude("Edit and send", "Send to my tunnel")) ])
  end

  it "shows a bin's events to the browser that made it, without members' actions" do
    expect(view_bin_with_event).to an_event_page_without_members_actions
  end

  it "shows one of a bin's events, without members' actions" do
    expect(view_bin_with_event(event_page: true)).to an_event_page_without_members_actions
  end

  it "asks for the token on an event page in a browser without it" do
    bin, token = bin_and_token_in_a_fresh_session
    deliver_to(bin)
    host! app_host
    pages = [ nil, token ].map { |try| (try.nil? || enter_token(bin, try)) && get("/bins/#{bin.slug}/events/#{Event.sole.id}") && response.body }

    expect(pages).to match([ include("Enter this bin").and(exclude("invoice.paid")), include("invoice.paid") ])
  end

  it "stops accepting webhooks once expired" do
    create_bin
    Endpoint.sole.update!(expires_at: 1.minute.ago)

    expect(deliver_to(Endpoint.sole)).to eq(410)
  end

  context "when people reach the app on another port" do
    around do |example|
      original = Rails.configuration.x.ingest_url
      Rails.configuration.x.ingest_url = "http://in.#{Rails.configuration.x.domain}:8080"
      example.run
    ensure
      Rails.configuration.x.ingest_url = original
    end

    it "points an expired bin's sender at a new bin, with the scheme and port" do
      create_bin
      Endpoint.sole.update!(expires_at: 1.minute.ago)
      deliver_to(Endpoint.sole)

      expect(response.body).to include("Create a new one at http://#{root_host}:8080/new\n")
    end
  end

  it "is deleted with its events once expired" do
    create_bin
    deliver_to(bin = Endpoint.sole)
    bin.update!(expires_at: 1.minute.ago)
    perform_enqueued_jobs { Bin.delete_expired }

    expect([ Endpoint.count, Event.count ]).to eq([ 0, 0 ])
  end

  it "never shows up in an organization's dashboard or API" do
    create_bin

    expect([ Endpoint.sole.workspace_id, Bin.organization.memberships.count ]).to eq([ nil, 0 ])
  end

  it "remembers this browser's bins" do
    create_bin
    get "/bins/new"

    expect(response.body).to include("Your bins in this browser", Endpoint.sole.url, %(href="http://#{app_host}/bins/#{Endpoint.sole.slug}"))
  end

  it "remembers a bin whose token was entered in this browser" do
    bin, token = bin_and_token_in_a_fresh_session
    enter_token(bin, token)
    get "/bins/new"

    expect(response.body).to include("Your bins in this browser", bin.url)
  end

  it "redirects the bare domain's /new to the app" do
    get "/new"

    expect(response).to redirect_to(%r{\Ahttp://app\.webhookhq\.test.*/bins/new\z})
  end

  it "keeps the port when redirecting the bare domain's /new to the app" do
    get "http://#{root_host}:3000/new"

    expect([ response.status, response.location ]).to eq([ 302, "http://#{app_host}:3000/bins/new" ])
  end

  it "keeps https on the default port when redirecting the bare domain's /new to the app" do
    get "https://#{root_host}/new"

    expect(response.location).to eq("https://#{app_host}/bins/new")
  end
end

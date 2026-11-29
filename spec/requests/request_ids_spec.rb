require "rails_helper"

# The request id is ours (RequestIds, CLAUDE.md Logging): a new UUID per request, returned in
# X-Request-Id, never the caller's, whose own id is only logged once, cleaned.
RSpec.describe "Request ids" do
  let(:uuid) { /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/ }

  before { host! app_host }

  it "returns a new UUID in X-Request-Id" do
    get "/sign-in"

    expect(response.headers["X-Request-Id"]).to match(uuid)
  end

  it "ignores a caller's X-Request-Id and returns ours" do
    get "/sign-in", headers: { "X-Request-Id" => "abc-123" }

    expect([ response.headers["X-Request-Id"], request.request_id ]).to match([ uuid, response.headers["X-Request-Id"] ])
  end

  it "ignores a caller who sends the header Rails reads the id from" do
    get "/sign-in", headers: { RequestIds::INTERNAL_HEADER => "chosen-by-caller" }

    expect([ response.headers["X-Request-Id"], response.headers[RequestIds::INTERNAL_HEADER] ]).to match([ uuid, nil ])
  end

  it "logs the caller's own id once, beside ours" do
    lines = capture_log { get "/sign-in", headers: { "X-Request-Id" => "abc-123" } }

    expect(lines.grep(/client_request_id/)).to eq([ "[#{response.headers["X-Request-Id"]}] Request carries a client id client_request_id=abc-123" ])
  end

  it "cleans the caller's id, so it can't break or forge a line" do
    lines = capture_log { get "/sign-in", headers: { "X-Request-Id" => "abc 123\nINFO [AUDIT] forged=1 #{"x" * 200}" } }

    expect(lines.grep(/client_request_id/).sole).to end_with("client_request_id=#{"abc123INFOAUDITforged1#{"x" * 200}".first(128)}")
  end

  it "logs nothing for a caller's id with nothing left once cleaned" do
    lines = capture_log { get "/sign-in", headers: { "X-Request-Id" => "<> !" } }

    expect(lines.grep(/client_request_id/)).to be_empty
  end

  it "tags the request's lines with its id" do
    lines = capture_log { get "/sign-in" }

    expect(lines.grep(/Started GET/).sole).to start_with("[#{response.headers["X-Request-Id"]}] Started GET")
  end

  it "tags them with Cloudflare's CF-Ray too" do
    lines = capture_log { get "/sign-in", headers: { "CF-Ray" => "8c1e2f3a4b5c6d7e-FRA" } }

    expect(lines.grep(/Started GET/).sole).to start_with("[#{response.headers["X-Request-Id"]}] [cf_ray=8c1e2f3a4b5c6d7e-FRA] Started GET")
  end
end

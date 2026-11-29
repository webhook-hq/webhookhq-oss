require "rails_helper"

RSpec.describe "MCP server" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:token) { create(:access_token, organization:) }

  context "with a 2026-07-28 client" do
    it "describes itself on server/discover, with cache hints and no session" do
      mcp "server/discover", token: token

      expect([ response.status, response.headers["Mcp-Session-Id"], response.cookies, mcp_result ])
        .to match([ 200, nil, {}, include("supportedVersions" => [ "2026-07-28" ], "capabilities" => { "tools" => {} }, "ttlMs" => 3_600_000,
                                          "cacheScope" => "public", "resultType" => "complete",
                                          "_meta" => { "io.modelcontextprotocol/serverInfo" => include("name" => "webhookhq", "version" => "1.0.0") }) ])
    end

    it "lists the catalog with cache hints" do
      mcp "tools/list", token: token

      expect(mcp_result).to include("tools" => Array, "ttlMs" => 3_600_000, "cacheScope" => "public", "resultType" => "complete")
    end

    it "refuses Mcp-Method and Mcp-Name headers that don't match the body" do
      answers = [ { "Mcp-Method" => "tools/list" }, { "Mcp-Name" => "inspect_webhook" } ].map do |headers|
        mcp("tools/call", { name: "find_webhooks", arguments: {} }, token:, headers:) && [ response.status, mcp_json.dig("error", "code"), mcp_json["id"] ]
      end

      expect(answers).to eq([ [ 400, -32_020, 1 ] ] * 2)
    end

    it "answers -32020 for a missing Mcp-Method header" do
      mcp "tools/list", token:, headers: { "Mcp-Method" => nil }

      expect([ response.status, mcp_json.dig("error", "code") ]).to eq([ 400, -32_020 ])
    end

    it "names the versions it supports when asked for another" do
      mcp "tools/list", token:, headers: { "MCP-Protocol-Version" => "2099-01-01" }

      expect([ response.status, mcp_json["error"] ]).to match([ 400, include("code" => -32_022, "data" => include("supported" => [ "2026-07-28" ])) ])
    end

    it "answers -32601 for a method it doesn't have" do
      mcp "webhooks/delete", token: token

      expect(mcp_json.dig("error", "code")).to eq(-32_601)
    end

    it "answers -32602 for a tool it doesn't have" do
      mcp "tools/call", { name: "delete_everything", arguments: {} }, token: token

      expect(mcp_json.dig("error", "code")).to eq(-32_602)
    end

    it "answers a parse error, not a 5xx, for a body that isn't JSON" do
      mcp_post "{not json", token:, headers: { "MCP-Protocol-Version" => "2026-07-28", "Mcp-Method" => "tools/list" }

      expect([ response.status, mcp_json.dig("error", "code") ]).to eq([ 400, -32_700 ])
    end

    it "doesn't serve a stream on GET" do
      host! mcp_host
      get "/v1/mcp", headers: { "Authorization" => "Bearer #{token.token}", "Accept" => "text/event-stream", "MCP-Protocol-Version" => "2026-07-28" }

      expect(response).to have_http_status(:method_not_allowed)
    end
  end

  context "with a 2025 client" do
    it "initializes without a session and lists the catalog statelessly" do
      legacy_mcp "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "old", version: "1" } }, token: token
      initialized = [ mcp_result["protocolVersion"], mcp_result.dig("serverInfo", "name"), response.headers["Mcp-Session-Id"] ]
      legacy_mcp "tools/list", token: token, id: 2

      expect([ initialized, mcp_result["tools"], mcp_json["id"] ]).to match([ [ "2025-06-18", "webhookhq", nil ], Array, 2 ])
    end

    it "accepts the initialized notification" do
      host! mcp_host
      mcp_post({ jsonrpc: "2.0", method: "notifications/initialized" }, token:, headers: { "MCP-Protocol-Version" => "2025-06-18" })

      expect([ response.status, response.body ]).to eq([ 202, "" ])
    end
  end

  describe "authentication" do
    it "refuses requests without a token, with a JSON-RPC error and the request id" do
      mcp "tools/list", token: nil

      expect([ response.status, response.headers["WWW-Authenticate"], mcp_json["id"], mcp_json.dig("error", "data") ])
        .to match([ 401, start_with("Bearer"), 1, { "error" => "invalid_token", "request_id" => response.headers["X-Request-Id"] } ])
    end

    it "refuses expired, revoked and malformed tokens" do
      expired = create(:access_token, organization:, expires_at: 1.day.ago)
      revoked = create(:access_token, organization:).tap(&:destroy)
      statuses = [ expired, revoked, "whq_nope" ].map { |bad| mcp("tools/list", token: bad) && response.status }

      expect(statuses).to eq([ 401, 401, 401 ])
    end

    it "lists the tools to any active token" do
      mcp "tools/list", token: token

      expect(response).to have_http_status(:ok)
    end

    context "with a cache that counts" do
      around do |example|
        original = Rails.cache
        Rails.cache = ActiveSupport::Cache::MemoryStore.new
        example.run
      ensure
        Rails.cache = original
      end

      it "rate limits each token" do
        301.times { mcp "tools/list", token: token }

        expect([ response.status, mcp_json.dig("error", "data", "error") ]).to eq([ 429, "rate_limited" ])
      end
    end
  end

  it "writes one audit line and one log line per request, with ids and no arguments" do
    lines = capture_log { mcp "tools/list", token: token }

    expect([ lines.grep(/AUDIT/), lines.grep(/MCP request answered/), lines.grep(/clientInfo|protocolVersion/) ])
      .to match([ [ include("Answered tools/list through MCP", "actor=token:#{token.id}", "outcome=succeeded") ],
                  [ include("method=tools/list", "outcome=ok", "token_id=#{token.id}", "duration_ms=") ], [] ])
  end

  it "sets no cookies and isn't served on other hosts" do
    mcp "tools/list", token: token
    cookies_set = response.headers["Set-Cookie"]
    host! app_host
    post "/v1/mcp"

    expect([ cookies_set, response.status ]).to eq([ nil, 404 ])
  end
end

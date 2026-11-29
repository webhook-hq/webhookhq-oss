# Requests to the MCP server (mcp.<domain>/v1/mcp) as a 2026-07-28 client sends them: the
# protocol version, client identity and capabilities in _meta, and the MCP-Protocol-Version,
# Mcp-Method and Mcp-Name headers. legacy_mcp sends what a 2025 Streamable HTTP client sends.
#
#   mcp "tools/list", token: token
#   mcp "tools/call", { name: "find_webhooks", arguments: { endpoint: "stripe" } }, token: token
#   mcp_result  # => the parsed "result"
module McpHelpers
  MCP_VERSION = "2026-07-28".freeze

  def mcp(method, params = {}, token:, capabilities: {}, headers: {}, id: 1)
    meta = { "io.modelcontextprotocol/protocolVersion" => MCP_VERSION, "io.modelcontextprotocol/clientInfo" => { name: "spec", version: "1.0" },
             "io.modelcontextprotocol/clientCapabilities" => capabilities }
    name = params[:name] || params["name"]
    headers = { "MCP-Protocol-Version" => MCP_VERSION, "Mcp-Method" => method, "Mcp-Name" => name }.compact.merge(headers)
    mcp_post({ jsonrpc: "2.0", id:, method:, params: { _meta: meta }.merge(params) }, token:, headers:)
  end

  def legacy_mcp(method, params = {}, token:, version: "2025-06-18", id: 1)
    headers = method == "initialize" ? {} : { "MCP-Protocol-Version" => version }
    mcp_post({ jsonrpc: "2.0", id:, method:, params: }.compact, token:, headers:)
  end

  def mcp_post(body, token:, headers: {})
    host! mcp_host
    auth = token ? { "Authorization" => "Bearer #{token.respond_to?(:token) ? token.token : token}" } : {}
    post "/v1/mcp", params: body.is_a?(String) ? body : body.to_json,
                    headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" }.merge(auth, headers)
  end

  def mcp_json = JSON.parse(response.body)
  def mcp_result = mcp_json.fetch("result")
  def mcp_structured = mcp_result.fetch("structuredContent")
end

RSpec.configure { |config| config.include McpHelpers, type: :request }

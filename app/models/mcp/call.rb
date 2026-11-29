module Mcp
  # What one request to the MCP server did, for its audit line and log line: the JSON-RPC method,
  # the tool, how it went and the ids it touched. Filled in by Mcp::Server's hook and by the tools
  # (Mcp::Tool), read by Mcp::V1::ServerController. Never holds arguments, bodies or headers.
  class Call
    attr_accessor :method, :tool, :outcome, :reason
    attr_reader :ids

    def initialize
      @ids = {}
    end

    # Public: Names the request for its audit line: the method, and the tool for tools/call.
    #
    # Examples
    #
    #   call.label  # => "tools/call find_webhooks"
    #
    # Returns a String ("?" when the request never reached a method).
    def label = [ method || "?", tool ].compact.join(" ")

    def failed? = outcome == "failed"
  end
end

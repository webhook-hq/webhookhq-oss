# 0021. An MCP server on the official SDK, signed in with access tokens

Status: accepted, 2026-11-17

## Context

Coding agents (Claude Code, Cursor and other MCP clients) should be able to find, inspect, replay and wait for a developer's webhooks while they debug. The MCP specification changed on 2026-07-28: requests are stateless (each carries its protocol version, client identity and capabilities in `_meta`; there is no `initialize` handshake and no `Mcp-Session-Id`), `server/discover` describes the server, `Mcp-Method`/`Mcp-Name` headers mirror the body so proxies can route and rate-limit without parsing it, confirmations come back as `input_required` results the client retries (Multi Round-Trip Requests) instead of requests from the server over an open stream, list results carry cache hints (`ttlMs`, `cacheScope`), and sign-in is OAuth with Client ID Metadata Documents. Sampling, Roots, Logging, the HTTP+SSE transport and dynamic client registration are deprecated. Clients still on 2025 versions keep using the `initialize` handshake.

## Decision

- **Part of the app, at `mcp.<domain>/v1/mcp`.** One more subdomain of the Rails app (like `in.`), served by `Mcp::V1::ServerController` (`ActionController::API`, no cookies). The version is in the path, so a later redesign of the tools can run beside v1 with a dated switch-over instead of breaking people's setups. No separate local server: agents talk to the installation that holds the webhooks.
- **The official Ruby SDK (`mcp` gem, 1.10).** It implements 2026-07-28 (stateless requests, `server/discover`, header checks with `-32020`, unsupported versions with `-32022`, `input_required` with sealed `requestState`, cache hints, tool annotations) and serves 2025 clients' stateless requests on the same URL. A server and transport are built per request (`Mcp::Server.transport`) with `stateless: true` and JSON answers, so no process holds sessions or streams and any web server can answer any request. The SDK reads the raw body; `McpRawBody` stops Rails parsing it into params and logging it.
- **Signed in with the existing access tokens.** `Authorization: Bearer whq_...`, through the same code as the REST API (`AccessTokenAuthentication`, `AccessTokenScope`): personal and service tokens alike see and replay in every workspace of their organization. A missing or bad token gets `401` with a JSON-RPC error. OAuth (an authorization server on `app.`, PKCE S256, Client ID Metadata Documents, no dynamic registration, RFC 9207 `iss`, RFC 8707 `resource`, scopes `webhooks:read` and `webhooks:replay`, a consent page that picks one organization) is a possible follow-up.
- **Sign-in always required.** No anonymous or bin mode: every tool works on an organization's data.
- **No daily cap.** Tool calls are limited only per token, 300 requests a minute (Rails' `rate_limit` in Valkey), like the API's reads: reads are cheap, waits share one check a second, and the CLI does the same work without a cap.
- **Four task-shaped tools, not an API mirror.** `find_webhooks`, `inspect_webhook`, `replay_webhook` and `wait_for_webhook`, with compact results. No `discover`/`execute` layer: it exists for servers with hundreds of tools and would only add steps for four.
- **Replay asks first.** The first call returns a preview and only a confirmed retry sends: an `input_required` result with an `elicitation/create` form for 2026-07-28 clients that declare elicitation; for the rest, a preview with an encrypted, single-use `confirmation` value the client passes back. Annotations (`readOnlyHint: false`, `openWorldHint: true`) let clients ask the user too. It sends through `Replay.send!`, with the same address checks as the web app.
- **Webhook contents are untrusted.** Results mark headers and bodies as third-party data, and the server's instructions and tool descriptions tell agents never to follow instructions found in them.

## Consequences

- The SDK follows the specification, so a new revision is mostly a gem upgrade; its own stateful features (sessions, SSE streams, `subscriptions/listen`) are switched off and must stay off while servers are built per request.
- **Waits share one check.** `wait_for_webhook` waits within the request (no session state), for up to 25 seconds, under the 30-second timeouts reverse proxies commonly use, so a wait always answers and never outlives its client. `Mcp::Arrivals` checks the database once a second for all of a process's waiters in one query (one indexed lookup each, `UNION ALL`), and waiting threads hand back their database connection, so waits cost threads, not queries or connections. A web process that also serves ingest allows one wait at a time (`WHQ_MCP_WAITS_PER_PROCESS`, default 1, counted in memory so it holds without Valkey), so agents can't take the threads ingest needs; a further call checks once and answers that the server is busy, with a `since` to call again with. An installation with many agents can run a separate web process for the MCP host only, with more threads, more waits and fewer database connections (`WHQ_DATABASE_POOL`). Not chosen: a push from `EventProcessor` through Valkey (a write per webhook for a feature few use at once) or fibers (the app's threads, Active Record and gems assume threads).
- People paste a token into their client's configuration; revoking the token (the Access tokens tab) cuts the client off at once.

## Revisit if

- OAuth sign-in is built (this record gets the authorization server details, or a new record replaces the sign-in part).
- Busy answers (`reason=busy` on `MCP request answered` lines) become common: run a web process for the MCP host only, or raise the waits per process with the pool in step.
- The `mcp` gem stops tracking the specification.

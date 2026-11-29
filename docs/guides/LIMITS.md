# Limits and retention

Events, endpoints, destinations, members, workspaces and open tunnels are unlimited. What remains are a few limits that keep the service safe, and how long events are kept.

## Webhooks

A webhook can be up to 2 MB. Larger ones are refused with `413` and aren't stored. Providers send far less than that.

Requests refused with `401` (a missing or wrong secret header, see [Endpoints](ENDPOINTS.md)) aren't stored either.

Instant bins have their own limits: 100 webhooks a day (then `429` until the next day, UTC), and deletion with their events after 7 days.

## Retention

Events are kept for the instance's retention, then deleted with their deliveries. Whoever runs the instance sets it with `WHQ_RETENTION_DAYS` (30 days by default). The event list says how long, like "Kept for 30 days".

## API and MCP rate limits

| | Limit |
|---|---|
| [API](../API.md) | 600 requests a minute per access token |
| [MCP server](../MCP.md) | 300 requests a minute per access token |

There's no daily cap on either. Past the limit you get `429`; wait a moment and try again.

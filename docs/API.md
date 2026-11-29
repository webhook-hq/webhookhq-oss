# WebhookHQ REST API (v1)

Manage endpoints and read events from your own code: CI pipelines, scripts, dashboards. Reading endpoints and events is what the CLI uses; creating, renaming and deleting endpoints works the same way.

The examples use the addresses of the docker compose quick start ([Self-hosting](SELF-HOSTING.md)); on your own domain the API is at `https://app.<your domain>/api/v1`.

## Authentication

Create an access token on the **Access tokens** tab and send it as a bearer token:

```sh
curl http://app.localhost:8080/api/v1/endpoints -H "Authorization: Bearer whq_..."
```

- **Personal tokens** act as you: they see and change every workspace of the organization, as you can. They stop working if you leave the organization.
- **Service tokens** (owners and admins) see the whole organization.

Each token can make 600 requests a minute; past that you get `429`.

## Errors

Errors are JSON with a machine-readable `error`, a human `message` and the `request_id` (also in every response's `X-Request-Id` header; search the logs for it, or quote it to whoever runs your instance, to find the request):

```json
{ "error": "not_found", "message": "No such endpoint, or this token can't see it.", "request_id": "3f2a9c1e-5b7d-4e8a-9f60-2c4d8e1b7a35" }
```

| Status | `error` | When |
|---|---|---|
| 400 | `invalid_time`, `invalid_jsonpath` | A malformed `before`/`since` time or `q` expression |
| 401 | `invalid_token` | Missing, expired or revoked token |
| 404 | `not_found` | No such record, or the token can't see it |
| 422 | `invalid` | Validation failed; `errors` lists them by field |
| 429 | `rate_limited` | Over 600 requests a minute |

## Endpoints

| Request | Does |
|---|---|
| `GET /api/v1/endpoints[?workspace=<slug>]` | Lists endpoints |
| `GET /api/v1/endpoints/:slug` | One endpoint |
| `POST /api/v1/endpoints` | Creates one: `workspace` (slug, required), `name` (required), `slug` (optional; random when left out) |
| `PATCH /api/v1/endpoints/:slug` | Renames it: `name`; `slug` too until webhooks have arrived |
| `DELETE /api/v1/endpoints/:slug` | Deletes it and its events |

```json
{ "endpoint": { "id": "07b7…", "name": "CI run", "slug": "ci-run-4821", "url": "http://in.localhost:8080/acme/ci-run-4821",
                "workspace": "production", "protected": false, "created_at": "2026-10-27T05:17:48Z" } }
```

## Events

`GET /api/v1/events?endpoint=<slug>` lists an endpoint's events, newest first, without bodies:

| Parameter | |
|---|---|
| `type`, `source` | Exact event type (`invoice.paid`) or sender (`Stripe`) |
| `status` | Delivery state: `delivered`, `failed` or `pending` |
| `range` | `1h`, `24h`, `7d` or `30d` |
| `since`, `before` | ISO 8601 times; page back by passing the previous response's `next_before` as `before` |
| `q` | Search: ids, types and paths partly, body text exactly. Starting with `$` it's JSONPath over JSON bodies (`$.data.object.customer == "cus_123"`), limited to the last 24 hours unless `range` is set |
| `limit` | 1–100, default 50 |

```json
{ "events": [ { "id": "b8df…", "endpoint_id": "4ed3…", "received_at": "2026-10-27T04:56:45.997106Z", "method": "POST",
                "path": "/webhooks", "query": null, "content_type": "application/json", "size": 82,
                "event_type": "charge.refunded", "source": "Stripe" } ],
  "has_more": true, "next_before": "2026-10-27T04:56:45.997106Z" }
```

`GET /api/v1/events/:id` returns one event in full: the fields above plus `headers`, `body` (text, or base64 when `body_encoding` is `base64`), `source_ip` and its `deliveries` (state, attempts, last status). A delivery's state is `pending`, `succeeded`, `failed`, or `cancelled` (its destination was removed).

## Example: check a CI run received what it should

```sh
curl -s "http://app.localhost:8080/api/v1/events?endpoint=ci-run-4821&type=push" \
  -H "Authorization: Bearer $WHQ_TOKEN" | jq '.events | length'
```

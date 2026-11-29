# Get started

In about five minutes you'll have a webhook URL, see your first webhook arrive, read it in full, forward it to a server or your laptop, and send it again.

This assumes WebhookHQ is running: [Self-hosting](SELF-HOSTING.md) starts it with docker compose. The examples use the addresses of the docker compose quick start (the guide); on your own domain they're `https://app.<your domain>`, `https://in.<your domain>` and `https://mcp.<your domain>`.

## Try it without an account

Open [localhost:8080/new](http://localhost:8080/new) and click **Create a bin**. You get an instant bin:

- a capture URL like `http://in.localhost:8080/b/k3x9p2q7m4` to paste into Stripe, GitHub or anything that sends webhooks,
- a viewer URL to open the bin again, and a token. Copy the token: it's shown once, and other browsers ask for it.

A bin takes 100 webhooks a day and is deleted with its events after 7 days. For URLs that last, forwarding and replay, sign up.

## Sign up and create an endpoint

1. Sign up at [app.localhost:8080/sign-up](http://app.localhost:8080/sign-up) with your email and a password (then follow the link in the confirmation email), or with GitHub when it's set up.
2. On **Set up your organization**, give your organization a name (usually your company or team) and, if you like, invite your teammates. You can skip this and change it later.
3. You land in the Default workspace. Click **New endpoint**, name it after what sends to it ("Stripe test"), and click **Create endpoint**.

Your endpoint's URL starts with your organization:

```text
http://in.localhost:8080/acme/acme-stripe-test
```

The last part is random, like `k3x9p2q7m4`, unless you choose it. Click **Copy URL** at the top of the endpoint's page.

## Send a test webhook

The empty endpoint page says **Waiting for the first webhook** and shows a command to try. Run it in your terminal:

```sh
curl -X POST http://in.localhost:8080/acme/acme-stripe-test \
  -H "Content-Type: application/json" \
  -d '{"type": "test.event", "hello": "world"}'
```

WebhookHQ answers `200` straight away, and the webhook appears on the page within about two seconds. You don't need to refresh.

For a real one, paste the URL into a provider: in Stripe, add it as a webhook endpoint and send a test `invoice.paid`; in GitHub, add it under the repository's Settings → Webhooks and GitHub sends a `ping`.

**Send test event** on the endpoint's page sends a realistic Stripe, GitHub or Shopify event signed with your secret. See [Signatures](guides/SIGNATURES.md).

## Inspect it

Click the webhook in the list. You see its method, path, sender (`Stripe`, `GitHub`), size, time and sender's IP address, and tabs for:

- **Body**: JSON and XML pretty-printed and as a tree, or the raw body exactly as sent.
- **Headers** and **Query**, and **Form** for form-encoded bodies.

**Copy as cURL** and **Copy as fetch** turn it into a command with the original headers and body. Use the search box to find events by id, type, path or body, or a JSONPath like `$.data.object.customer == "cus_123"`. More in [Endpoints](guides/ENDPOINTS.md).

## Forward it

**To a server:** on the endpoint's page, click **Settings**, then under **Forwarding** enter a **Destination URL** such as `https://api.acme.dev/webhooks/stripe` and click **Start forwarding**. Every new webhook is sent there with the same method, headers and body, and failures are retried. See [Forwarding](guides/FORWARDING.md).

**To your laptop:** install the [CLI](CLI.md), create a token on the **Access tokens** tab, then:

```sh
export WHQ_API_URL=http://app.localhost:8080
whq login
whq listen 3000 --endpoint acme-stripe-test
```

Each new webhook arrives at `http://localhost:3000`, and what your app answers shows in the terminal and in the event's deliveries.

## Replay it

Fixed a bug? Send the same webhook again:

- **Send to my tunnel** on the event, while `whq listen` runs, sends it to your app unchanged.
- **Edit and send** lets you change the method, path, headers or body and send it to a destination, any public URL or your tunnel.
- From the terminal: `whq replay 3f9a2c1 3000`, with the event's short id.

Replays show in the event's deliveries with your server's answer. See [Replay](guides/REPLAY.md).

## Next steps

- [Endpoints](guides/ENDPOINTS.md): URLs, secret headers, search, custom responses.
- [Forwarding](guides/FORWARDING.md): destinations, retries, pausing and the delivery timeline.
- [Signatures](guides/SIGNATURES.md): find out why a signature check fails.
- [Replay](guides/REPLAY.md): send webhooks again, edited or not.
- [Teams and access](guides/TEAMS.md): members, workspaces, roles and tokens.
- [Limits and retention](guides/LIMITS.md): the few limits there are, and how long events are kept.
- Reference: [CLI](CLI.md), [API](API.md), [MCP server](MCP.md).
- Running it: [Self-hosting](SELF-HOSTING.md).

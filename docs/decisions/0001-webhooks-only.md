# 0001. Webhooks only

Status: accepted, 2026-10-25; the self-hosted, open-source edition 2026-11-20

## Context

The previous WebhookHQ bundled three products in one Rails app: Relay (webhooks), Compose (an API client) and Pulse (MQTT). The extra modules made every part harder to change and the product harder to explain.

## Decision

WebhookHQ captures, debugs and delivers webhooks, nothing else: no API client, no MQTT, no general-purpose tunnel (the tunnel only carries webhooks). This repository is its open-source edition, which people run themselves: one Rails app and its processes in one Docker image (`docs/SELF-HOSTING.md`), with every feature on and no limits (one plan, Self-hosted).

## Consequences

Every feature is judged by whether it helps someone receive, understand or deliver a webhook. The app runs on any domain (`WHQ_DOMAIN`) with Postgres and Valkey, and nothing in it may assume one particular installation: the only other service it uses is an optional SMTP server for email, and none is tied to a particular cloud provider.

## Revisit if

People repeatedly ask for something adjacent that webhooks alone can't serve.

---
name: whq-route
description: Add or change a controller action or route in WebhookHQ: app pages (app.<domain>) and the JSON API (app.<domain>/api/v1). Covers tenant scoping, roles, audit messages, redirects, API tokens, errors and paging, docs/API.md and request specs.
---

# Controllers and routes

Rules: `app/controllers/CLAUDE.md`, root `CLAUDE.md` (Hosts, Tenancy, Audit). Worked examples: `Workspaces::EndpointResponsesController` with `spec/requests/app/endpoint_responses_spec.rb`; for the API, `Api::V1::EndpointsController` with `spec/requests/api/endpoints_spec.rb`.

## App pages

1. **Route** in `config/routes.rb`, inside the app host's scope, under `/:organization_slug` (organization pages, controller in `Organizations::`) or `/:organization_slug/:workspace_slug` (workspace pages, `Workspaces::`). Prefer `resource`/`resources` with `only:`. Paths are lowercase with dashes (`access-tokens`). Link across hosts with `_url` helpers, never `_path`.
2. **Scope** with `include OrganizationScoped` or `include WorkspaceScoped`. Load records only through the current tenant: `current_workspace.endpoints.find_by!(slug: ...)`, `current_organization.invitations.find(...)`. Anything else is a 404, never another organization's record.
3. **Who may do it**: every member works in every workspace (endpoints, destinations, replays). Organization settings, members, invitations and workspaces need an owner or admin: `before_action :require_manager` (`OrganizationScoped`); deleting the organization needs the owner (`require_owner` in `Organizations::SettingsController`).
4. **Params** with `params.expect(model: [ ... ])`.
5. **Respond**: after a change, `redirect_to ..., notice: "<what happened>.", status: :see_other`; on invalid input render the form again with `status: :unprocessable_content` (or redirect with `alert:` for small panel forms). Notices are short, plain sentences that end with a full stop.
6. **Audit message** for every action in `config/audit.yml`, under the controller path (`workspaces:` → `endpoint_responses:` → `update: "Changed the custom response of %{endpoint}"`). Interpolate only URL params, loaded records (`@endpoint`, `@destination`...) or values passed with `audit(key: value)`; never bodies, secrets or payloads. `spec/requests/audit_messages_spec.rb` fails without it.
7. **Versions**: a new organization-owned model records history with `include Versioned` (`whq-data`).

## API v1

1. **Route** under the `api/v1` namespace in `config/routes.rb`; resources by slug or id, JSON only. Change `docs/API.md` with the code: people script against it, and the CLI and MCP server use it.
2. **Controller** in `app/controllers/api/v1/`, inheriting `Api::V1::BaseController` (Bearer access token, no session, no CSP, rate limited per token; `Current.organization`, `Current.user` for personal tokens). Start with a comment listing its routes and parameters, like `EventsController`.
3. **Scope** through `accessible_workspaces` / `accessible_endpoints` (`AccessTokenScope`: a token, personal or service, sees every workspace of its organization). Unknown or inaccessible records are 404.
4. **Input**: `params.require`/`permit`; filters on events go through `EventQuery` (shared with the event list and exports).
5. **Output**: serialize with `EventJson` (add a method there for a new resource), stable keys, ISO 8601 times, slugs rather than internal ids where people know slugs. Lists are newest first with `limit` (default 50, max 100) and cursor paging (`has_more`, `next_before`), like events.
6. **Errors**: `render_error(status, "code", "Message that says what to do.")` → `{ "error": code, "message": ... }`; invalid records with `render_invalid(record)` (422 with `errors`). Never a 500 for bad input; never echo secrets.
7. **Audit**: a message per action under `api: v1: <controller>:` in `config/audit.yml`.
8. **Docs**: `docs/API.md`: the route, parameters, an example request (`curl` with `Authorization: Bearer whq_...`) and response, errors. Keep the existing section style. A change the `whq` CLI relies on (`docs/CLI.md`: the tunnels API and `TunnelChannel`) must keep working with released CLI versions.

## Request specs

In `spec/requests/app/<feature>_spec.rb` (`host! app_host`, `sign_in user`) or `spec/requests/api/<resource>_spec.rb` (an `api(method, path, **params)` helper sending the Bearer token as JSON). Cover:

- the happy path (the record changed, the notice, or the JSON shape);
- invalid input (the message the user sees, or the status and `error` code);
- a member who may not do it (redirect with alert, nothing changed);
- tenant isolation: another organization's or workspace's record is a 404, and a token never reaches another organization;
- paging where there is a list.

A page people interact with also gets a system spec (`whq-tests`).

## Checklist

- [ ] Route under the right scope; `_url` helpers
- [ ] Records loaded only through `current_organization`/`current_workspace` (or `accessible_*` in the API)
- [ ] Role check where it's organization-wide
- [ ] `config/audit.yml` message
- [ ] Request specs for success, invalid input, roles, isolation
- [ ] `docs/API.md` for API changes

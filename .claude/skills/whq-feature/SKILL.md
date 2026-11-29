---
name: whq-feature
description: Build a WebhookHQ change end to end, from an issue or request to tested, verified, documented code ready for review. Use for any feature, fix or refactor in this repository; it says which other whq- skills cover each part.
---

# Building a change

The loop for every change. The other `whq-*` skills cover the parts; the rules live in the `CLAUDE.md` files.

## 1. Understand

- Read the issue or request. Write down the acceptance criteria: what someone can do afterwards, and what must stay true. If there are none, write them before anything else.
- Read the root `CLAUDE.md`, the `CLAUDE.md` of every folder you'll touch, and the relevant `docs/decisions/` records.
- A question only a maintainer can answer (product behaviour, copy that makes a promise, anything a decision record covers): ask it on the issue rather than guessing.

## 2. Plan

List the files to change, the spec that proves each criterion, and the skills that apply:

| Change | Skill |
|---|---|
| Controller, route, permission, API v1 endpoint | `whq-route` |
| App page, form, layout | `whq-ui` |
| React component or Stimulus controller | `whq-component` |
| Model, migration, data | `whq-data` |
| Anything near ingest (`in.` host, `Endpoint.lookup`, `Ingest::*`) | `whq-ingest` |
| Delivery to destinations, replay | `whq-forwarding` |
| Specs | `whq-tests` (always) |

Keep the change to what was asked; if it turns out much bigger than expected, finish a coherent part and suggest how to split the rest.

## 3. Specs first

Write the failing specs for each criterion (`whq-tests`), then make them pass. A bug fix starts with a spec that reproduces it.

## 4. Build

Follow the area's skill and match the code around you: naming, comment density, idiom. Prefer an established gem over new code of our own. The rules that apply everywhere: tenant scoping (`current_organization`, never `Organization.find`), never log payloads or secrets, settings through `WhqEnv` (and a line in `.env.example`), an audit message for every new route, UUID keys, a log line with the shared keys for every new path (root `CLAUDE.md`, Logging).

## 5. Check

```sh
bin/conventions && bin/rubocop && bundle exec rspec
```

Run `bin/ci` before calling it done. Fix failures; never skip, delete or loosen a spec, a check or a rule to get green. If a check is wrong, say so in the pull request.

## 6. Verify

- UI changes: `script/browser_check <paths>` (desktop and a 360px phone, light and dark), and look at every screenshot.
- Interactive changes: a system spec covers them and passes.
- Bugs: reproduce the original problem and show it's gone.

## 7. Document

- The area `CLAUDE.md` when a rule changes; `docs/API.md`, `docs/CLI.md`, `docs/MCP.md` or `docs/guides/` when behaviour people see changes; `docs/SELF-HOSTING.md` and `.env.example` for a new setting.
- A decision record in `docs/decisions/` (and its line in the index) for an architectural choice.
- TomDoc comments on new public classes and methods (root `CLAUDE.md`, Engineering principles).
- A rule the work turned up that isn't written down: a `bin/conventions` check when a pattern can catch it (`lib/conventions.rb`), otherwise the area `CLAUDE.md`.

## 8. Pull request

Open a pull request whose title is a one-line Conventional Commit (lowercase, at most 72 characters; CI runs `bin/check-commit-message` on it): it is squash-merged, so the title becomes the commit on `main`. Separate things go in separate pull requests (a bug found along the way gets its own `fix:`).

## 9. Report

In the pull request: what changed, each acceptance criterion with its evidence (spec, screenshot, check), and what isn't covered.

## Checklist

- [ ] Acceptance criteria written; area `CLAUDE.md` files and decisions read
- [ ] A failing spec per criterion, now passing; no spec weakened
- [ ] `bin/ci` green
- [ ] UI checked in the browser (both widths, both schemes); interactions covered by system specs
- [ ] Docs updated; new rules recorded
- [ ] One pull request per change, with a one-line Conventional Commit title

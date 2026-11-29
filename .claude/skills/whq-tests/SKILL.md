---
name: whq-tests
description: Write or change WebhookHQ specs: which kind to write (model, request, job, system, mailer), the project's spec style and helpers, and what counts as covered. Use for every change; a change isn't done without specs that prove it.
---

# Specs

Rules: root `CLAUDE.md` (Tests). RSpec, factories in `spec/factories/`, helpers in `spec/support/`.

## Which spec

| What changed | Spec | Where |
|---|---|---|
| Validations, normalizations, scopes, domain rules | model | `spec/models/` |
| A controller action: response, redirect, what was saved, roles, tenant isolation | request | `spec/requests/app/`, `api/`, `ingest/`, `mcp/` |
| Anything a person does in the browser: Stimulus, components, forms through Ant Design fields, live updates, toasts | system | `spec/system/` |
| Jobs, delivery, retries | job or model | `spec/jobs/`, `spec/models/forwarding/` |
| An email | preview plus `spec/mailers/emails_spec.rb` renders it | `spec/mailers/` |
| A form builder or helper | unit | `spec/form_builders/`, `spec/helpers/` |
| `lib/` code | unit | `spec/lib/` |

A bug fix starts with a spec that fails because of the bug. Critical paths always get specs: ingest, storage, forwarding, retries, replay, signatures, tenant isolation.

## Style

- One behaviour per example, named as a sentence about it ("refuses a wrong code"). Arrange, act, then one `expect`; to check several things, compare an array: `expect([ response.status, record.reload.name ]).to eq [ 200, "Acme" ]`. (System specs may have a checkpoint per step.)
- `let` for setup, `let!` when it must exist before the request; factories (`create(:organization, slug: "acme")`), memberships with an explicit role (`create(:membership, organization:, user:, role: "member")`).
- Request specs: `host! app_host` (or `ingest_host`, `mcp_host`; the default is the bare domain), `sign_in user` (Devise helpers), plain Rails params.
- Time: `travel`, `freeze_time` (`ActiveSupport::Testing::TimeHelpers`). Two-factor: `current_totp(user)`.
- Jobs and emails: tag the example `:perform_jobs` to run them inline (`perform_enqueued_jobs`), then read `ActionMailer::Base.deliveries`.
- HTTP: WebMock blocks the network; stub destinations with `stub_request`. Host names resolve to a public address in specs (`spec/support/forwarding.rb`).
- Log lines: `capture_log { ... }` returns the lines written, to check a line's keys and that nothing personal is in it.
- Never create records in the test database outside specs.

## System specs

`spec/support/system.rb`: Capybara with Cuprite (headless Chrome), the app on its real hosts, JavaScript errors fail the spec. Helpers:

- `sign_in user` (through the form), `visit_app "/acme/production"`;
- `fill_in_field "Label", with:` and `choose_option "Label", "Option"` for Ant Design fields;
- `expect_toast "Saved."`;
- `send_webhook(endpoint, body, headers)` through the ingest host, then `EventProcessor.process_batch`.

Walk the flow a person takes, check what they'd see at each step, and finish with what was saved. See `spec/system/destinations_and_replay_spec.rb`.

## Proving the specs work

When a spec passes on the first try, break the code it covers (comment out the line, skip the broadcast) and check it fails, then restore. Mention it in the pull request.

## Never

Delete, skip (`skip`, `pending`, `xit`, `focus`), or loosen an existing expectation to get green. If a spec is wrong, fix it and say why; if you're unsure, leave it failing and ask.

## Checklist

- [ ] The right kind of spec for each change; a failing spec first for a bug
- [ ] Roles and tenant isolation covered for new actions
- [ ] System spec for anything interactive
- [ ] Checked that new specs fail without the change
- [ ] Nothing weakened; `bundle exec rspec` green

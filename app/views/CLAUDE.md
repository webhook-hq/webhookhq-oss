# App pages

Rules for building pages on `app.<domain>`. Components and styles: `app/javascript/CLAUDE.md`.

## ERB or Ant Design

- React + turbo-mount is only for individual UI elements, never for rendering whole pages or sections. Page structure, headings, text and layout are ERB with `wh-` CSS classes.
- Which elements use what:
  - **Ant Design via turbo-mount:** text inputs (`Input`, `Password`, `TextArea`), selects, date and time pickers, dropdown menus, and later tables, modals and similar complex widgets.
  - **Native HTML + `wh-` classes:** buttons and links (`.wh-button`, `--primary`, `--text`, `--link`, `--danger`, `--small`, `--large`, `--block`, `--icon` with an inline SVG from `app/views/shared/icons` and an `aria-label`), headings, text, layout, tags, alerts and cards, choices between a few described options as radio cards (`.wh-choices` / `.wh-choice`), and repeatable name/value rows (`.wh-key-value` + `whq_key_value_controller.js`: rows of form-builder inputs with a `name:` override, added from a `<template>` with + and removed with a trash button).
- Rails passes data in through `turbo_mount "Name", props: { ... }`. Server-rendered views stay the source of truth.
- No long utility chains and no inline `style=` attributes in views: a repeated pattern becomes a `wh-` class (`app/javascript/styles/app/components/`).

## Forms

- Forms are normal Rails forms. `ApplicationFormBuilder` (the default builder) turns `f.text_field`, `f.email_field`, `f.password_field`, `f.text_area`, `f.select` and friends into Ant Design components, each next to a Rails hidden field with the field's `name` and value. The form submits the hidden field (natively, with Turbo and CSRF); the component gets the value, `id` and error status but no `name`. The plain field is never shown, so forms need JavaScript.
- Options that need a description are radio choice cards, not selects (a select truncates them). Lists of name/value pairs are key-value rows, not a "Name: value" text area.
- Order fields logically: the big decision first, details after, submit last.

## Layout and patterns

- Panels, lists and page sections use the full width of the page; the fields inside forms keep a readable width (`.wh-form`). Wizard-like pages opt into a narrow column with `.wh-stack--narrow`.
- Every page must fit a 360px-wide phone with no sideways scrolling: `.wh-main` is a single `minmax(0, 1fr)` column, long URLs and ids use `overflow-wrap: anywhere`, multi-column form rows stack below 40rem, and the top bar truncates switcher labels (the colour scheme switch moves to account settings on phones).
- Check new UI in light and dark (`app/javascript/CLAUDE.md`), with realistic data and with empty states, and check that panels and their contents line up.
- Settings (account and organization) are panels in the app shell, with horizontal tabs rather than a sidebar.
- Destructive actions get a danger row in settings that links to their own confirmation page, never an inline `<details>` form; the confirmation re-checks identity (`User#confirm_identity`).
- Flash messages are one component (`shared/_message`, `.wh-message`, `whq_message_controller.js`; kinds from `FlashHelper`), rendered by the application and public layouts. Errors and warnings (`alert`, `error`, `warning`) sit inline at the top of the page content, above the page header and full width (`shared/_flash_alerts`, `.wh-message--inline`, `role="alert"`), with an icon and a Dismiss button, and stay until dismissed. Notices (`notice`) are a toast at the top centre just under the top bar (`shared/_toasts` inside the sticky header, `.wh-message--toast`, `role="status"`), fading after 5 seconds unless hovered or focused. Nothing goes in a corner. Messages a script shows follow the same split: a confirmation is a toast (or the button's own label, like "Copied"), an error is an inline alert. The auth layout shows both inline in its card (`shared/_flash`). Specs use `expect_toast` and `expect_alert`.
- Events are titled by their type, or by their short id (`Event#short_id`) when they have none.

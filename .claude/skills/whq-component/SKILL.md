---
name: whq-component
description: Add or change a React component (Ant Design via turbo-mount) or a Stimulus controller in the WebhookHQ app, including new form field types. Use when a page needs a widget, an Ant Design field or browser behaviour.
---

# Components and Stimulus controllers

Rules: `app/javascript/CLAUDE.md` (components are pure UI, behaviour in Stimulus, lazy loading) and `app/views/CLAUDE.md` (which elements are components at all). Most interactive things are a plain Stimulus controller on ERB; reach for React only for Ant Design widgets (fields, selects, dropdowns).

## A Stimulus controller (page behaviour)

1. `app/javascript/controllers/<name>_controller.js` (registered automatically; the file name starts with `whq_`, so `whq_foo_bar_controller.js` is `data-controller="whq-foo-bar"`; `bin/conventions` checks the prefix). Start with a comment saying what it does and a usage example, like `whq_onboarding_controller.js` or `whq_key_value_controller.js`.
2. Targets, values and actions in the ERB (`data-<name>-target`, `data-action="click-><name>#method"`). Keep state in the DOM; no fetch for things a Rails form or link can do (Turbo handles them).
3. A system spec that clicks through it (`whq-tests`).

## A React component (an Ant Design widget)

1. `app/javascript/components/<Name>.jsx`: a thin wrapper over **one** Ant Design component, named after it, passing props through (`Input.jsx`, `Dropdown.jsx`). Start with a comment: what it wraps, where it's used, its props.
2. Pure UI: render props, call callback props. No `fetch`, `Turbo.visit`, `window.location`, CSRF or application state (`bin/conventions` checks). Local UI state (open, current text) is fine. Inside it, use Ant Design props, then `theme.useToken()`; no hard-coded colours.
3. Behaviour it needs goes in `app/javascript/controllers/turbo_mount/<name>_controller.js`, extending `TurboMountController`, adding callbacks in `componentProps`; the controller does requests, navigation and form submission.
4. Mount it from ERB with `turbo_mount "<Name>", props: { ... }`; put markup inside the block that looks like the mounted result, so nothing shifts while it loads (see `shared/_switcher.html.erb`).
5. Components load lazily (`turbo_mount/index.js` registers them). Never import one statically from an entrypoint or controller.

## A new form field type

Worked example: the password field (`components/Password.jsx`, `controllers/turbo_mount/password_controller.js`, `ApplicationFormBuilder#password_field`).

1. A component wrapping the Ant Design field (`components/Password.jsx` wraps `Input.Password`), receiving `defaultValue` and `onChange`.
2. A controller in `controllers/turbo_mount/<name>_controller.js` extending `lib/form_field_controller.js`, which copies the value into the hidden Rails field and fires `input`/`change` (`password_controller.js` needs nothing more). Convert the component's value into what Rails expects when it isn't a plain string (an ISO string for a date, not an object).
3. A helper in `ApplicationFormBuilder` (`app/form_builders/application_form_builder.rb`) calling `mount("<Name>", method, options, value)`, like `password_field`, plus a spec in `spec/form_builders/application_form_builder_spec.rb`.
4. A system spec that fills it and checks the saved value (`spec/system/sign_up_spec.rb` fills the password field).

## Check

- `script/browser_check` on a page using it: no console errors, no "interactive field never rendered", both schemes.
- A system spec exercising it; JavaScript errors fail system specs.
- Pages without components still load only Turbo and Stimulus up front (check that the entrypoint didn't grow).

## Checklist

- [ ] Stimulus for behaviour; React only for an Ant Design widget
- [ ] Component wraps one Ant Design component, pure, documented props
- [ ] Behaviour in its `turbo_mount/` controller; lazily loaded
- [ ] Placeholder markup that matches the mounted result
- [ ] System spec; browser check clean in light and dark

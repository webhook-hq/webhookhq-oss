---
name: whq-ui
description: Build or change a page of the WebhookHQ app (app.<domain>): ERB structure with wh- classes, Rails forms whose fields become Ant Design components, layout and UI patterns, copy. Use for any view, partial or app CSS change.
---

# App pages

Rules: `app/views/CLAUDE.md` (what is ERB and what is Ant Design, forms, patterns) and `app/javascript/CLAUDE.md` (theme, styles, light and dark). Look at a neighbouring page first and match it: `organizations/settings/show.html.erb` (panels, forms, danger rows), `workspaces/endpoints/edit.html.erb` (several panels, key-value rows).

## Page structure

```erb
<% content_for :title, "Settings · #{@organization.name}" %>

<header class="wh-page-header">
  <div>
    <p class="wh-page-header__eyebrow">Production</p>        <%# optional context %>
    <h1 class="wh-page-header__title">Settings</h1>
    <p class="wh-page-header__lead">One or two sentences.</p> <%# optional %>
  </div>
  <div class="wh-page-header__actions">…buttons…</div>         <%# optional %>
</header>

<section class="wh-panel">
  <h2 class="wh-panel__title">General</h2>
  <%= form_with model: …, url: …_url(…), class: "wh-form" do |f| %>
    <%= render "shared/form_errors", record: … %>
    <div class="wh-field">
      <%= f.label :name, "Organization name", class: "wh-field__label" %>
      <%= f.text_field :name, required: true, maxlength: 100 %>
      <p class="wh-field__hint">What it's for, in one sentence.</p>
    </div>
    <div class="wh-form__actions"><button type="submit" class="wh-button wh-button--primary">Save changes</button></div>
  <% end %>
</section>
```

- More panels follow with `wh-panel wh-panel--spaced`. Lists are `wh-list` with `wh-list__item`; empty states are `wh-empty` (`__title`, `__text`) and say what to do next.
- Fields side by side: `wh-form__row wh-form__row--two` (they stack on phones).
- Facts (counts, role): `wh-facts`. Tags: `wh-tag`. Alerts: `wh-alert` (`--error`, `--warning`, `--success`); notices come from the flash as toasts.

## Forms and fields

- Normal Rails forms. `f.text_field`, `email_field`, `password_field`, `text_area`, `select` become Ant Design components automatically (`ApplicationFormBuilder`); pass Ant Design props as options (`addonBefore:`, `showSearch: true`).
- A choice between a few described options: radio cards (`wh-choices` with `label.wh-choice`, `__title`, `__text`), not a select.
- Name/value pairs: `render "shared/header_rows", f:, name:, pairs:, legend:` (key-value rows with + and trash).
- Order: the main decision first, details after, the submit button last.
- Destructive actions: a `wh-danger-row` that links to their own confirmation page, which re-checks identity (`User#confirm_identity`). Never an inline `<details>` form.

## Styles

- New reusable styling is a `wh-` class in `app/javascript/styles/app/components/<area>.css`, built only from `var(--wh-*)` tokens, imported in `entrypoints/application.css`. Tailwind utilities only for one-off layout tweaks. No `style=` attributes, no hard-coded colours (`bin/conventions` checks).
- Panels and lists use the page's full width; form fields keep a readable width (`wh-form`); wizard-like pages use `wh-stack--narrow`.
- 360px phones: no sideways scrolling, long URLs and ids wrap (`overflow-wrap: anywhere`).
- Light and dark: tokens only; mix accent colours with `--wh-color-text` when used as text.

## Copy

Short and plain. Headings name the thing ("Destinations", not "Manage your destinations"). Buttons say what happens ("Start forwarding", "Send invitation"). Hints answer "what is this for" in one sentence. Messages say what happened and, for errors, what to do. Use the words on the page: an error about the "URL" field says URL, not "slug".

## Finish

- `script/browser_check <paths>` on every page you touched (desktop and a 360px phone, light and dark; it signs in as a preview user in the development database), then look at every screenshot: the checks can't see layout, alignment or copy.
- A system spec for anything people click or fill in (`whq-tests`).
- New behaviour on a page usually needs a route change too (`whq-route`).

## Checklist

- [ ] Matches the neighbouring pages' structure and classes
- [ ] Choice cards, key-value rows, danger rows where they apply
- [ ] Only tokens; no inline styles; new classes in the area's CSS file
- [ ] Copy uses the page's words; errors say what to do
- [ ] Browser check clean and every screenshot looked at; system spec for interactions

# 0008. Server-rendered pages with React widgets

Status: accepted, 2026-10-26

## Context

The product needs rich inputs (selects, date pickers, tables) and a consistent design, without a separate single-page app to build and keep in step with Rails.

## Decision

Rails renders every page (Turbo, Stimulus). Individual widgets are React components wrapping a single Ant Design component, mounted with turbo-mount and lazy-loaded. Components are pure UI; behaviour is in Stimulus. Vite bundles JavaScript and CSS. Colours and sizes come from one Ant Design theme file, turned into `--wh-*` CSS variables for the plain CSS. Esbuild was considered; Vite stayed, since production serves pre-built files either way.

## Consequences

Pages load about 40 KB of JavaScript up front; React and Ant Design load only where a widget appears. Forms are ordinary Rails forms. Two styling systems (Ant Design's and our CSS) share the same tokens. Details in `app/views/CLAUDE.md` and `app/javascript/CLAUDE.md`.

## Revisit if

Most pages become mostly React, at which point the split costs more than it saves.

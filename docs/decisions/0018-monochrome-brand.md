# 0018. Monochrome brand: the Bracket mark, ink and white, Geist

Status: accepted, 2026-11-14

## Context

The first brand was a green primary colour (`#12865f`), a three-lines mark, Sora for text and IBM Plex Mono for code. Green was everywhere: buttons, links, the active tab, highlighted choices. That left it unable to mean anything in a product whose screens are mostly about whether something is live and whether a webhook was delivered. Four brand directions were compared, and the monochrome one chosen.

## Decision

1. **Mark ("Bracket"):** an ink tile (`#18181b`, 6 on a 28 grid for the corners) with white curly braces around a white dot: a payload between braces. It's artwork with fixed colours, the same in both schemes; on a dark background the tile gets a hairline edge (`--wh-color-border-secondary`) so it doesn't vanish. The SVG favicon inverts in dark browser tabs. PNG versions come from `script/brand_icons`, under new file names whenever the mark changes, since public files are cached for a year.
2. **Ink and white:** in light mode the primary colour (buttons, links, the active tab, focus rings) is ink `#18181b` on white. In dark mode the background is about `#0a0a0a`, and the primary flips to near-white `#fafafa` with ink text on it. Ant Design's dark algorithm would derive dark colours from the light seed (ink buttons on a dark page), so `app/javascript/theme/dark.json` sets the dark primary family on top of the algorithm, for both the components and the `--wh-*` tokens (`app/javascript/theme/themes.js`). Text on a primary background is `--wh-color-bg-base` (white in light, near-black in dark).
3. **Colour only for meaning:** green for live and success/delivered (`#16a34a` light, `#4ade80` dark), amber for warning and retrying, red for errors and failures, from Ant Design's families, adjusted only for contrast. Brand emphasis uses the primary, never green. Status pills use medium weight (500), not bold.
4. **Geist for all text and Geist Mono for code,** in the app, in emails and on the error pages, self-hosted through `@fontsource-variable` packages (no requests to Google). Headings get their character from weight and size (semibold, tight letter spacing), not a second family.

## Consequences

Green is free to mean "live" and "delivered", so a glance at the event list says what's working. Contrast is checked against both schemes: text 4.5:1 and UI parts 3:1. A new accent colour needs a meaning first. Emails follow the tokens (ink button, a PNG of the mark with its hairline). Error pages carry the mark and the colours inline, since they show when the app's assets can't load.

## Revisit if

The brand needs a second colour (keep the app monochrome and give it a meaning first), or people find the ink and near-white primary hard to tell from neutral controls.

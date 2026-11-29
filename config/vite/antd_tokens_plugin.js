// Vite plugin: turns app/javascript/theme/theme.json (exported from https://ant.design/theme-editor)
// into CSS variables, using Ant Design's own token calculation. Our CSS classes and Tailwind then
// use exactly the same colours, sizes and fonts as the Ant Design components.
//
// Light tokens apply everywhere. Dark tokens (Ant Design's dark algorithm on the theme's seed
// tokens, then app/javascript/theme/dark.json; see theme/themes.js) apply only where a page opts
// in on <html>:
//   data-color-scheme="auto"  follows the visitor's system setting
//   data-color-scheme="dark"  always dark
import { readFileSync, writeFileSync, existsSync } from "node:fs"
import { theme } from "antd"
import { buildThemes } from "../../app/javascript/theme/themes.js"

// Numbers Ant Design treats as unitless; every other number is a pixel value.
const UNITLESS = /^(lineHeight|opacity|zIndex|fontWeight|motionUnit|motionBase)/

const kebab = (key) => key.replace(/([a-z0-9])([A-Z])/g, "$1-$2").replace(/([A-Z])([A-Z][a-z])/g, "$1-$2").toLowerCase()

const cssValue = (key, raw) => (typeof raw === "number" && !UNITLESS.test(key) ? `${raw}px` : String(raw).replace(/\s+/g, " ").trim())

// Global tokens become --wh-<token>; component tokens set in the theme (theme.json's or
// dark.json's "components") become --wh-<component>-<token>, e.g. Input's colorBorder is
// --wh-input-color-border, so native fields can match Ant Design's.
function cssValues(themeConfig) {
  const tokens = theme.getDesignToken(themeConfig)
  const global = Object.keys(tokens)
    .sort()
    .filter((key) => ["string", "number"].includes(typeof tokens[key]))
    .map((key) => [`--wh-${kebab(key)}`, cssValue(key, tokens[key])])
  const components = Object.entries(themeConfig.components ?? {})
    .sort(([a], [b]) => a.localeCompare(b))
    .flatMap(([name, componentTokens]) =>
      Object.entries(componentTokens)
        .filter(([, raw]) => ["string", "number"].includes(typeof raw))
        .map(([key, raw]) => [`--wh-${kebab(name)}-${kebab(key)}`, cssValue(key, raw)])
    )
  return Object.fromEntries([...global, ...components])
}

const block = (selector, values, indent = "") =>
  [`${indent}${selector} {`, ...Object.entries(values).map(([name, value]) => `${indent}  ${name}: ${value};`), `${indent}}`].join("\n")

function render(base, overrides) {
  const themes = buildThemes(base, overrides)
  const light = cssValues(themes.light)
  const dark = cssValues(themes.dark)
  const darkChanges = Object.fromEntries(Object.entries(dark).filter(([name, value]) => light[name] !== value))

  return [
    "/* Generated from app/javascript/theme/theme.json and dark.json by config/vite/antd_tokens_plugin.js. Do not edit. */",
    block(":root", { "color-scheme": "light", ...light }),
    "",
    block(':root[data-color-scheme="dark"]', { "color-scheme": "dark", ...darkChanges }),
    "",
    "@media (prefers-color-scheme: dark) {",
    block(':root[data-color-scheme="auto"]', { "color-scheme": "dark", ...darkChanges }, "  "),
    "}",
    "",
  ].join("\n")
}

export default function antdTokens({ input, dark, output }) {
  const read = (file) => JSON.parse(readFileSync(file, "utf8"))
  const generate = () => {
    const css = render(read(input), read(dark))
    // Only write when something changed, so the watcher doesn't loop.
    if (!existsSync(output) || readFileSync(output, "utf8") !== css) writeFileSync(output, css)
  }

  return {
    name: "antd-tokens",
    buildStart() {
      generate()
      this.addWatchFile(input)
      this.addWatchFile(dark)
    },
    watchChange(id) {
      if (id === input || id === dark) generate()
    },
    handleHotUpdate({ file }) {
      if (file === input || file === dark) generate()
    },
  }
}

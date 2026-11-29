// Light and dark Ant Design themes from theme.json and dark.json, shared by AppProvider (the
// components) and config/vite/antd_tokens_plugin.js (the --wh-* CSS variables), so both agree.
//
// Light is theme.json as the theme editor exports it. Dark runs Ant Design's dark algorithm on
// theme.json's seed tokens only (derived tokens set by hand there, like colorPrimaryBg, are
// light-mode colours), then sets dark.json's tokens on top of what it derived. The algorithm
// alone derives dark colours from the light seed, which would leave ink buttons on a dark
// background; dark.json makes the primary near-white with ink text on it. Ant Design ignores
// token overrides for seed keys like colorPrimary (it always runs them through the algorithm),
// so dark.json goes in as a second algorithm step rather than as plain token overrides.
import { theme as antdTheme } from "antd"

const seedTokens = (token = {}) => Object.fromEntries(Object.entries(token).filter(([key]) => key in antdTheme.defaultSeed))

// Public: Builds the light and dark Ant Design theme configs. Call it once and keep the result:
// Ant Design caches its themes by algorithm, and each call makes a new dark one.
//
// base - The Object theme from theme.json ({ token, components }).
// dark - The Object dark overrides from dark.json ({ token, components }).
//
// Examples
//
//   const { light, dark } = buildThemes(theme, darkTheme)
//   <ConfigProvider theme={dark}>
//
// Returns an Object with the light and dark theme configs, for ConfigProvider or
// theme.getDesignToken.
export function buildThemes(base, dark) {
  const darkOverrides = (_seed, mapToken) => ({ ...mapToken, ...dark.token })
  const componentNames = new Set([...Object.keys(base.components ?? {}), ...Object.keys(dark.components ?? {})])
  const components = Object.fromEntries(
    [...componentNames].map((name) => [name, { ...base.components?.[name], ...dark.components?.[name] }])
  )

  return {
    light: { ...base, algorithm: antdTheme.defaultAlgorithm },
    dark: {
      ...base,
      token: { ...seedTokens(base.token), ...seedTokens(dark.token) },
      components,
      algorithm: [antdTheme.darkAlgorithm, darkOverrides],
    },
  }
}

// Ant Design setup shared by every mounted component.
// - theme: app/javascript/theme/theme.json, edited with https://ant.design/theme-editor, and
//   dark.json on top of the dark algorithm (theme/themes.js, the same as the --wh-* CSS tokens)
// - dark mode: follows <html data-color-scheme> (auto = the system setting), live, so Ant Design
//   components switch together with the rest of the page (whq_color_scheme_controller.js)
// - csp: Ant Design injects its styles at runtime; the nonce lets the Content Security Policy allow them
// - StyleProvider layer: puts those styles in the "antd" CSS layer declared in application.css
// - App: enables message, notification and modal hooks inside components
import { useEffect, useState } from "react"
import { App, ConfigProvider } from "antd"
import { StyleProvider } from "@ant-design/cssinjs"
import theme from "../theme/theme.json"
import darkTheme from "../theme/dark.json"
import { buildThemes } from "../theme/themes.js"

const themes = buildThemes(theme, darkTheme)

const nonce = document.querySelector('meta[name="csp-nonce"]')?.content
const systemDark = window.matchMedia("(prefers-color-scheme: dark)")

const isDark = () => {
  const scheme = document.documentElement.dataset.colorScheme
  return scheme === "dark" || (scheme !== "light" && systemDark.matches)
}

function useDarkMode() {
  const [dark, setDark] = useState(isDark)

  useEffect(() => {
    const update = () => setDark(isDark())
    const observer = new MutationObserver(update)
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ["data-color-scheme"] })
    systemDark.addEventListener("change", update)
    return () => {
      observer.disconnect()
      systemDark.removeEventListener("change", update)
    }
  }, [])

  return dark
}

export default function AppProvider({ children }) {
  const dark = useDarkMode()

  return (
    <StyleProvider layer>
      <ConfigProvider theme={dark ? themes.dark : themes.light} csp={{ nonce }}>
        <App>{children}</App>
      </ConfigProvider>
    </StyleProvider>
  )
}

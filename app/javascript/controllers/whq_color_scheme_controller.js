// Switches the app between the system colour scheme, light and dark. The choice is kept in
// localStorage (never sent to the server), applied before paint by the inline script in the
// head (COLOR_SCHEME_SCRIPT). Ant Design components follow it through AppProvider.
import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "whq-color-scheme"

export default class extends Controller {
  static targets = ["option"]

  connect() {
    this.show(document.documentElement.dataset.colorScheme || "auto")
  }

  select({ params: { scheme } }) {
    document.documentElement.dataset.colorScheme = scheme
    try {
      if (scheme === "auto") localStorage.removeItem(STORAGE_KEY)
      else localStorage.setItem(STORAGE_KEY, scheme)
    } catch {
      // Storage can be unavailable (private browsing); the choice then lasts for this page only.
    }
    this.show(scheme)
  }

  show(scheme) {
    this.optionTargets.forEach((option) =>
      option.setAttribute("aria-pressed", String(option.dataset.whqColorSchemeSchemeParam === scheme))
    )
  }
}

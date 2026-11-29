// A flash message (shared/_message): closes on its dismiss button, and on its own after
// dismissAfter ms (0 = stays until dismissed), waiting while it's hovered or focused. An inline
// one (an error or warning) scrolls into sight if a page arrives scrolled away from it.
import { Controller } from "@hotwired/stimulus"

const REDUCED_MOTION = window.matchMedia("(prefers-reduced-motion: reduce)")

export default class extends Controller {
  static values = { dismissAfter: Number }

  connect() {
    this.remaining = this.dismissAfterValue
    this.resume()
    if (this.remaining === 0 && this.element.getBoundingClientRect().top < 0) window.scrollTo({ top: 0 })
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  pause() {
    if (!this.timer) return
    clearTimeout(this.timer)
    this.timer = null
    this.remaining = Math.max(this.remaining - (Date.now() - this.started), 1000)
  }

  resume() {
    if (this.timer || this.remaining <= 0 || this.element.matches(":hover, :focus-within")) return
    this.started = Date.now()
    this.timer = setTimeout(() => this.close(), this.remaining)
  }

  close() {
    clearTimeout(this.timer)
    this.element.classList.add("wh-message--leaving")
    setTimeout(() => this.element.remove(), REDUCED_MOTION.matches ? 0 : 200)
  }
}

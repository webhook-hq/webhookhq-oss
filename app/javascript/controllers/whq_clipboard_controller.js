// Copies text to the clipboard and briefly confirms on the button.
//   <div data-controller="whq-clipboard" data-whq-clipboard-text-value="whq_...">
//     <button data-action="whq-clipboard#copy" data-whq-clipboard-target="button">Copy</button>
//   </div>
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { text: String }
  static targets = ["button"]

  async copy() {
    await navigator.clipboard.writeText(this.textValue)
    const label = this.buttonTarget.textContent
    this.buttonTarget.textContent = "Copied"
    setTimeout(() => (this.buttonTarget.textContent = label), 2000)
  }
}

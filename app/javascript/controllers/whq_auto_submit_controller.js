// Submits its form a moment after the user stops typing (search boxes). Listens for input on
// any field in the form, including the hidden fields Ant Design inputs update.
//   <form data-controller="whq-auto-submit" data-action="input->whq-auto-submit#queue">
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { delay: { type: Number, default: 300 } }

  queue() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.element.requestSubmit(), this.delayValue)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}

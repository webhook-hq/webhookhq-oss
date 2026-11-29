// Marks the clicked event as current in the list. The detail pane is a Turbo Frame, so the
// list itself isn't re-rendered when another event opens.
//   <nav data-controller="whq-event-list"><a data-action="whq-event-list#select" ...>
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  select(event) {
    this.element.querySelectorAll("[aria-current]").forEach((row) => row.removeAttribute("aria-current"))
    event.currentTarget.setAttribute("aria-current", "true")
  }
}

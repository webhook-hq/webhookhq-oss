import { Controller } from "@hotwired/stimulus"

// Rows of name/value fields that can be added and removed (a destination's headers). New rows
// come from a <template>; NEW_ROW in it becomes a unique id. Removing the last row leaves a
// fresh empty one, so the form always submits at least one row.
export default class extends Controller {
  static targets = ["rows", "row", "template"]

  // The new row's name field focuses itself once mounted (autoFocus in the template).
  add() {
    this.rowsTarget.append(this.newRow())
  }

  remove(event) {
    event.currentTarget.closest("[data-whq-key-value-target=row]").remove()
    if (this.rowTargets.length === 0) this.rowsTarget.append(this.newRow())
  }

  newRow() {
    const html = this.templateTarget.innerHTML.replaceAll("NEW_ROW", `${Date.now()}${Math.floor(Math.random() * 1000)}`)
    return document.createRange().createContextualFragment(html).firstElementChild
  }
}

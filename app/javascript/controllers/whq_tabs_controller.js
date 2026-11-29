// Tabs over panels (event detail: Body, Form, Headers, Query). The chosen tab is remembered by
// its key while you move between events, since the detail pane is replaced on each one and
// some events have tabs others don't (Form only for form bodies).
//   <div data-controller="whq-tabs">
//     <button data-whq-tabs-target="tab" data-whq-tabs-key-param="body" data-action="whq-tabs#select">Body</button> ...
//     <section data-whq-tabs-target="panel">...</section> ...
import { Controller } from "@hotwired/stimulus"

let rememberedKey = null

export default class extends Controller {
  static targets = ["tab", "panel"]

  connect() {
    const index = this.tabTargets.findIndex((tab) => tab.dataset.whqTabsKeyParam === rememberedKey)
    this.show(index === -1 ? 0 : index)
  }

  select(event) {
    rememberedKey = event.params.key ?? null
    this.show(this.tabTargets.indexOf(event.currentTarget))
  }

  show(index) {
    this.tabTargets.forEach((tab, i) => tab.setAttribute("aria-selected", i === index ? "true" : "false"))
    this.panelTargets.forEach((panel, i) => (panel.hidden = i !== index))
  }
}

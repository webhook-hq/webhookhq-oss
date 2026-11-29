// Switches an event body between its views: pretty-printed, the tree (whq-body-tree, JSON and
// XML bodies) and raw.
//   <div data-controller="whq-body-view">
//     <button data-whq-body-view-target="button" data-whq-body-view-view-param="pretty" data-action="whq-body-view#show">Pretty</button>
//     <pre data-whq-body-view-target="pretty">..</pre><div data-whq-body-view-target="tree" hidden>..</div>
//     <pre data-whq-body-view-target="raw" hidden>..</pre>
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["pretty", "tree", "raw", "button"]

  show(event) {
    const view = event.params.view
    this.buttonTargets.forEach((button) => button.setAttribute("aria-pressed", button.dataset.whqBodyViewViewParam === view))
    this.prettyTarget.hidden = view !== "pretty"
    this.rawTarget.hidden = view !== "raw"
    if (this.hasTreeTarget) this.treeTarget.hidden = view !== "tree"
  }
}

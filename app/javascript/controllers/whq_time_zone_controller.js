// Fills a hidden field with the browser's time zone (an IANA name like "Asia/Kolkata"), so a
// new organization starts in its creator's time zone.
//   <input type="hidden" name="..." data-controller="whq-time-zone">
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    if (!this.element.value) this.element.value = Intl.DateTimeFormat().resolvedOptions().timeZone || ""
  }
}

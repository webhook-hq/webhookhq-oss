// Asks before submitting a form that Turbo doesn't handle (data-turbo="false"), where
// data-turbo-confirm wouldn't work.
//   <form data-controller="whq-confirm" data-whq-confirm-message-value="Sure?" data-action="submit->whq-confirm#ask">
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { message: String }

  ask(event) {
    if (!window.confirm(this.messageValue)) event.preventDefault()
  }
}

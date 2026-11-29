// Base for the Stimulus controllers of Ant Design form fields (ApplicationFormBuilder). The
// Rails field is a hidden input next to the component and is what the form submits; the
// component has no `name` and stays pure UI. This controller passes it an onChange callback
// that copies the value into the hidden field and fires input/change on it, so other
// controllers can listen as they would on a native field.
import { TurboMountController } from "turbo-mount"

export default class FormFieldController extends TurboMountController {
  static targets = ["field"]

  get componentProps() {
    return { ...this.propsValue, onChange: this.update }
  }

  // Ant Design inputs pass an event; Select and friends pass the value itself.
  update = (eventOrValue) => {
    const value = eventOrValue?.target ? eventOrValue.target.value : eventOrValue
    this.fieldTarget.value = value ?? ""
    this.fieldTarget.dispatchEvent(new Event("input", { bubbles: true }))
    this.fieldTarget.dispatchEvent(new Event("change", { bubbles: true }))
  }
}

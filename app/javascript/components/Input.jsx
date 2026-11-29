// Thin wrapper over Ant Design's Input. Rendered by ApplicationFormBuilder for text, email,
// URL, search, telephone and number fields. It has no `name`: its Stimulus controller copies the
// value into the Rails hidden field, which is what the form submits.
import { Input as AntInput } from "antd"

export default function Input(props) {
  return <AntInput {...props} />
}

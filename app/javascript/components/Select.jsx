// Thin wrapper over Ant Design's Select. Rendered by ApplicationFormBuilder#select; the
// Stimulus controller copies the chosen value into the Rails hidden field.
//   options: [{ label, value }]
import { Select as AntSelect } from "antd"

export default function Select(props) {
  return <AntSelect {...props} />
}

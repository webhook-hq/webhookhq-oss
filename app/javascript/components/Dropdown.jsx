// Thin wrapper over Ant Design's Dropdown for menus of links (organization and workspace
// switchers, account menu, row actions). Items are plain links; Turbo follows them, including
// data-turbo-method="delete" for sign out and data-turbo-confirm. No behaviour of its own.
//   items: [{ key, label, href, method?, confirm?, selected?, danger? }] or { key, type: "divider" }
//   triggerClassName: class of the button that opens the menu
import { Dropdown as AntDropdown } from "antd"
import { DownOutlined } from "@ant-design/icons"

export default function Dropdown({ label, items, placement = "bottomLeft", triggerClassName = "wh-switcher" }) {
  const menuItems = items.map((item) =>
    item.type === "divider"
      ? { type: "divider", key: item.key }
      : {
          key: item.key,
          danger: item.danger,
          label: (
            <a href={item.href} data-turbo-method={item.method} data-turbo-confirm={item.confirm}>
              {item.label}
            </a>
          ),
        }
  )
  const selectedKeys = items.filter((item) => item.selected).map((item) => item.key)

  return (
    <AntDropdown menu={{ items: menuItems, selectedKeys }} trigger={["click"]} placement={placement}>
      <button type="button" className={triggerClassName}>
        <span className="wh-switcher__label">{label}</span>
        <DownOutlined />
      </button>
    </AntDropdown>
  )
}

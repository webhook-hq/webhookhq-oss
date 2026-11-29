// A collapsible tree of native <details> (Tab to a node, Enter or Space opens and closes it),
// rendered lazily so large bodies don't freeze the page: a branch's children are only built
// when it's first opened, at most CHUNK at a time behind a "Show more" button, and the first
// OPEN_DEPTH levels start open. What the items are is up to the adapter (JSON values, XML
// nodes; whq_body_tree_controller.js):
//   isBranch(item) -> whether it opens
//   children(item) -> its child items (called once, when it's first opened)
//   summary(item)  -> the nodes in a branch's <summary>
//   row(item)      -> the nodes of a leaf's row
const OPEN_DEPTH = 2
const CHUNK = 200

export function renderTree(items, adapter) {
  const root = element("div", "wh-body-tree__root")
  renderChildren(root, items, adapter, 0, 0)
  return root
}

export function element(tag, className, text) {
  const node = document.createElement(tag)
  if (className) node.className = className
  if (text !== undefined) node.textContent = text
  return node
}

function node(item, adapter, depth) {
  if (!adapter.isBranch(item)) {
    const row = element("div", "wh-body-tree__row")
    row.append(...adapter.row(item))
    return row
  }

  const details = element("details", "wh-body-tree__node")
  const summary = element("summary", "wh-body-tree__summary")
  summary.append(...adapter.summary(item))
  const children = element("div", "wh-body-tree__children")
  details.append(summary, children)

  let rendered = false
  details.addEventListener("toggle", () => {
    if (!details.open || rendered) return
    rendered = true
    renderChildren(children, adapter.children(item), adapter, depth + 1, 0)
  })
  if (depth < OPEN_DEPTH) details.open = true
  return details
}

function renderChildren(container, items, adapter, depth, from) {
  const fragment = document.createDocumentFragment()
  items.slice(from, from + CHUNK).forEach((item) => fragment.append(node(item, adapter, depth)))

  const rest = items.length - from - CHUNK
  if (rest > 0) {
    const more = element("button", "wh-button wh-button--text wh-button--small wh-body-tree__more",
      `Show ${Math.min(rest, CHUNK)} more (${rest.toLocaleString("en")} not shown)`)
    more.type = "button"
    more.addEventListener("click", () => {
      more.remove()
      let next = renderChildren(container, items, adapter, depth, from + CHUNK)
      while (next && !next.matches("details, button")) next = next.nextElementSibling
      // Keep focus in the tree: on the first new node that takes it, else the parent's summary.
      const target = next?.matches("details") ? next.querySelector("summary") : next
      ;(target ?? container.parentElement.querySelector(":scope > summary"))?.focus()
    })
    fragment.append(more)
  }
  const first = fragment.firstElementChild
  container.append(fragment)
  return first
}

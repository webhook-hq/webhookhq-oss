// A JSON or XML body as a collapsible tree (lib/collapsible_tree.js), beside Pretty and Raw.
// Built the first time it's shown, from the Raw view's text.
//
// JSON: numbers keep the digits they were sent with where the browser can tell (JSON.parse
// source text), so ids past 2^53 aren't rounded.
// XML: parsed with DOMParser, which never fetches anything, and only offered for bodies the
// server already read safely (XmlBody: no DOCTYPE, so no entities to expand, and size-capped).
// Elements show their attributes; text, CDATA, comments and processing instructions are rows;
// whitespace between elements is left out.
//   <div data-controller="whq-body-view whq-body-tree" data-whq-body-tree-format-value="json">
//     <button data-action="whq-body-tree#build whq-body-view#show">Tree</button>
//     <div data-whq-body-tree-target="tree" hidden></div>
//     <pre data-whq-body-tree-target="source"><code>{"id": 1}</code></pre>
import { Controller } from "@hotwired/stimulus"
import { element, renderTree } from "../lib/collapsible_tree"

class JsonNumber {
  constructor(source) { this.source = source }
}

export default class extends Controller {
  static targets = ["tree", "source"]
  static values = { format: String }

  build() {
    if (this.built) return
    this.built = true

    const text = this.sourceTarget.textContent
    const tree = this.formatValue === "xml" ? xmlTree(text) : jsonTree(text)
    this.treeTarget.append(tree ?? element("p", "wh-empty-note",
      `This body isn't valid ${this.formatValue === "xml" ? "XML" : "JSON"}, so it can't be shown as a tree. Pretty and Raw show it as sent.`))
  }
}

function jsonTree(text) {
  let value
  try {
    value = JSON.parse(text, (key, parsed, context) =>
      typeof parsed === "number" && context?.source !== undefined ? new JsonNumber(context.source) : parsed)
  } catch {
    return null
  }
  return renderTree([{ key: null, value }], jsonAdapter)
}

const jsonAdapter = {
  isBranch: ({ value }) => isContainer(value) && size(value) > 0,
  children: ({ value }) => Array.isArray(value)
    ? value.map((item, index) => ({ key: index, value: item }))
    : Object.entries(value).map(([key, item]) => ({ key, value: item })),
  summary: ({ key, value }) => {
    const count = size(value)
    const counted = `${count.toLocaleString("en")} ${Array.isArray(value) ? (count === 1 ? "item" : "items") : (count === 1 ? "key" : "keys")}`
    return [...jsonLabel(key), element("span", "wh-body-tree__count", Array.isArray(value) ? `[${counted}]` : `{${counted}}`)]
  },
  row: ({ key, value }) => [...jsonLabel(key), jsonScalar(value)]
}

function isContainer(value) {
  return value !== null && typeof value === "object" && !(value instanceof JsonNumber)
}

function size(value) {
  return Array.isArray(value) ? value.length : Object.keys(value).length
}

function jsonLabel(key) {
  if (key === null) return []
  return typeof key === "number"
    ? [element("span", "wh-body-tree__index", String(key)), ": "]
    : [element("span", "wh-json-key", JSON.stringify(key)), ": "]
}

function jsonScalar(value) {
  if (value instanceof JsonNumber) return element("span", "wh-json-number", value.source)
  if (typeof value === "number") return element("span", "wh-json-number", String(value))
  if (typeof value === "string") return element("span", "wh-json-string", JSON.stringify(value))
  if (Array.isArray(value)) return element("span", "wh-body-tree__count", "[]")
  if (value !== null && typeof value === "object") return element("span", "wh-body-tree__count", "{}")
  return element("span", "wh-json-literal", String(value))
}

function xmlTree(text) {
  const doc = new DOMParser().parseFromString(text, "application/xml")
  if (doc.getElementsByTagName("parsererror").length > 0 || doc.doctype) return null
  return renderTree(significant(doc), xmlAdapter)
}

// Child nodes worth showing: whitespace-only text between elements is layout, not content.
function significant(node) {
  return [...node.childNodes].filter((child) => child.nodeType !== Node.TEXT_NODE || child.data.trim() !== "")
}

// An element whose only content is one line of text reads best on one row: <Status>delivered</Status>.
function inlineText(el) {
  const children = significant(el)
  if (children.length !== 1) return null
  const [child] = children
  const isText = child.nodeType === Node.TEXT_NODE || child.nodeType === Node.CDATA_SECTION_NODE
  return isText && !child.data.trim().includes("\n") ? child : null
}

const xmlAdapter = {
  isBranch: (node) => node.nodeType === Node.ELEMENT_NODE && significant(node).length > 0 && !inlineText(node),
  children: (node) => significant(node),
  summary: (node) => {
    const count = significant(node).length
    return [...startTag(node, ">"), " ", element("span", "wh-body-tree__count", `${count.toLocaleString("en")} ${count === 1 ? "child" : "children"}`)]
  },
  row: (node) => {
    switch (node.nodeType) {
      case Node.ELEMENT_NODE: {
        const text = inlineText(node)
        if (!text) return startTag(node, "/>")
        return [...startTag(node, ">"), xmlLeaf(text), element("span", "wh-xml-tag", `</${node.nodeName}>`)]
      }
      default:
        return [xmlLeaf(node)]
    }
  }
}

function startTag(el, end) {
  const nodes = [element("span", "wh-xml-tag", `<${el.nodeName}`)]
  for (const attribute of el.attributes) {
    nodes.push(" ", element("span", "wh-xml-attr", attribute.name), "=", element("span", "wh-xml-value", `"${attribute.value.replaceAll("&", "&amp;").replaceAll('"', "&quot;")}"`))
  }
  nodes.push(element("span", "wh-xml-tag", end))
  return nodes
}

function xmlLeaf(node) {
  switch (node.nodeType) {
    case Node.CDATA_SECTION_NODE: return element("span", "wh-xml-cdata", `<![CDATA[${node.data}]]>`)
    case Node.COMMENT_NODE: return element("span", "wh-xml-comment", `<!--${node.data}-->`)
    case Node.PROCESSING_INSTRUCTION_NODE: return element("span", "wh-xml-comment", `<?${node.target} ${node.data}?>`)
    default: return element("span", "wh-body-tree__text", node.data.trim())
  }
}

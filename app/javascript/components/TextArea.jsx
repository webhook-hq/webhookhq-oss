// Thin wrapper over Ant Design's Input.TextArea. Rendered by ApplicationFormBuilder#text_area.
//
// autoSize ({ minRows, maxRows }) is handled here rather than by Ant Design: its version measures
// in a hidden textarea styled with setAttribute("style"), which the content security policy
// blocks, leaving that textarea visible at the foot of the page. Setting element.style properties
// is allowed, so the height is set that way.
import { useCallback, useEffect, useLayoutEffect, useRef } from "react"
import { Input } from "antd"

export default function TextArea({ autoSize, ...props }) {
  const ref = useRef(null)
  const { minRows = 1, maxRows = Infinity } = autoSize === true ? {} : autoSize || {}

  const fit = useCallback(() => {
    const textarea = ref.current?.resizableTextArea?.textArea
    if (!autoSize || !textarea) return

    const style = getComputedStyle(textarea)
    const line = parseFloat(style.lineHeight)
    const padding = parseFloat(style.paddingTop) + parseFloat(style.paddingBottom)
    const border = parseFloat(style.borderTopWidth) + parseFloat(style.borderBottomWidth)
    textarea.style.height = "0" // not auto, which falls back to the rows attribute
    const content = textarea.scrollHeight + border
    const height = Math.min(Math.max(content, line * minRows + padding + border), line * maxRows + padding + border)
    textarea.style.height = `${height}px`
    textarea.style.overflowY = content > height ? "auto" : "hidden"
  }, [autoSize, minRows, maxRows])

  useLayoutEffect(fit)

  // Typing and values set from outside React (a Stimulus controller) fire input; a field first
  // drawn inside a closed <details> has no size until it opens, so refit when its width changes.
  useEffect(() => {
    const textarea = ref.current?.resizableTextArea?.textArea
    if (!autoSize || !textarea) return

    let width = textarea.clientWidth
    const observer = new ResizeObserver(() => {
      if (textarea.clientWidth !== width) {
        width = textarea.clientWidth
        fit()
      }
    })
    observer.observe(textarea)
    textarea.addEventListener("input", fit)
    return () => {
      observer.disconnect()
      textarea.removeEventListener("input", fit)
    }
  }, [autoSize, fit])

  const className = [ props.className, autoSize && "wh-textarea--fit" ].filter(Boolean).join(" ") || undefined
  return <Input.TextArea ref={ref} {...props} className={className} />
}

// turbo-mount plugin that renders each component inside the app's Ant Design provider.
// React, Ant Design and the component are imported on first mount, so they never weigh
// down pages that don't use them. Plain JS (no JSX) so nothing here pulls React into the
// main bundle.
const loadRuntime = () =>
  Promise.all([import("react"), import("react-dom/client"), import("../lib/app_provider.jsx")]).then(
    ([react, reactDom, provider]) => ({
      createElement: react.createElement,
      createRoot: reactDom.createRoot,
      AppProvider: provider.default,
    })
  )

// Wraps a Vite lazy import so the plugin can tell it apart from an already-loaded component.
export const lazyComponent = (load) => ({
  load: () => load().then((module) => module.default),
})

const plugin = {
  mountComponent: ({ el, Component, props }) => {
    let root
    let unmounted = false

    Promise.all([loadRuntime(), Component.load()]).then(([{ createElement, createRoot, AppProvider }, Loaded]) => {
      if (unmounted) return
      root = createRoot(el)
      root.render(createElement(AppProvider, null, createElement(Loaded, props)))
    })

    return () => {
      unmounted = true
      root?.unmount()
    }
  },
}

export default plugin

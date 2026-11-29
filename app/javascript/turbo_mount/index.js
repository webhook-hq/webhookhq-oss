// Registers every React component in app/javascript/components so views can mount it with
// <%= turbo_mount("Organizations/Switcher", props: { ... }) %>.
//
// Components are registered lazily: React, Ant Design and the component's own code only
// download when a page actually mounts it. Pages without components load just Turbo and Stimulus.
//
// Components are pure UI. Behaviour (requests, navigation, form submission) belongs in a
// Stimulus controller at controllers/turbo_mount/<component>_controller.js that extends
// TurboMountController and passes callbacks to the component as props.
import { TurboMount } from "turbo-mount"
import { registerComponents } from "turbo-mount/registerComponents/vite"
import { application } from "../controllers"
import plugin, { lazyComponent } from "./antd_plugin"

const turboMount = new TurboMount({ application })

const components = Object.fromEntries(
  Object.entries(import.meta.glob("/components/**/*.jsx")).map(([file, load]) => [file, { default: lazyComponent(load) }])
)
const controllers = import.meta.glob("/controllers/turbo_mount/**/*_controller.js", { eager: true })

registerComponents({ plugin, turboMount, components, controllers })

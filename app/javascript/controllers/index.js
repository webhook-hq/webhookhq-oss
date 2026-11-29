// Starts Stimulus and registers every controller in this folder: whq_foo_controller.js becomes
// data-controller="whq-foo". App controllers carry the whq_ prefix (bin/conventions).
// Controllers for mounted React components live in controllers/turbo_mount/ and are
// registered by ../turbo_mount instead.
import { Application } from "@hotwired/stimulus"
import { registerControllers } from "stimulus-vite-helpers"

const application = Application.start()
application.debug = false
window.Stimulus = application

const controllers = import.meta.glob(["./**/*_controller.js", "!./turbo_mount/**"], { eager: true })
registerControllers(application, controllers)

export { application }

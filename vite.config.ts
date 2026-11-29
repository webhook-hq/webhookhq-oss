import { defineConfig } from "vite"
import { fileURLToPath } from "node:url"
import RubyPlugin from "vite-plugin-ruby"
import react from "@vitejs/plugin-react"
import tailwindcss from "@tailwindcss/vite"
import antdTokens from "./config/vite/antd_tokens_plugin.js"

const path = (relative: string) => fileURLToPath(new URL(relative, import.meta.url))

export default defineConfig({
  plugins: [
    antdTokens({
      input: path("./app/javascript/theme/theme.json"),
      dark: path("./app/javascript/theme/dark.json"),
      output: path("./app/javascript/styles/shared/tokens.css"),
    }),
    RubyPlugin(),
    react(),
    tailwindcss(),
  ],
  // Pages are served from app.<domain> etc., but Vite's dev server only listens on localhost,
  // so the live-reload connection always goes to localhost (also what the CSP allows).
  server: {
    hmr: { host: "localhost" },
  },
  build: {
    rolldownOptions: {
      output: {
        // Libraries that rarely change get their own long-cached chunks, so deploying app
        // code doesn't make browsers download them again. Ant Design is left to Vite's
        // automatic splitting, so each component's pieces load only where they're used.
        codeSplitting: {
          groups: [
            { name: "hotwired", test: /node_modules[\\/](@hotwired|turbo-mount|stimulus-vite-helpers)[\\/]/ },
            { name: "react", test: /node_modules[\\/](react|react-dom|scheduler)[\\/]/ },
            { name: "actioncable", test: /node_modules[\\/]@rails[\\/]actioncable[\\/]/ },
          ],
        },
      },
    },
  },
})

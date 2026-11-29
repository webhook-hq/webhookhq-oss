// Open-loop load generator for the ingest endpoint. Sends POSTs at a fixed rate whether or not
// earlier ones have answered, and measures latency from when each request was due, so a slow
// server can't hide its queueing (coordinated omission). No dependencies.
//
//   URL=http://127.0.0.1:3100/acme/github HOST=in.webhookhq.test RATE=500 DURATION=60 \
//     node script/benchmark/ingest.mjs
//
// RATE=500,2000 runs one stage per rate, each DURATION seconds. script/benchmark/run sets it all up.
import http from "node:http"

const url = new URL(process.env.URL ?? "http://127.0.0.1:3100/bench/github")
const host = process.env.HOST ?? "in.webhookhq.test"
const rates = (process.env.RATE ?? "500").split(",").map(Number)
const duration = Number(process.env.DURATION ?? 30)
const connections = Number(process.env.CONNECTIONS ?? 256)
const timeoutMs = Number(process.env.TIMEOUT_MS ?? 10_000)

// About 1.5 KB, shaped like a GitHub push delivery.
const body = JSON.stringify({
  ref: "refs/heads/main", before: "a".repeat(40), after: "b".repeat(40),
  repository: { id: 1, full_name: "acme/api", private: true, owner: { login: "acme", id: 2 } },
  pusher: { name: "octocat", email: "octocat@example.com" },
  commits: Array.from({ length: 4 }, (_, i) => ({
    id: String(i).repeat(40), message: `Commit number ${i} with a reasonably long message`,
    timestamp: "2026-10-27T10:00:00Z", author: { name: "Octo Cat", email: "octocat@example.com" },
    added: ["app/models/event.rb"], removed: [], modified: ["README.md", "config/routes.rb"]
  }))
})

const agent = new http.Agent({ keepAlive: true, maxSockets: connections })

function send() {
  return new Promise((resolve) => {
    const request = http.request(url, {
      agent, method: "POST", timeout: timeoutMs,
      headers: {
        Host: host, "Content-Type": "application/json", "Content-Length": Buffer.byteLength(body),
        "User-Agent": "GitHub-Hookshot/bench", "X-GitHub-Event": "push", "X-GitHub-Delivery": crypto.randomUUID()
      }
    }, (response) => {
      response.resume()
      response.on("end", () => resolve(response.statusCode))
    })
    request.on("timeout", () => request.destroy(new Error("timeout")))
    request.on("error", (error) => resolve(error.message))
    request.end(body)
  })
}

function percentile(sorted, p) {
  return sorted.length ? sorted[Math.min(sorted.length - 1, Math.floor((p / 100) * sorted.length))] : NaN
}

async function stage(rate) {
  const latencies = []
  const statuses = {}
  const interval = 1000 / rate
  const total = Math.round(rate * duration)
  const start = performance.now()
  const pending = []

  for (let i = 0; i < total; i++) {
    const due = start + i * interval
    const wait = due - performance.now()
    if (wait > 1) await new Promise((r) => setTimeout(r, wait))
    pending.push(send().then((status) => {
      latencies.push(performance.now() - due)
      statuses[status] = (statuses[status] ?? 0) + 1
    }))
  }
  await Promise.all(pending)

  const elapsed = (performance.now() - start) / 1000
  latencies.sort((a, b) => a - b)
  const ms = (p) => percentile(latencies, p).toFixed(1).padStart(7)
  console.log(`rate ${String(rate).padStart(5)}/s  sent ${total} in ${elapsed.toFixed(1)}s (${(total / elapsed).toFixed(0)}/s)`)
  console.log(`  p50 ${ms(50)} ms  p90 ${ms(90)} ms  p99 ${ms(99)} ms  p99.9 ${ms(99.9)} ms  max ${ms(100)} ms`)
  console.log(`  status ${JSON.stringify(statuses)}`)
}

for (const rate of rates) await stage(rate)
agent.destroy()

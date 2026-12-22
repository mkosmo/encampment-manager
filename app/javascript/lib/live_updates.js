// Coalesce bursts without starving the trailing update or cancelling in-flight work.
export class LiveUpdates {
  constructor(controller) {
    this.controller = controller
    const signal = controller.element.querySelector("#accountability-signal")
    if (signal) {
      this.observer = new MutationObserver(() => this.schedule())
      this.observer.observe(signal, { childList: true })
    }
    this.last = 0
    this.pollFrom = Date.now()
    this.poll = setInterval(() => {
      const sources = [...controller.element.querySelectorAll("turbo-cable-stream-source")]
      const connected = sources.length && sources.every(source => source.hasAttribute("connected"))
      if (Date.now() - this.pollFrom >= (connected ? 60000 : 15000) - 100) this.schedule()
    }, 15000)
  }

  schedule() {
    if (this.timer || document.hidden) return
    this.timer = setTimeout(() => {
      this.timer = null
      if (document.hidden || !this.controller.element.isConnected) return
      this.last = Date.now()
      if (this.controller.request) return this.schedule()
      this.pollFrom = this.last
      this.controller.refresh()
    }, Math.max(200, this.last + 2500 - Date.now()))
  }

  stop() {
    clearInterval(this.poll)
    clearTimeout(this.timer)
    this.observer?.disconnect()
  }
}

export function rowHeaders(panel) {
  const versions = Array.from(panel.querySelectorAll("[data-live-row]"), row => row.dataset.liveRow)
  return { "X-Background-Poll": "1", "X-Roster-Versions": versions.slice(0, 350).join(",") }
}

export function prepareRows(panel, html) {
  const next = document.createElement("template")
  next.innerHTML = html
  const rows = new Map(Array.from(panel.querySelectorAll("[data-live-row]"), row => [row.dataset.liveRow, row]))
  for (const placeholder of next.content.querySelectorAll("template[data-keep-row]")) {
    const row = rows.get(placeholder.dataset.keepRow)
    placeholder.replaceWith(row.cloneNode(true))
  }
  return next
}

export function unchanged(current, incoming) {
  return current.dataset?.liveRow && current.dataset.liveRow === incoming?.dataset?.liveRow
}

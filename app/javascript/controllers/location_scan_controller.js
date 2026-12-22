import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["pending", "feedback"]

  connect() {
    this.queue = []
  }

  async scan(event) {
    event.preventDefault()
    const form = event.currentTarget
    const input = form.elements.scan_code
    const code = input.value.trim()
    if (!code) return

    const queue = this.queue
    queue.push({ code, body: new FormData(form) })
    input.value = ""
    input.focus()
    this.pendingTarget.textContent = "Saving " + queue.length + "…"
    if (queue.length > 1) return

    while (queue.length) {
      const item = queue[0]
      const row = document.createElement("li")
      const request = new AbortController()
      const timer = setTimeout(() => request.abort(), 15000)
      try {
        const response = await fetch(form.action, {
          method: "POST", body: item.body, headers: { Accept: "application/json" },
          redirect: "error", signal: request.signal
        })
        const result = await response.json()
        if (!result.message) throw new Error()
        row.textContent = (response.ok ? "Saved " : "Rejected ") + item.code + " · " + result.message
        if (!response.ok) row.className = "text-red-700 font-bold"
      } catch {
        row.textContent = "Unconfirmed " + item.code + " · Check the report before retrying."
        row.className = "text-red-700 font-bold"
      } finally {
        clearTimeout(timer)
      }
      queue.shift()
      if (this.element.isConnected && queue === this.queue) {
        this.feedbackTarget.prepend(row)
        this.pendingTarget.textContent = queue.length ? "Saving " + queue.length + "…" : ""
        if (!queue.length) this.dispatch("saved")
      }
    }
  }
}

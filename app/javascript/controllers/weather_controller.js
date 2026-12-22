import { Controller } from "@hotwired/stimulus"

const interval = 5 * 60 * 1000

export default class extends Controller {
  static targets = ["report"]
  static values = { url: String }

  connect() {
    this.schedule()
  }

  schedule() {
    clearTimeout(this.timer)
    this.nextCheck = Date.now() + interval
    this.timer = setTimeout(() => this.refresh(), interval)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  async refresh() {
    if (document.hidden || this.request || Date.now() < this.nextCheck) return
    const request = this.request = new AbortController()
    const timeout = setTimeout(() => request.abort(), 20000)
    try {
      const response = await fetch(this.urlValue, { headers: { "X-Background-Poll": "1" }, cache: "no-store", signal: request.signal })
      if (!response.ok || response.redirected) throw new Error()
      const html = await response.text()
      const target = this.reportTarget.querySelector("#station_conditions") || this.reportTarget
      if (this.element.isConnected) target.innerHTML = html
    } catch {
      if (this.element.isConnected) this.reportTarget.textContent = "Weather unavailable. Verify local conditions."
    } finally {
      clearTimeout(timeout)
      this.request = null
      if (this.element.isConnected) this.schedule()
    }
  }
}

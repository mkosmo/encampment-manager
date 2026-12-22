import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["metrics", "status", "auto"]

  connect() {
    this.timer = setInterval(() => this.refresh(), 60000)
  }

  disconnect() {
    clearInterval(this.timer)
    this.request?.abort()
  }

  async refresh() {
    if (document.hidden || !this.autoTarget.checked || this.request) return
    const url = new URL(window.location.href)
    url.searchParams.set("live", "1")
    const request = this.request = new AbortController()
    const timeout = setTimeout(() => request.abort(), 15000)
    try {
      const response = await fetch(url, {
        headers: { "X-Background-Poll": "1" }, cache: "no-store", signal: request.signal
      })
      if (response.redirected || [401, 403].includes(response.status)) {
        clearInterval(this.timer)
        this.metricsTarget.replaceChildren()
        this.statusTarget.textContent = "Access ended. Reload to check your access."
        return
      }
      if (!response.ok) throw new Error()
      const html = await response.text()
      if (!this.element.isConnected || !this.autoTarget.checked) return
      this.metricsTarget.innerHTML = html
      this.statusTarget.textContent = ""
    } catch {
      if (this.element.isConnected) this.statusTarget.textContent = "Refresh failed. Showing previous samples."
    } finally {
      clearTimeout(timeout)
      this.request = null
    }
  }
}

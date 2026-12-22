import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["signal", "report", "connection", "fullscreen"]
  static values = { url: String }

  connect() {
    if (this.hasFullscreenTarget) this.fullscreenTarget.hidden = !document.fullscreenEnabled
    this.observer = new MutationObserver(() => {
      clearTimeout(this.delay)
      this.delay = setTimeout(() => this.refresh(), 300)
    })
    this.observer.observe(this.signalTarget, { childList: true })
    this.timer = setInterval(() => this.refresh(), 15000)
  }

  disconnect() {
    this.observer.disconnect()
    clearInterval(this.timer)
    clearTimeout(this.delay)
    this.request?.abort()
  }

  toggle() {
    if (document.fullscreenElement) document.exitFullscreen()
    else document.documentElement.requestFullscreen()
  }

  fullscreenChanged() {
    if (this.hasFullscreenTarget) this.fullscreenTarget.textContent = document.fullscreenElement ? "Exit full screen" : "Full screen"
  }

  async refresh() {
    if (document.hidden || this.request) return
    const request = this.request = new AbortController()
    const timeout = setTimeout(() => request.abort(), 12000)
    try {
      const response = await fetch(this.urlValue, { headers: { "X-Background-Poll": "1" }, cache: "no-store", signal: request.signal })
      if (response.redirected || [401, 403, 404].includes(response.status)) {
        this.reportTarget.replaceChildren()
        this.connectionTarget.textContent = "Access ended. Reload to sign in."
        clearInterval(this.timer)
        this.observer.disconnect()
        return
      }
      if (!response.ok) throw new Error("Refresh failed")
      const html = await response.text()
      if (!this.element.isConnected) return
      const focused = this.reportTarget.contains(document.activeElement) && document.activeElement.href
      this.reportTarget.innerHTML = html
      if (focused) Array.from(this.reportTarget.querySelectorAll("a")).find(link => link.href === focused)?.focus({ preventScroll: true })
      this.connectionTarget.textContent = ""
    } catch {
      if (this.element.isConnected) this.connectionTarget.textContent = "Updates delayed · showing last successful counts"
    } finally {
      clearTimeout(timeout)
      this.request = null
    }
  }
}

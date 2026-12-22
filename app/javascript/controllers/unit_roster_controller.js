import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static targets = ["row", "box", "count", "empty", "query", "signal", "connection", "warning", "report"]
  static values = { url: String }

  connect() {
    this.observer = new MutationObserver(() => {
      clearTimeout(this.delay)
      this.delay = setTimeout(() => this.refresh(), 250)
    })
    this.observer.observe(this.signalTarget, { childList: true })
    this.timer = setInterval(() => this.refresh(), 15000)
    this.filter()
  }

  disconnect() {
    this.observer.disconnect()
    clearInterval(this.timer)
    clearTimeout(this.delay)
    this.request?.abort()
  }

  async refresh() {
    if (document.hidden) return
    if (this.request) {
      this.pending = true
      return
    }

    const request = this.request = new AbortController()
    const timeout = setTimeout(() => request.abort(), 12000)
    try {
      const response = await fetch(this.urlValue, {
        headers: { "X-Background-Poll": "1" }, cache: "no-store", signal: request.signal
      })
      if (response.redirected || [401, 403, 404].includes(response.status)) {
        this.disconnect()
        this.element.textContent = "Access changed. Reload to check your access."
        return
      }
      if (!response.ok) throw new Error("Refresh failed")
      const html = await response.text()
      if (request.signal.aborted || !this.element.isConnected) return
      this.renderReport(html)
      this.connectionTarget.textContent = "Updated " + new Date().toLocaleTimeString()
    } catch {
      if (this.element.isConnected && this.hasConnectionTarget) {
        this.connectionTarget.textContent = "Updates delayed · roster may be stale"
      }
    } finally {
      clearTimeout(timeout)
      this.request = null
      if (this.pending && this.element.isConnected && this.hasReportTarget) {
        this.pending = false
        this.refresh()
      }
    }
  }

  renderReport(html) {
    const next = document.createElement("template")
    next.innerHTML = html
    const selected = this.boxTargets.filter(box => box.checked)
    const checkChanged = this.reportTarget.querySelector("#check_id")?.value !== next.content.querySelector("#check_id")?.value
    // A selection includes the attendee revision. Never carry it onto newer data.
    for (const box of selected) {
      const replacement = next.content.getElementById(box.id)
      if (!checkChanged && replacement?.value === box.value) {
        replacement.checked = true
      } else {
        this.warningTarget.textContent = "Attendance changed. Review cleared selections before marking present."
      }
    }
    Turbo.morphChildren(this.reportTarget, next.content, {
      callbacks: {
        beforeNodeMorphed: (current, incoming) => {
          if (!current.id || current.id !== incoming?.id) return true
          return current.id !== "location" && !current.id.startsWith("unit_notes_panel_")
        }
      }
    })
    this.filter()
  }

  filter() {
    const query = this.queryTarget.value.trim().toLowerCase()
    for (const row of this.rowTargets) {
      row.hidden = !row.dataset.search.toLowerCase().includes(query)
    }
    this.emptyTarget.hidden = !query || this.rowTargets.some(row => !row.hidden)
    this.update()
  }

  update() {
    if (!this.hasCountTarget) return
    const selected = this.boxTargets.filter(box => box.checked)
    const hidden = selected.filter(box => box.closest("article").hidden).length
    this.countTarget.textContent = selected.length + " selected" + (hidden ? " · " + hidden + " hidden by search" : "")
  }
}

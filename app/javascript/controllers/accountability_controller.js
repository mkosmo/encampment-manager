import { Turbo } from "@hotwired/turbo-rails"
import { LiveUpdates, prepareRows, rowHeaders, unchanged } from "live_updates"
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["connection", "report", "query", "status", "group", "signal", "sort", "direction", "limit", "results", "windowFilter"]
  static values = { url: String }

  connect() {
    this.live = new LiveUpdates(this)
    this.stamp()
  }

  disconnect() {
    this.live.stop()
    clearTimeout(this.searchTimer)
    this.request?.abort()
  }

  schedule() {
    this.live.schedule()
  }

  stamp() {
    this.connectionTarget.textContent = "Updated " + new Date().toLocaleTimeString()
  }

  filter(event) {
    clearTimeout(this.searchTimer)
    this.request?.abort()
    this.request = null
    this.pendingPage = 1
    if (event?.target === this.queryTarget) {
      this.searchTimer = setTimeout(() => this.refresh(), 250)
    } else {
      this.refresh()
    }
  }

  page(event) {
    this.pendingPage = event.currentTarget.dataset.page || event.currentTarget.value
    this.queryTarget.scrollIntoView({ block: "center" })
    this.refresh()
  }

  async refresh() {
    if (document.hidden || this.reportTarget.querySelector("dialog[open]")) return
    clearTimeout(this.searchTimer)
    this.request?.abort()
    const request = new AbortController()
    this.request = request
    const timeout = setTimeout(() => request.abort(), 12000)
    const url = new URL(this.urlValue, window.location.href)
    if (this.hasQueryTarget) {
      const options = {
        attendee_search: this.queryTarget.value, group: this.groupTarget.value, status: this.statusTarget.value,
        sort: this.sortTarget.value, direction: this.directionTarget.value, limit: this.limitTarget.value,
        window: this.hasWindowFilterTarget ? this.windowFilterTarget.value : "",
        page: this.pendingPage || this.resultsTarget.dataset.page
      }
      for (const [key, value] of Object.entries(options)) {
        if (value) url.searchParams.set(key, value)
      }
    }
    try {
      const response = await fetch(url, { signal: request.signal, headers: this.pendingPage ? {} : rowHeaders(this.reportTarget), cache: "no-store" })
      if (response.redirected || [401, 403, 404].includes(response.status)) {
        window.location.reload()
        return
      }
      if (!response.ok) throw new Error("Dashboard unavailable")
      const html = await response.text()
      if (request.signal.aborted) return
      const panel = this.reportTarget
      if (panel.querySelector("dialog[open]")) return
      if (!this.hasQueryTarget && html.includes("attendee-list")) {
        window.location.reload()
        return
      }
      const checkId = panel.querySelector("#presence-form [name=check_id]")?.value
      const confirmedKeys = panel.querySelector("#keys_confirmation:checked")?.value
      const focus = document.activeElement
      const inputs = Array.from(panel.querySelectorAll("input[type=text],select[data-accountability-target]"))
      const values = inputs.map(input => [input.id || input.dataset.accountabilityTarget, input.value, input === focus])
      const caret = focus?.selectionStart
      const next = prepareRows(panel, html)
      Turbo.morphChildren(panel, next.content, {
        callbacks: { beforeNodeMorphed: (current, incoming) => !unchanged(current, incoming) }
      })
      const keyConfirmation = panel.querySelector("#keys_confirmation")
      if (keyConfirmation) keyConfirmation.checked = keyConfirmation.value === confirmedKeys
      for (const [key, value, focused] of values) {
        const input = panel.querySelector("#" + key) || panel.querySelector('[data-accountability-target="' + key + '"]')
        if (!input) continue
        if (key === "attendance-scan" && checkId !== input.form.elements.check_id.value) continue
        input.value = value
        if (focused) {
          input.focus({ preventScroll: true })
          if (caret != null) input.setSelectionRange(caret, caret)
        }
      }
      this.pendingPage = null
      this.stamp()
    } catch {
      if (this.element.isConnected && this.request === request) {
        this.connectionTarget.textContent = "Updates interrupted · data may be stale"
      }
    } finally {
      clearTimeout(timeout)
      if (this.request === request) this.request = null
    }
  }

  history(event) {
    window.location.assign(event.target.value)
  }

  select(event) {
    if (this.hasWindowFilterTarget) this.windowFilterTarget.value = "all"
    this.statusTarget.value = event.currentTarget.dataset.filter
    this.filter()
    this.queryTarget.scrollIntoView({ block: "center" })
  }

  clear() {
    if (this.hasWindowFilterTarget) this.windowFilterTarget.value = "all"
    this.queryTarget.value = this.groupTarget.value = this.statusTarget.value = ""
    this.filter()
  }
}

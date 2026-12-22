import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["counts", "message", "code", "retry", "controls"]
  static values = { url: String }

  connect() {
    this.pending ||= []
    this.guard = event => {
      if (this.pending.length && !event.target.elements?.token) {
        event.preventDefault()
        this.messageTarget.textContent = "Finish saving pending counts first."
      }
    }
    this.element.addEventListener("submit", this.guard, true)
    this.timer = setInterval(() => this.refresh(), 5000)
    this.warn = event => {
      if (this.pending.length) {
        event.preventDefault()
        event.returnValue = true
      }
    }
    window.addEventListener("beforeunload", this.warn)
    document.addEventListener("turbo:before-visit", this.warn)
  }

  disconnect() {
    if (!this.warn) return
    this.element.removeEventListener("submit", this.guard, true)
    clearInterval(this.timer)
    window.removeEventListener("beforeunload", this.warn)
    document.removeEventListener("turbo:before-visit", this.warn)
    this.request?.abort()
  }

  // Serialize rapid taps and reuse the original token after a lost response.
  count(event) {
    if (!crypto.randomUUID) return
    event.preventDefault()
    if (!this.retryTarget.hidden) {
      this.messageTarget.textContent = "Not added. Retry the pending count first."
      return
    }
    const form = event.currentTarget
    this.pending.push({ url: form.action, body: new FormData(form) })
    form.reset()
    form.elements.token.value = crypto.randomUUID()
    if (form.elements.scan_code) this.codeTarget.focus()
    this.send()
  }

  retry() {
    this.retryTarget.hidden = true
    this.send()
  }

  async send() {
    if (this.sending) return
    this.sending = true
    try {
      while (this.pending.length) {
        const { url, body } = this.pending[0]
        this.messageTarget.textContent = "Saving " + this.pending.length + " pending…"
        const response = await fetch(url, { method: "POST", body, headers: { Accept: "application/json" }, signal: AbortSignal.timeout(12000) })
        if (!response.ok && response.status !== 422) throw new Error()
        const result = await response.json()
        if (typeof result.message !== "string") throw new Error()
        this.pending.shift()
        this.messageTarget.classList.toggle("text-scarlet", !response.ok)
        this.messageTarget.textContent = result.message
      }
    } catch {
      this.messageTarget.textContent = "Count unconfirmed. Retry before leaving this page."
      this.retryTarget.hidden = false
    } finally {
      this.sending = false
      this.refresh()
    }
  }

  async refresh() {
    if (document.hidden || !this.element.isConnected) return
    this.request?.abort()
    const request = this.request = new AbortController()
    try {
      const response = await fetch(this.urlValue, { signal: request.signal, headers: { "X-Background-Poll": "1" }, cache: "no-store" })
      if (!response.ok || response.redirected) throw new Error()
      const html = await response.text()
      if (request.signal.aborted || this.pending.length) return
      this.countsTarget.innerHTML = html
      const closed = !!this.countsTarget.querySelector('[data-closed="true"]')
      if (this.hasControlsTarget) {
        this.controlsTarget.hidden = closed
      } else if (!closed) {
        // A page loaded while closed has no counting forms.
        window.location.reload()
      }
    } catch {
      if (this.hasMessageTarget && !request.signal.aborted && !this.pending.length) this.messageTarget.textContent = "Totals may be stale. Check your connection."
    }
  }
}

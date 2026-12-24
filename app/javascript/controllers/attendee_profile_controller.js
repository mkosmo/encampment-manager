import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["details", "notice"]
  static values = { url: String }

  connect() {
    this.timer = setInterval(() => this.refresh(), 15000)
  }

  disconnect() {
    clearInterval(this.timer)
    this.request?.abort()
  }

  async refresh() {
    if (document.hidden || this.request) return
    this.request = new AbortController()
    const timeout = setTimeout(() => this.request?.abort(), 12000)
    try {
      const response = await fetch(this.urlValue, { headers: { "X-Background-Poll": "1" }, cache: "no-store", signal: this.request.signal })
      if (response.redirected || [401, 403, 404].includes(response.status)) {
        window.location.reload()
        return
      }
      if (!response.ok) throw new Error()
      const html = await response.text()
      const panel = this.detailsTarget
      const template = document.createElement("template")
      template.innerHTML = html
      const revision = template.content.firstElementChild?.dataset.revision
      if (!revision) throw new Error()
      const keys = template.content.firstElementChild.dataset.keys
      const keysChanged = keys !== panel.firstElementChild.dataset.keys
      if (keysChanged) {
        const checkbox = document.getElementById("keys_confirmation")
        if (checkbox) {
          checkbox.checked = false
          checkbox.value = keys || ""
          checkbox.required = Boolean(keys)
          checkbox.disabled = !keys
          checkbox.closest("label").hidden = !keys
        }
      }
      if (keysChanged || revision !== panel.firstElementChild.dataset.revision) {
        panel.replaceChildren(template.content)
        const form = this.element.querySelector("#sign-in")
        if (form) {
          form.elements.profile_revision.value = revision
          form.querySelector("[type=checkbox]").checked = false
        }
        this.noticeTarget.textContent = "Attendee details changed. Review the updated information."
      } else if (this.interrupted) {
        this.noticeTarget.textContent = ""
      }
      this.interrupted = false
    } catch {
      if (!this.element.isConnected) return
      this.interrupted = true
      this.noticeTarget.textContent = "Updates interrupted. Refresh to verify attendee details."
    } finally {
      clearTimeout(timeout)
      this.request = null
    }
  }
}

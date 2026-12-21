import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["row", "count", "empty"]

  filter(event) {
    const terms = event.target.value.toLowerCase().trim().split(/\s+/)
    for (const row of this.rowTargets) {
      const text = row.textContent.toLowerCase()
      row.hidden = !terms.every(term => text.includes(term))
    }
    if (this.hasEmptyTarget) {
      this.emptyTarget.hidden = this.rowTargets.some(row => !row.hidden)
      this.count()
    }
  }

  selectMatches() {
    for (const row of this.rowTargets) {
      if (!row.hidden) row.querySelector("input").checked = true
    }
    this.count()
  }

  clear() {
    for (const row of this.rowTargets) row.querySelector("input").checked = false
    this.count()
  }

  count() {
    const selected = this.element.querySelectorAll("input:checked")
    const hidden = Array.from(selected).filter(input => input.closest("[hidden]")).length
    this.countTarget.textContent = selected.length + " selected" + (hidden ? " (" + hidden + " hidden by filter)" : "")
  }

  search(event) {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => event.target.form.requestSubmit(), 250)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}

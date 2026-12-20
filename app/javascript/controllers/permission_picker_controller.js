import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["row", "count"]

  filter(event) {
    const terms = event.target.value.toLowerCase().trim().split(/\s+/)
    for (const row of this.rowTargets) {
      const text = row.textContent.toLowerCase()
      row.hidden = !terms.every(term => text.includes(term))
    }
  }

  count() {
    this.countTarget.textContent = this.element.querySelectorAll("input:checked").length + " selected"
  }

  search(event) {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => event.target.form.requestSubmit(), 250)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}

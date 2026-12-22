import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["template", "rows", "total", "hours", "suggestion"]

  connect() {
    this.suggest()
  }

  suggest() {
    this.recommendedHours = Math.ceil(this.totalTarget.valueAsNumber * 80 / 6000)
    this.suggestionTarget.disabled = !(this.recommendedHours > 0)
    this.suggestionTarget.textContent = this.suggestionTarget.disabled ? "Use 80%" : `Use 80% (${this.recommendedHours} hours)`
  }

  apply() {
    this.hoursTarget.value = this.recommendedHours
  }

  add() {
    const row = this.templateTarget.content.firstElementChild.cloneNode(true)
    this.rowsTarget.append(row)
    this.numberRow(row)
    row.querySelector("input").focus()
  }

  remove(event) {
    const row = event.currentTarget.closest("tr")
    const neighbor = row.nextElementSibling || row.previousElementSibling
    row.remove()
    for (const remaining of this.rowsTarget.rows) this.numberRow(remaining)
    neighbor?.querySelector("input").focus()
  }

  numberRow(row) {
    for (const field of row.querySelectorAll("[aria-label]")) {
      field.ariaLabel = field.getAttribute("aria-label").replace(/\d+$/, row.sectionRowIndex + 1)
    }
  }
}

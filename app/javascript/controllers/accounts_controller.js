import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["filters", "row", "count", "send"]

  disconnect() { clearTimeout(this.timer) }

  search(event) {
    if (event.type === "change" && event.target.type === "search") return
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.filtersTarget.requestSubmit(), 300)
  }

  toggle(event) {
    this.rowTargets.forEach(input => {
      if (!input.disabled) input.checked = event.target.checked
    })
    this.update()
  }

  update() {
    const total = this.rowTargets.filter(input => input.checked).length
    this.countTarget.textContent = total + " selected"
    this.sendTarget.disabled = total === 0
  }

  confirm(event) {
    const operation = event.target.elements.operation.selectedOptions[0].text
    if (!window.confirm(operation + " — " + this.countTarget.textContent + "?")) event.preventDefault()
  }
}

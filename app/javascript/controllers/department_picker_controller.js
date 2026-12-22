import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["option", "box", "count", "empty"]

  connect() {
    this.update()
  }

  filter(event) {
    const query = event.target.value.trim().toLowerCase()
    const options = this.optionTargets
    for (const option of options) {
      option.hidden = !option.textContent.toLowerCase().includes(query)
    }
    this.emptyTarget.hidden = options.some(option => !option.hidden)
  }

  update() {
    const selected = this.boxTargets.filter(box => box.checked)
    this.countTarget.textContent = selected.length + " selected"
  }

  clear() {
    for (const box of this.boxTargets) box.checked = false
    this.update()
  }
}

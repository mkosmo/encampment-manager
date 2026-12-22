import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["select", "manual"]

  connect() {
    if (this.hasSelectTarget) this.sync()
  }

  change() {
    this.sync()
    if (!this.manualTarget.hidden) this.manualTarget.querySelector("input").focus()
  }

  sync() {
    const select = this.selectTarget
    const input = this.manualTarget.querySelector("input")
    const custom = select.selectedIndex === select.options.length - 1
    this.manualTarget.hidden = !custom
    input.disabled = !custom
    select.required = !custom
    // Submit only the active field, including when editing a one-off value.
    if (custom) select.removeAttribute("name")
    else select.name = input.name
  }
}

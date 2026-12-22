import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["toggle", "panel"]

  connect() {
    if (!this.hasToggleTarget) return
    this.toggleTarget.classList.replace("hidden", "flex")
    this.close()
  }

  toggle() {
    if (this.toggleTarget.getAttribute("aria-expanded") === "true") {
      this.close()
    } else {
      this.panelTarget.classList.remove("max-lg:hidden")
      this.toggleTarget.setAttribute("aria-expanded", "true")
    }
  }

  close() {
    if (!this.hasToggleTarget) return
    this.panelTarget.classList.add("max-lg:hidden")
    this.toggleTarget.setAttribute("aria-expanded", "false")
    this.panelTarget.querySelectorAll("details[open]").forEach(menu => menu.open = false)
  }

  outside(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  escape(event) {
    if (!this.hasToggleTarget || this.toggleTarget.getAttribute("aria-expanded") !== "true") return

    this.close()
    this.toggleTarget.focus()
  }
}

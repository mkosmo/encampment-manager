import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.observer = new ResizeObserver(() => this.fit())
    this.observer.observe(this.element)
    this.fit()
  }

  disconnect() {
    this.observer.disconnect()
  }

  fit() {
    for (const card of this.element.querySelectorAll(".door-card")) {
      card.style.removeProperty("--scale")
      // Let long names and flight assignments wrap without pushing the footer off the card.
      for (let scale = 95; scale >= 30 && card.scrollHeight > card.clientHeight; scale -= 5) {
        card.style.setProperty("--scale", scale / 100)
      }
    }
  }
}

import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["all", "item", "submit"]

  connect() {
    if (this.hasAllTarget) this.count()
  }

  toggle() {
    for (const item of this.itemTargets) item.checked = this.allTarget.checked
    this.count()
  }

  count() {
    const selected = this.itemTargets.filter(item => item.checked).length
    this.allTarget.indeterminate = selected > 0 && selected < this.itemTargets.length
    this.allTarget.checked = selected === this.itemTargets.length
    this.submitTarget.value = selected ? `Mark ${selected} as no-show and close` : this.submitTarget.dataset.heading
  }
}

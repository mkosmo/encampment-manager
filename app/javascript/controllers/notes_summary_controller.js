import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["form"]

  disconnect() { this.cancel() }

  cancel() { clearTimeout(this.timer) }

  search() {
    this.cancel()
    this.timer = setTimeout(() => this.formTarget.requestSubmit(), 400)
  }

  page(event) {
    const button = this.element.querySelector("[data-page-jump]")
    button.value = event.target.value
    this.formTarget.requestSubmit(button)
  }
}

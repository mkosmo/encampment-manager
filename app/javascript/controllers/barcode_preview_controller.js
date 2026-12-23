import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["canvas", "error"]

  connect() {
    this.draw()
  }

  draw() {
    const canvas = this.canvasTarget
    const settings = JSON.parse(canvas.dataset.settings)
    for (const input of this.element.querySelectorAll("[data-option]")) {
      settings[input.dataset.option] = input.value
    }
    for (const field of this.element.querySelectorAll("[data-formats]")) {
      field.hidden = !field.dataset.formats.split(" ").includes(settings.barcode_type)
    }
    canvas.hidden = true
    try {
      window.renderLabelBarcode(canvas, settings)
      canvas.hidden = false
      this.errorTarget.hidden = true
    } catch {
      this.errorTarget.hidden = false
    }
  }
}

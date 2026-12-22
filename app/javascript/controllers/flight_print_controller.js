import { Controller } from "@hotwired/stimulus"

// Browser support for break-before: right varies. Measure actual wrapped rows
// with the same Letter layout used for printing, then insert explicit backs.
export default class extends Controller {
  static targets = ["duplex", "source"]

  paginate() {
    this.reset()
    if (!this.duplexTarget.checked || !this.hasSourceTarget) return

    this.pages = document.createElement("div")
    this.pages.className = "flight-pages"
    this.element.append(this.pages)
    for (const flight of this.sourceTarget.children) {
      if (this.pages.childElementCount % 2) {
        this.pages.append(document.createElement("div"))
      }
      this.splitFlight(flight)
    }
    this.element.classList.add("flight-duplex")
  }

  splitFlight(flight) {
    const template = flight.cloneNode(true)
    template.querySelector("tbody").replaceChildren()
    let sheet = this.addSheet(template)
    let body = sheet.querySelector("tbody")
    for (const original of flight.querySelectorAll("tbody tr")) {
      const row = original.cloneNode(true)
      body.append(row)
      if (body.rows.length > 1 && sheet.scrollHeight > sheet.clientHeight) {
        sheet = this.addSheet(template)
        body = sheet.querySelector("tbody")
        body.append(row)
      }
    }
  }

  addSheet(template) {
    const sheet = template.cloneNode(true)
    this.pages.append(sheet)
    return sheet
  }

  reset() {
    this.pages?.remove()
    this.element.classList.remove("flight-duplex")
  }

  disconnect() {
    this.reset()
  }
}

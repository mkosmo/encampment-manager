import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["row"]

  filter(event) {
    const query = event.target.value.trim().toLowerCase()
    this.rowTargets.forEach(row => {
      row.hidden = !row.dataset.name.toLowerCase().includes(query)
    })
  }
}

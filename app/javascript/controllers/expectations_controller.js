import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["query", "group", "source", "row", "count", "all", "submit"]

  connect() {
    this.filter()
  }

  filter() {
    const terms = this.queryTarget.value.toLowerCase().trim().split(/\s+/)
    const group = this.groupTarget.value
    const source = this.sourceTarget.value
    this.matches = []
    for (const row of this.rowTargets) {
      const text = row.textContent.toLowerCase()
      row.hidden = (group && !row.dataset.groups.split(" ").includes(group)) ||
        (source && source !== row.dataset.window) || !terms.every(term => text.includes(term))
      const checkbox = row.querySelector("input")
      if (row.hidden) checkbox.checked = false
      else this.matches.push(checkbox)
    }
    this.update()
  }

  toggle() {
    for (const checkbox of this.matches) checkbox.checked = this.allTarget.checked
    this.update()
  }

  update() {
    const count = this.matches.filter(checkbox => checkbox.checked).length
    this.countTarget.textContent = count + " selected of " + this.matches.length + " matches"
    this.allTarget.checked = count > 0 && count === this.matches.length
    this.allTarget.indeterminate = count > 0 && count < this.matches.length
    this.submitTarget.disabled = count === 0
  }
}

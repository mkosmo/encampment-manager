import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["query", "row", "box", "count", "summary", "submit", "matches"]

  connect() {
    this.rows = this.rowTargets.map(row => ({
      row, text: row.dataset.search.toLowerCase(), box: row.querySelector("input[type=checkbox]")
    }))
    this.filter()
  }

  filter() {
    const words = this.queryTarget.value.toLowerCase().trim().split(/\s+/)
    for (const { row, text } of this.rows) row.hidden = !words.every(word => text.includes(word))
    if (this.hasMatchesTarget) this.matchesTarget.textContent = ""
    this.update()
  }

  enter(event) {
    event.preventDefault()
    if (this.hasMatchesTarget && /^\d+$/.test(this.queryTarget.value)) this.scan()
  }

  scan() {
    const capid = this.queryTarget.value
    for (const { row } of this.rows) row.hidden = !row.dataset.holder.endsWith(" · " + capid)
    const count = this.rows.filter(({ row }) => !row.hidden).length
    this.matchesTarget.textContent = count
      ? count + " outstanding " + (count === 1 ? "key" : "keys") + " for CAPID " + capid
      : "No outstanding keys found for CAPID " + capid
    this.queryTarget.select()
    this.update()
  }

  selectShown() {
    for (const { row, box } of this.rows) if (!row.hidden) box.checked = true
    this.update()
  }

  clear() {
    for (const box of this.boxTargets) box.checked = false
    this.update()
  }

  update() {
    if (!this.hasSubmitTarget) return
    const selected = this.boxTargets.filter(box => box.checked)
    this.countTarget.textContent = selected.length + " selected"
    this.submitTarget.disabled = !selected.length
    this.summaryTarget.hidden = !selected.length
    this.summaryTarget.textContent = selected.map(box => box.dataset.label).join(", ")
  }
}

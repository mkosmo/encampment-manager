import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["filters", "row", "query", "status", "unit", "count", "apply", "group"]

  connect() {
    this.filtersTarget.hidden = false
    this.rows = this.rowTargets.map(row => ({
      row,
      text: (row.dataset.search || row.innerText).toLowerCase() + " " + (row.querySelector("a[href^='tel:']")?.getAttribute("href").slice(4) || ""),
      checkbox: row.querySelector("input[type=checkbox]")
    }))
    for (const group of this.groupTargets) {
      const saved = sessionStorage.getItem(group.id)
      if (saved !== null) group.open = saved === "true"
    }
    this.filter()
  }

  filter() {
    const terms = this.queryTarget.value.toLowerCase().trim().split(/\s+/)
    const status = this.hasStatusTarget && this.statusTarget.value
    const unit = this.hasUnitTarget && this.unitTarget.value
    for (const { row, text, checkbox } of this.rows) {
      row.hidden = !terms.every(term => text.includes(term)) ||
        (status && row.dataset.status !== status) || (unit && row.dataset.unit !== unit)
      if (row.hidden && checkbox) checkbox.checked = false
    }
    this.filterGroups(terms.some(Boolean))
    this.count()
  }

  rememberGroup({ currentTarget }) {
    if (!this.queryTarget.value.trim()) sessionStorage.setItem(currentTarget.id, currentTarget.open)
  }

  filterGroups(searching) {
    for (const group of this.groupTargets) {
      if (searching) {
        group.dataset.beforeSearch ??= String(group.open)
        group.hidden = !group.querySelector('[data-roster-target="row"]:not([hidden])')
        group.open = !group.hidden
      } else if (group.dataset.beforeSearch !== undefined) {
        group.hidden = false
        group.open = group.dataset.beforeSearch === "true"
        delete group.dataset.beforeSearch
      }
    }
  }

  count() {
    const shown = this.rows.filter(({ row }) => !row.hidden).length
    const selected = this.rows.filter(({ checkbox }) => checkbox?.checked).length
    this.countTarget.textContent = shown + " shown" + (selected ? " · " + selected + " selected" : "")
    if (this.hasApplyTarget) this.applyTarget.disabled = !selected
  }
}

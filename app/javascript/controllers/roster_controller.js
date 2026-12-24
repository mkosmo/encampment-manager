import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["filters", "row", "query", "status", "unit", "count", "apply", "group", "saved", "openBeds"]

  connect() {
    this.filtersTarget.hidden = false
    this.indexRows()
    for (const group of this.groupTargets) {
      const saved = sessionStorage.getItem(group.id)
      if (saved !== null) group.open = saved === "true"
    }
    this.filter()
  }

  rememberPosition(event) {
    const row = event.target.closest('[data-roster-target="row"]')
    if (row) this.anchor = { id: row.id, top: row.getBoundingClientRect().top, scroll: window.scrollY }
  }

  savedTargetConnected(message) {
    this.indexRows()
    if (this.openBedsOnly) this.filter()
    const row = message.closest('[data-roster-target="row"]')
    if (row.hidden || row.id !== this.anchor?.id) return

    const anchor = this.anchor
    this.anchor = null
    requestAnimationFrame(() => {
      const offset = row.getBoundingClientRect().top - anchor.top
      if (Math.abs(window.scrollY - anchor.scroll) < 2) window.scrollBy(0, offset)
    })
  }

  indexRows() {
    const includeBeds = this.hasOpenBedsTarget
    this.rows = this.rowTargets.map(row => ({
      row,
      beds: includeBeds ? Array.from(row.querySelectorAll("[data-bed-open]")) : [],
      text: (row.dataset.search || row.innerText).toLowerCase() + " " + (row.querySelector("a[href^='tel:']")?.getAttribute("href").slice(4) || ""),
      checkbox: row.querySelector('input[name="student_ids[]"]')
    }))
  }

  get openBedsOnly() {
    return this.hasOpenBedsTarget && this.openBedsTarget.checked
  }

  filter() {
    const terms = this.queryTarget.value.toLowerCase().trim().split(/\s+/)
    const status = this.hasStatusTarget && this.statusTarget.value
    const unit = this.hasUnitTarget && this.unitTarget.value
    const openOnly = this.openBedsOnly
    let bedCount = 0
    for (const { row, text, checkbox, beds } of this.rows) {
      for (const bed of beds) bed.hidden = openOnly && bed.dataset.bedOpen !== "true"
      const vacancies = openOnly ? beds.filter(bed => !bed.hidden).length : 0
      row.hidden = (openOnly && !vacancies) || !terms.every(term => text.includes(term)) ||
        (status && row.dataset.status !== status) || (unit && row.dataset.unit !== unit)
      if (!row.hidden) bedCount += vacancies
      if (row.hidden && checkbox) checkbox.checked = false
    }
    this.filterGroups(openOnly || terms.some(Boolean))
    if (openOnly) {
      this.countTarget.textContent = bedCount + (bedCount === 1 ? " bed shown" : " beds shown")
    } else {
      this.count()
    }
  }

  rememberGroup({ currentTarget }) {
    if (!this.openBedsOnly && !this.queryTarget.value.trim()) sessionStorage.setItem(currentTarget.id, currentTarget.open)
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

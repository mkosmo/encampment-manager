import { Controller } from "@hotwired/stimulus"

const parentFields = { WING: "region", GROUP: "wing", UNIT: "wing" }

function normalize(text) {
  return text.toLowerCase().replace(/\bsquadron\b/g, "sqdn").replace(/[\s.·-]+/g, "")
}

export function searchMatcher(query) {
  const term = normalize(query)
  return text => normalize(text).includes(term)
}

export default class extends Controller {
  static targets = ["controls", "type", "parentLabel", "caption", "parent", "count"]

  connect() {
    this.rows = Array.from(this.element.querySelectorAll("option[data-level]"))
    const available = new Set(this.rows.map(row => row.dataset.level))
    for (const radio of this.typeTargets) {
      radio.closest("label").hidden = !!radio.value && !available.has(radio.value)
    }
    this.controlsTarget.hidden = this.typeTargets.every(radio => !available.has(radio.value))
    this.changeType()
  }

  changeType() {
    this.level = this.typeTargets.find(radio => radio.checked)?.value || ""
    const field = parentFields[this.level]
    this.parentLabelTarget.hidden = !field
    if (field) this.populateParents(field)
    this.field = field
    this.apply()
  }

  populateParents(field) {
    // Only offer parents with authorized children of this type. An admin
    // with access to a child alone can still filter by its parent code.
    const codes = new Set()
    const names = new Map()
    for (const row of this.rows) {
      const code = row.dataset[field]
      if (!code) continue
      if (row.dataset.level === this.level) codes.add(code)
      if (row.dataset.level === field.toUpperCase()) names.set(code, row.textContent)
    }

    const select = this.parentTarget
    const previous = select.value
    this.captionTarget.textContent = field === "wing" ? "Wing" : "Region"
    select.replaceChildren(new Option(`All ${field}s`, ""))
    const options = Array.from(codes, code => new Option(names.get(code) || code, code))
    options.sort((a, b) => a.text.localeCompare(b.text, "en", { sensitivity: "base" }))
    select.append(...options)
    if (field === this.field && codes.has(previous)) select.value = previous
  }

  apply() {
    const parent = this.field && this.parentTarget.value
    let count = 0
    for (const row of this.rows) {
      const data = row.dataset
      const visible = (!this.level || data.level === this.level) &&
        (!parent || data[this.field] === parent)
      row.hidden = !visible
      if (visible) count++
    }
    this.count = count
    this.updateCount()
    this.dispatch("change")
  }

  updateCount(event) {
    const count = event?.detail.count ?? this.count
    this.countTarget.textContent = count === 1 ? "1 result" : `${count} results`
  }

  reset() {
    this.typeTargets[0].checked = true
    this.changeType()
    this.dispatch("reset")
  }
}

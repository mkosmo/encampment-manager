import { Controller } from "@hotwired/stimulus"
import { searchMatcher } from "controllers/unit_filter_controller"

// Keep the authorized Rails select as the submitted field and no-JS fallback.
export default class extends Controller {
  static targets = ["label", "select", "picker", "input", "popup", "list", "empty"]

  connect() {
    // An empty value can be a real choice (the activity director) or a required field's prompt.
    this.hasPrompt = this.selectTarget.required
    this.options = Array.from(this.selectTarget.options)
      .filter(option => !option.disabled && (option.value || !this.hasPrompt))

    this.inputTarget.value = this.selection?.text || ""
    this.inputTarget.required = true
    this.selectTarget.required = false
    this.selectTarget.hidden = true
    this.labelTarget.htmlFor = this.inputTarget.id
    this.pickerTarget.hidden = false
  }

  disconnect() {
    this.close()
    this.pickerTarget.hidden = true
    this.inputTarget.required = false
    this.selectTarget.hidden = false
    this.selectTarget.required = this.hasPrompt
    this.labelTarget.htmlFor = this.selectTarget.id
  }

  get selection() {
    return this.options.find(option => option.selected)
  }

  reset() {
    if (!this.selectTarget.value) {
      this.inputTarget.value = ""
      this.inputTarget.setCustomValidity("")
    }
  }

  refine() {
    if (this.selectTarget.selectedOptions[0]?.hidden) {
      this.selectTarget.value = ""
      this.inputTarget.value = ""
      this.inputTarget.setCustomValidity("")
    }
    this.close()
  }

  open() {
    if (!this.popupTarget.hidden) return
    const selected = this.selection
    if (selected) this.inputTarget.select()
    this.showResults(selected ? "" : this.inputTarget.value)
  }

  filter() {
    this.selectTarget.selectedIndex = -1
    this.inputTarget.setCustomValidity(this.inputTarget.value ? "Select a result from the list." : "")
    this.showResults(this.inputTarget.value)
  }

  showResults(query) {
    const matchesQuery = searchMatcher(query)
    const matches = this.options.filter(option => !option.hidden &&
      matchesQuery([option.closest("optgroup")?.label, option.text].join(" ")))
    const list = this.listTarget
    const items = []
    let previousGroup
    this.rows = matches.map(option => {
      const group = option.closest("optgroup")
      if (group && group !== previousGroup) {
        const heading = document.createElement("li")
        heading.role = "presentation"
        heading.className = "bg-surface px-3 py-2 text-sm font-bold text-cap"
        heading.textContent = group.label
        items.push(heading)
      }
      previousGroup = group
      const row = document.createElement("li")
      row.id = list.id + "_" + option.index
      row.role = "option"
      row.dataset.value = option.value
      row.textContent = option.text
      row.className = "cursor-pointer px-3 py-2 hover:bg-surface aria-selected:bg-cap aria-selected:text-white"
      if (group) row.setAttribute("aria-label", group.label + " · " + option.text)
      items.push(row)
      return row
    })
    list.replaceChildren(...items)
    this.dispatch("results", { detail: { count: matches.length } })
    this.emptyTarget.hidden = matches.length > 0
    this.popupTarget.hidden = false
    this.inputTarget.setAttribute("aria-expanded", "true")
    this.highlight(query && matches.length ? 0 : matches.findIndex(option => option.selected))
  }

  highlight(index) {
    this.active?.setAttribute("aria-selected", "false")
    this.index = index
    this.active = this.rows[index]
    if (this.active) {
      this.active.setAttribute("aria-selected", "true")
      this.inputTarget.setAttribute("aria-activedescendant", this.active.id)
      this.active.scrollIntoView({ block: "nearest" })
    } else {
      this.inputTarget.removeAttribute("aria-activedescendant")
      this.listTarget.scrollTop = 0
    }
  }

  navigate(event) {
    if (event.isComposing) return
    if (event.key === "Escape") return this.close()
    if (event.key === "Enter" && !this.popupTarget.hidden && this.active) {
      event.preventDefault()
      return this.select(this.active)
    }
    if (!["ArrowDown", "ArrowUp"].includes(event.key)) return
    event.preventDefault()
    this.open()
    const count = this.rows.length
    if (!count) return
    const down = event.key === "ArrowDown"
    this.highlight(down ? (this.index + 1) % count : (this.index <= 0 ? count - 1 : this.index - 1))
  }

  keepFocus(event) {
    event.preventDefault()
  }

  choose(event) {
    const row = event.target.closest('[role="option"]')
    if (row) this.select(row)
  }

  select(row) {
    this.selectTarget.value = row.dataset.value
    this.inputTarget.value = row.textContent
    this.inputTarget.setCustomValidity("")
    this.close()
    this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
  }

  close() {
    this.dispatch("results")
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.inputTarget.removeAttribute("aria-activedescendant")
    this.popupTarget.hidden = true
  }
}

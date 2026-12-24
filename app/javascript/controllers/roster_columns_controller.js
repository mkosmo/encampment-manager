import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["row", "status"]

  update() {
    const selected = this.element.querySelector("input:checked")
    for (const row of this.rowTargets) {
      row.querySelector("input").setCustomValidity(selected ? "" : "Choose at least one column.")
    }
  }

  start(event) {
    if (!event.isPrimary || event.button !== 0 || this.moving) return
    event.preventDefault()
    const row = event.currentTarget.closest("li")
    // Capture on the list so moving the row cannot interrupt the drag.
    row.parentElement.setPointerCapture(event.pointerId)
    this.moving = { row, pointer: event.pointerId, offset: event.clientY - row.getBoundingClientRect().top }
    row.classList.add("dragging")
  }

  drag(event) {
    if (this.moving?.pointer !== event.pointerId) return
    const { row, offset } = this.moving
    const top = event.clientY - offset
    const center = top + row.offsetHeight / 2
    row.style.transform = ""
    const rows = this.rowTargets
    const index = rows.findIndex(other => center < other.getBoundingClientRect().bottom)
    const target = rows[index] || rows.at(-1)
    if (target !== row) {
      if (rows.indexOf(target) < rows.indexOf(row)) target.before(row)
      else target.after(row)
    }
    row.style.transform = `translateY(${top - row.getBoundingClientRect().top}px)`
  }

  finish(event) {
    if (this.moving?.pointer !== event.pointerId) return
    const { row } = this.moving
    this.moving = null
    row.classList.remove("dragging")
    row.style.transform = ""
    this.announce(row)
  }

  up(event) {
    event.preventDefault()
    const row = event.currentTarget.closest("li")
    row.previousElementSibling?.before(row)
    this.announce(row)
  }

  down(event) {
    event.preventDefault()
    const row = event.currentTarget.closest("li")
    row.nextElementSibling?.after(row)
    this.announce(row)
  }

  announce(row) {
    row.querySelector("button").focus({ preventScroll: true })
    const rows = this.rowTargets
    this.statusTarget.textContent = `${row.querySelector("label").textContent.trim()}, position ${rows.indexOf(row) + 1} of ${rows.length}`
  }
}

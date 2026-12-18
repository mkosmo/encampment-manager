import { Controller } from "@hotwired/stimulus"

function normalize(text) {
  return text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim()
}

export default class extends Controller {
  static targets = ["controls", "branch", "search", "query", "clear", "status", "label"]

  connect() {
    if (!this.hasLabelTarget) return

    this.searchTarget.hidden = false
    this.controlsTarget.hidden = !this.hasBranchTarget
    // Visit children first so a match can reveal its ancestors.
    this.entries = this.labelTargets.reverse().map(label => {
      const row = label.closest("li")
      return {
        label, row, text: normalize(label.textContent), ancestors: normalize(label.dataset.ancestors || ""),
        branch: row?.querySelector(":scope > details"),
        parent: row?.closest("details")
      }
    })
    if (this.queryTarget.value) this.filter()
  }

  filter() {
    const query = normalize(this.queryTarget.value)
    if (!query) return this.restore()

    this.openBranches ??= new Set(this.branchTargets.filter(branch => branch.open))
    this.controlsTarget.hidden = true
    this.clearTarget.hidden = false
    const terms = query.split(" ")
    const revealed = new Set()
    let count = 0

    for (const { label, row, text, ancestors, branch, parent } of this.entries) {
      const matches = terms.some(term => text.includes(term)) &&
        terms.every(term => text.includes(term) || ancestors.includes(term))
      if (matches) count++
      label.classList.toggle("bg-amber-100", matches)
      if (branch) {
        branch.open = revealed.has(branch)
        branch.querySelector("summary").hidden = true
      }
      if (row) row.hidden = !matches && !revealed.has(branch)
      if (parent && !row.hidden) revealed.add(parent)
    }

    this.statusTarget.textContent = count === 0 ? this.statusTarget.dataset.empty : count === 1 ? "1 match" : count + " matches"
  }

  restore() {
    if (!this.openBranches) return
    for (const { label, row, branch } of this.entries) {
      label.classList.remove("bg-amber-100")
      if (row) row.hidden = false
      if (branch) {
        branch.open = this.openBranches.has(branch)
        branch.querySelector("summary").hidden = false
      }
    }
    this.openBranches = null
    this.controlsTarget.hidden = !this.hasBranchTarget
    this.clearTarget.hidden = true
    this.statusTarget.textContent = ""
  }

  reset() {
    if (!this.hasQueryTarget) return
    this.queryTarget.value = ""
    this.restore()
  }

  clear() {
    this.reset()
    this.queryTarget.focus()
  }

  expand() {
    this.branchTargets.forEach(branch => branch.open = true)
  }

  collapse() {
    this.branchTargets.forEach(branch => branch.open = false)
  }
}

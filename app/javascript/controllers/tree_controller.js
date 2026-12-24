import { Controller } from "@hotwired/stimulus"

function normalize(text) {
  return text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim()
}

export default class extends Controller {
  static targets = ["controls", "branch", "search", "query", "clear", "status", "label", "chart", "editor", "notice"]

  connect() {
    this.indexTree()
  }

  indexTree() {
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

  disconnect() {
    clearTimeout(this.noticeTimer)
  }

  rememberPosition(event) {
    const link = event.target.closest('a[data-turbo-frame="staff_editor"]')
    if (!link) return
    const row = link.closest("li")
    this.anchor = { id: row?.id, href: link.href, top: (row || link).getBoundingClientRect().top }
  }

  cancelEdit() {
    this.editorTarget.close()
  }

  editorLoaded({ target }) {
    const result = target.querySelector("template[data-message]")
    if (!result) {
      if (!target.querySelector("form")) return window.location.reload()
      if (!this.editorTarget.open) this.editorTarget.showModal()
      this.editorTarget.scrollTop = 0
      return
    }

    const expanded = this.openBranches || this.branchTargets.filter(branch => branch.open)
    const ids = new Set(Array.from(expanded, branch => branch.id))
    this.cancelEdit()
    this.chartTarget.replaceChildren(result.content)
    this.openBranches = null
    for (const branch of this.branchTargets) branch.open = ids.has(branch.id)

    const changed = document.getElementById(result.dataset.position)
    const original = document.getElementById(this.anchor?.id)
    // Reveal new and moved positions without collapsing unrelated branches.
    for (let branch = changed?.closest("details"); branch; branch = branch.parentElement.closest("details")) {
      branch.open = true
    }
    this.indexTree()
    const trigger = Array.from(this.chartTarget.querySelectorAll('a[data-turbo-frame="staff_editor"]'))
      .find(link => link.href === this.anchor?.href)
    const anchor = original || trigger || changed
    trigger?.focus({ preventScroll: true })
    if (anchor?.getClientRects().length && this.anchor) {
      window.scrollBy(0, anchor.getBoundingClientRect().top - this.anchor.top)
    }
    this.noticeTarget.textContent = result.dataset.message
    this.noticeTarget.hidden = false
    clearTimeout(this.noticeTimer)
    this.noticeTimer = setTimeout(() => { this.noticeTarget.hidden = true }, 3000)
    target.replaceChildren()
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

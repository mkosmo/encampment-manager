import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["query", "row", "box", "count", "summary", "submit", "matches", "holder", "room", "available", "held", "issued", "holders"]

  connect() {
    this.rows = this.rowTargets.map(row => ({
      row, text: row.dataset.search.toLowerCase(), box: row.querySelector("input[type=checkbox]")
    }))
    this.filter()
  }

  disconnect() {
    this.lookup?.abort()
  }

  resetHolder() {
    this.lookup?.abort()
    this.holderTarget.hidden = true
    this.availableTarget.replaceChildren()
    this.issuedTarget.hidden = true
    this.holdersTarget.replaceChildren()
    this.heldTarget.textContent = ""
  }

  async lookupHolder(event) {
    if (event.target.name !== "person_id") return
    this.resetHolder()
    if (!event.target.value) return

    this.lookup = new AbortController()
    const { signal } = this.lookup
    const url = new URL(this.holderTarget.dataset.url, window.location.origin)
    url.searchParams.set("person_id", event.target.value)
    this.holderTarget.hidden = false
    this.roomTarget.textContent = "Looking up room and keys…"
    try {
      const response = await fetch(url, { signal, headers: { Accept: "application/json" } })
      if (!response.ok) throw new Error()
      const { room, available, issued, held } = await response.json()
      if (signal.aborted) return

      this.roomTarget.textContent = room ? "Assigned room · " + room : "No visible room assignment"
      this.showHeldKeys(held)
      if (!room) return
      this.issuedTarget.hidden = !issued.length
      for (const { label, holder } of issued) {
        const row = document.createElement("li")
        row.textContent = label + " — " + holder
        this.holdersTarget.append(row)
      }
      if (!available.length) {
        this.availableTarget.textContent = "No keys available for this room."
        return
      }
      for (const key of available) {
        const button = document.createElement("button")
        button.type = "button"
        button.className = "rounded-md border border-cap bg-white px-3 py-2 text-sm font-bold text-cap aria-pressed:bg-cap aria-pressed:text-white"
        button.dataset.keyId = key.id
        button.dataset.label = key.label
        const box = this.boxTargets.find(box => box.value === key.id)
        if (box) {
          button.addEventListener("click", () => box.click())
        } else {
          button.disabled = true
          button.textContent = key.label + " · Reload to select"
        }
        this.availableTarget.append(button)
      }
      this.update()
    } catch {
      if (!signal.aborted) this.roomTarget.textContent = "Could not load room and keys. Select the holder again."
    }
  }

  showHeldKeys(keys) {
    const title = "Already held by this person"
    if (keys.length < 2) {
      this.heldTarget.textContent = title + " · " + (keys[0] || "None")
      return
    }

    const heading = document.createElement("strong")
    heading.textContent = title + " (" + keys.length + ")"
    const list = document.createElement("ul")
    list.className = "mt-1 list-disc space-y-1 pl-5"
    for (const label of keys) {
      const item = document.createElement("li")
      item.textContent = label
      list.append(item)
    }
    this.heldTarget.replaceChildren(heading, list)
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
    if (this.hasAvailableTarget) {
      for (const button of this.availableTarget.querySelectorAll("button:enabled")) {
        const checked = selected.some(box => box.value === button.dataset.keyId)
        button.setAttribute("aria-pressed", String(checked))
        button.textContent = (checked ? "Selected · " : "Select · ") + button.dataset.label
      }
    }
    this.countTarget.textContent = selected.length + " selected"
    this.submitTarget.disabled = !selected.length
    this.summaryTarget.hidden = !selected.length
    this.summaryTarget.textContent = selected.map(box => box.dataset.label).join(", ")
  }
}

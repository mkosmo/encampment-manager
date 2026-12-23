import { Controller } from "@hotwired/stimulus"

// Calendar arithmetic is on civil dates. Rails resolves local times in the event zone.
const shift = (date, days) => {
  const d = new Date(date + "T00:00Z")
  d.setUTCDate(d.getUTCDate() + days)
  return d.toISOString().slice(0, 10)
}
const minutes = time => Number(time.slice(0, 2)) * 60 + Number(time.slice(3))
const clock = n => [Math.floor(n / 60) % 24, n % 60].map(v => String(v).padStart(2, "0")).join(":")
const clamp = (v, min, max) => Math.max(min, Math.min(max, v))
const snap = n => Math.round(n / 15) * 15
const dayLabel = new Intl.DateTimeFormat("en", { timeZone: "UTC", weekday: "short", month: "short", day: "numeric" })

function node(tag, text = "", className = "") {
  const el = document.createElement(tag)
  el.className = className
  el.textContent = text
  return el
}

// Split overnight sessions for display only. A click on either half edits the original.
function segments(row) {
  const start = minutes(row.start_time), end = minutes(row.end_time)
  if (end > start) return [{ row, date: row.date, start, end }]
  const parts = [{ row, date: row.date, start, end: 1440 }]
  if (end) parts.push({ row, date: shift(row.date, 1), start: 0, end, continuation: true })
  return parts
}

// Assign side-by-side slots only within each connected group of overlapping blocks.
function layout(parts) {
  let ends = [], groupEnd = 0, group
  for (const part of parts.sort((a, b) => a.start - b.start || b.end - a.end)) {
    if (part.start >= groupEnd) {
      ends = []
      group = { width: 0 }
    }
    let slot = ends.findIndex(end => end <= part.start)
    if (slot < 0) slot = ends.length
    ends[slot] = Math.max(part.end, part.start + 13)
    groupEnd = Math.max(groupEnd, ends[slot])
    group.width = ends.length
    Object.assign(part, { slot, group })
  }
  return parts
}

export default class extends Controller {
  static values = { snapshot: Object, units: Array, url: String }
  static targets = ["grid", "date", "view", "audience", "library", "summary", "totals", "status",
    "revision", "source", "undo", "dialog", "details", "form", "heading", "error", "remove", "duplicate"]

  connect() {
    this.dataSet = this.snapshotValue
    this.units = [{ id: "", label: "Event-wide" }, ...this.unitsValue]
    if (this.hasUrlValue) this.libraryTarget.hidden = window.innerWidth < 850
    this.dateTarget.value ||= this.dataSet.sessions[0]?.date || new Date().toISOString().slice(0, 10)
    this.draw()
    if (this.hasUrlValue) this.gridTarget.scrollTop = 6 * this.hour
  }

  disconnect() { this.cancel() }

  get hour() { return parseFloat(getComputedStyle(this.element).getPropertyValue("--hour")) }
  get date() { return this.dateTarget.value }
  get week() { return this.viewTarget.value === "week" }
  get audience() { return this.audienceTarget.value }

  previous() { this.navigate(-1) }
  next() { this.navigate(1) }

  navigate(step) {
    this.dateTarget.value = shift(this.date, step * (this.week ? 7 : 1))
    this.draw()
  }

  draw() {
    this.dateTarget.value ||= this.lastDate
    this.lastDate = this.date
    const rows = this.dataSet.sessions
    if (this.hasUrlValue) this.updateReview(rows)

    const visible = new Set([""])
    let id = this.audience
    while (id && !visible.has(id)) {
      visible.add(id)
      id = this.units.find(u => u.id === id)?.parent
    }
    const units = this.units.filter(u => !this.audience || visible.has(u.id))
    const parts = rows.filter(r => !this.audience || visible.has(r.event_organization_id || "")).flatMap(segments)
    // For a viewer following one flight, put shared sessions in the same timeline.
    const combined = !this.hasUrlValue && !!this.audience
    this.columns = this.week ? Array.from({ length: 7 }, (_, i) => {
      const date = shift(this.date, i)
      return { date, id: this.audience, label: dayLabel.format(new Date(date)) }
    }) : units.filter(u => !combined || u.id === this.audience).map(u => ({ ...u, date: this.date }))

    const head = node("div", "", "planner-head planner-row")
    const body = node("div", "", "planner-row")
    const axis = node("div", "", "planner-axis")
    head.append(node("div", "Time"))
    body.append(axis)
    for (let i = 0; i < 24; i++) axis.append(node("div", clock(i * 60)))
    this.gridTarget.style.setProperty("--columns", this.columns.length)
    this.hourPixels = this.hour
    const displayed = []
    this.columns.forEach((col, index) => {
      head.append(node("div", col.label))
      const lane = node("div", "", "planner-lane")
      lane.dataset.index = index
      const entries = parts.filter(p => p.date === col.date && (combined || this.week || (p.row.event_organization_id || "") === col.id))
      displayed.push(...entries)
      for (const part of layout(entries)) lane.append(this.block(part))
      body.append(lane)
    })
    this.gridTarget.replaceChildren(head, body)
    if (!this.hasUrlValue) this.updatePublished(displayed)
  }

  updateReview(rows) {
    this.sourceTarget.value = this.date
    this.revisionTarget.value = this.dataSet.revision
    const conflicts = rows.filter(row => row.conflict).length
    const totals = this.dataSet.totals
    this.summaryTarget.textContent = (totals.length === 1 ? this.hours(totals[0]) : "Contact hours by group") +
      (conflicts ? " · " + conflicts + " conflicting sessions" : " · No audience conflicts")
    this.summaryTarget.classList.toggle("warning", conflicts > 0)
    this.totalsTarget.replaceChildren(...totals.map(t => node("p", this.hours(t) + " · " + t.gaps + " gaps")))
  }

  updatePublished(parts) {
    const count = new Set(parts.map(p => p.row.id)).size
    this.message(count ? count + (count === 1 ? " session" : " sessions") + " · Select a block for details" :
      "No published sessions for this selection.")
    const link = document.getElementById("published-list")
    const url = new URL(link.href)
    if (this.audience) url.searchParams.set("unit", this.audience)
    else url.searchParams.delete("unit")
    link.href = url
    const starts = parts.filter(part => !part.continuation).map(part => part.start)
    const start = starts.length ? Math.min(...starts) : parts[0]?.start ?? 360
    this.gridTarget.scrollTop = Math.max(0, start - 20) * this.hour / 60
    this.gridTarget.scrollLeft = 0
  }

  inspectSession(event) {
    const button = event.target.closest(".planner-block")
    if (!button) return
    const row = this.find(button.dataset.id)
    const audience = this.units.find(u => u.id === (row.event_organization_id || ""))?.label
    const end = row.end_time + (row.end_time < row.start_time ? " next day" : "")
    this.headingTarget.textContent = row.title
    const items = [
      ["When", dayLabel.format(new Date(row.date)) + " · " + row.start_time + "–" + end],
      ["Audience", [audience, row.staff && "Staff only"].filter(Boolean).join(" · ")],
      ["Location", row.location], ["Uniform", row.uniform], ["Lead", row.instructor],
      ["Activity", row.codes.join(" / ") + " · " + row.contact + " planned contact min"]
    ]
    this.detailsTarget.replaceChildren()
    for (const [label, value] of items) {
      if (!value) continue
      const item = node("div")
      item.append(node("dt", label, "text-sm font-bold text-cap"), node("dd", value))
      this.detailsTarget.append(item)
    }
    this.dialogTarget.showModal()
  }

  hours(t) {
    return t.label + " · " + Math.floor(t.minutes / 60) + "h " + t.minutes % 60 + "m planned"
  }

  position(el, start, end) {
    el.style.top = (start * this.hourPixels / 60) + "px"
    el.style.height = Math.max(24, (end - start) * this.hourPixels / 60 - 2) + "px"
  }

  block({ row, start, end, continuation, slot, group }) {
    const el = node("button", "", "planner-block" + (row.conflict ? " conflict" : ""))
    const width = 100 / group.width
    el.type = "button"
    el.dataset.id = row.id
    el.dataset.block = row.staff ? "staff" : row.block || "X"
    el.style.left = "calc(" + slot * width + "% + 2px)"
    el.style.width = "calc(" + width + "% - 4px)"
    this.position(el, start, end)
    const name = (row.conflict ? "⚠ " : "") + (continuation ? "↳ " : "") + row.codes.join("/") + " · " + row.title
    const time = row.start_time + "–" + row.end_time + (row.end_time < row.start_time ? " +1" : "")
    const unit = this.units.find(u => u.id === (row.event_organization_id || ""))?.label
    const details = [row.staff && "Staff only", unit, row.location, row.instructor].filter(Boolean).join(" · ")
    el.title = [row.conflict && "Audience conflict", name, time, details].filter(Boolean).join(" · ")
    el.setAttribute("aria-label", el.title)
    el.append(node("strong", name))
    if (end - start >= 24) el.append(node("span", time))
    if (end - start >= 34) el.append(node("span", details))
    if (continuation) el.dataset.continuation = "true"
    else if (this.hasUrlValue && (end !== 1440 || row.end_time === "00:00")) el.append(node("i"))
    return el
  }

  toggle() { this.libraryTarget.hidden = !this.libraryTarget.hidden }

  filter(event) {
    const query = event.target.value.trim().toLowerCase()
    this.clearLesson()
    for (const item of this.libraryTarget.querySelectorAll("[data-code]")) {
      item.hidden = !item.textContent.toLowerCase().includes(query)
    }
  }

  selectLesson(event) {
    const lesson = event.target.closest("[data-code]")
    const previous = this.lesson
    this.clearLesson()
    if (!lesson || lesson === previous) return
    this.lesson = lesson
    lesson.setAttribute("aria-pressed", "true")
    this.message("Click a time to place " + lesson.dataset.code)
  }

  clearLesson() {
    if (this.lesson) {
      this.lesson.setAttribute("aria-pressed", "false")
      this.message("")
    }
    this.lesson = null
    this.dragged = null
  }

  dragLesson(event) {
    this.clearLesson()
    this.dragged = event.target.closest("[data-code]")
    event.dataTransfer.setData("text/plain", this.dragged.dataset.code)
  }

  hover(event) {
    if (this.dragged && event.target.closest(".planner-lane")) event.preventDefault()
  }

  drop(event) {
    const lane = event.target.closest(".planner-lane")
    if (!lane || !this.dragged || this.busy) return
    event.preventDefault()
    this.place(lane, this.timeAt(event, lane), this.dragged)
  }

  place(lane, start, lesson, end) {
    const col = this.columns[lane.dataset.index]
    const duration = clamp(Number(lesson?.dataset.minutes || 30), 1, 1439)
    const row = { date: col.date, start_time: clock(start), end_time: clock(end ?? start + duration),
      event_organization_id: col.id, codes: lesson ? [lesson.dataset.code] : [] }
    this.clearLesson()
    if (lesson) this.save(row)
    else this.edit(row)
  }

  timeAt(event, lane) {
    return clamp(snap((event.clientY - lane.getBoundingClientRect().top) * 60 / this.hourPixels), 0, 1425)
  }

  begin(event) {
    const lane = event.target.closest(".planner-lane")
    this.touch = event.pointerType === "touch"
    if (!lane || event.button || this.drag || this.busy || this.touch) return
    const el = event.target.closest("[data-id]")
    const row = el && this.find(el.dataset.id)
    this.drag = { lane, el, row, x: event.clientX, y: event.clientY, pointer: event.pointerId,
      start: row ? minutes(row.start_time) : this.timeAt(event, lane), resize: event.target.tagName === "I" }
    this.gridTarget.setPointerCapture(event.pointerId)
    event.preventDefault()
  }

  move(event) {
    const d = this.drag
    if (!d || event.pointerId !== d.pointer || d.el?.dataset.continuation) return
    const dy = event.clientY - d.y
    if (!d.preview && Math.hypot(event.clientX - d.x, dy) < 5) return
    d.preview ||= node("div", "", "planner-preview")
    const lane = d.resize ? d.lane : document.elementFromPoint(event.clientX, event.clientY)?.closest(".planner-lane")
    d.destination = lane
    if (!lane) return d.preview.remove()
    const delta = snap(dy * 60 / this.hourPixels)
    if (!d.row) {
      d.from = clamp(d.start + Math.min(0, delta), 0, 1425)
      d.to = clamp(d.start + Math.max(15, delta), d.from + 15, 1440)
      if (delta < 0 && d.start > 0) d.to = d.start
    } else if (d.resize) {
      d.from = d.start
      d.to = clamp((minutes(d.row.end_time) || 1440) + delta, Math.min(d.start + 15, 1440), Math.min(1440, d.start + 1439))
    } else {
      const duration = (minutes(d.row.end_time) - d.start + 1440) % 1440
      d.from = clamp(d.start + delta, 0, 1439)
      d.to = d.from + duration
    }
    this.position(d.preview, d.from, Math.min(1440, d.to))
    d.preview.textContent = clock(d.from) + "–" + clock(d.to) + (d.to >= 1440 ? " +1" : "")
    lane.append(d.preview)
  }

  cancel() {
    this.drag?.preview?.remove()
    this.drag = null
  }

  end(event) {
    const d = this.drag
    if (!d || d.pointer !== event.pointerId) return
    this.cancel()
    if (!d.preview && d.row) return this.edit(d.row)
    const lane = d.preview ? d.destination : d.lane
    if (!lane || (d.preview && d.from === d.to)) return
    if (!d.row) return this.place(lane, d.from ?? d.start, this.lesson, d.to)
    const col = this.columns[lane.dataset.index]
    const unit = this.week ? d.row.event_organization_id : col.id
    if (col.date === d.row.date && d.from === d.start && clock(d.to) === d.row.end_time &&
        (unit || "") === (d.row.event_organization_id || "")) return
    this.save({ ...d.row, date: col.date, start_time: clock(d.from), end_time: clock(d.to), event_organization_id: unit })
  }

  activate(event) {
    // Mouse clicks were handled on pointerup. Keep native activation for keyboard and touch.
    if (this.busy || (event.detail && event.pointerType !== "touch" && !this.touch)) return
    this.touch = false
    const el = event.target.closest("[data-id]")
    if (el) return this.edit(this.find(el.dataset.id))
    const lane = event.target.closest(".planner-lane")
    if (lane) this.place(lane, this.timeAt(event, lane), this.lesson)
  }

  find(id) { return this.dataSet.sessions.find(row => row.id === id) }

  add(event) {
    event.preventDefault()
    if (!this.busy) this.edit({ date: this.date, event_organization_id: this.audience,
      start_time: "08:00", end_time: "08:30", codes: this.lesson ? [this.lesson.dataset.code] : [] })
  }

  edit(row) {
    this.clearLesson()
    this.editing = row
    this.errorTarget.textContent = ""
    this.headingTarget.textContent = row.id ? "Edit session" : "Add session"
    this.removeTarget.hidden = this.duplicateTarget.hidden = !row.id
    const form = this.formTarget
    form.reset()
    form.querySelector("[data-repeat]").hidden = !!row.id
    for (const field of form.querySelectorAll("[name^='training_session']")) {
      if (field.type === "hidden") continue
      if (field.multiple) {
        for (const option of field.options) option.selected = row.codes.includes(option.value)
      } else {
        field.value = row[field.name.split("[")[1].split("]")[0]] ?? ""
      }
    }
    form.querySelector("fieldset").dispatchEvent(new Event("reset-codes"))
    this.dialogTarget.showModal()
    this.dialogTarget.scrollTop = 0
  }

  close() { this.dialogTarget.close() }

  fields() {
    const values = new FormData(this.formTarget)
    const row = { ...this.editing, codes: values.getAll("training_session[codes][]").filter(Boolean) }
    for (const [name, value] of values) {
      const match = name.match(/^training_session\[(\w+)\]$/)
      if (match) row[match[1]] = value
    }
    return row
  }

  duplicate() {
    const row = this.fields()
    this.edit({ ...row, id: null, lock_version: null })
  }

  remove() {
    if (confirm("Remove this draft session?")) this.save(this.editing, "DELETE")
  }

  submit(event) {
    event.preventDefault()
    const row = this.fields()
    this.save(row, row.id ? "PATCH" : "POST", row.id ? null : this.formTarget.elements.repeat_until.value)
  }

  undo() {
    if (this.inverse) this.save(this.inverse.row, this.inverse.method, null, true)
  }

  message(text, warning = false) {
    this.statusTarget.textContent = text
    this.statusTarget.classList.toggle("warning", warning)
  }

  async revert(event) {
    if (this.busy) return
    const button = event.currentTarget
    const scope = {
      day: this.date, view: this.viewTarget.value, audience: this.audience || "all",
      revision: this.dataSet.revision, publication: button.dataset.publication
    }
    const range = this.week ? this.date + " through " + shift(this.date, 6) : this.date
    const audience = this.audience ? this.audienceTarget.selectedOptions[0].textContent +
      " only. Shared and inherited sessions stay unchanged." : "All organizations, including shared sessions."
    this.clearLesson()
    this.busy = true
    button.disabled = true
    this.message("Checking published schedule…")
    try {
      const plan = await this.request(button.dataset.url, "POST", scope)
      if (scope.day !== this.date || scope.view !== this.viewTarget.value || scope.audience !== (this.audience || "all")) {
        return this.message("Selection changed. Choose Revert to published again.")
      }
      if (!plan.remove && !plan.restore) return this.message("This selection already matches the published schedule.")
      const prompt = [
        "Revert sessions starting " + range + " to the published schedule?",
        audience,
        "Draft sessions to remove: " + plan.remove + " • Published sessions to restore: " + plan.restore,
        "This cannot be undone. The published schedule will stay unchanged."
      ]
      if (!confirm(prompt.join("\n\n"))) return this.message("Revert canceled.")
      this.message("Reverting…")
      this.dataSet = await this.request(button.dataset.url, "POST", { ...scope, confirmed: true })
      this.inverse = null
      this.undoTarget.disabled = true
      this.draw()
      this.message("Draft reverted to published for " + range + ".")
    } catch (error) {
      this.message(error.name === "Error" ? error.message : "Revert unconfirmed. Reload before retrying.", true)
    } finally {
      this.busy = false
      button.disabled = false
    }
  }

  async request(url, method, payload) {
    const response = await fetch(url, {
      method, headers: {
        Accept: "application/json", "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || ""
      },
      body: JSON.stringify(payload)
    })
    if (response.status === 403) throw new Error("You no longer have permission to edit this schedule.")
    if (response.status === 404) throw new Error("Schedule or session unavailable. Reload the draft before editing.")
    const data = await response.json()
    if (!response.ok) throw new Error(data.error || "Reload the schedule and check your access.")
    return data
  }

  async save(row, method = row.id ? "PATCH" : "POST", repeat = null, undoing = false) {
    if (this.busy) return
    this.busy = true
    this.formTarget.inert = true
    this.message("Saving…")
    this.errorTarget.textContent = ""
    this.undoTarget.disabled = true
    const before = this.find(row.id)
    const { id, lock_version, conflict, staff, block, ...attributes } = row
    try {
      const data = await this.request(this.urlValue + (id ? "/" + id : ""), method,
        { training_session: attributes, lock_version, repeat_until: repeat })
      if (data.mode !== this.dataSet.mode) return window.location.reload()
      this.dataSet = data
      this.inverse = null
      const saved = this.find(data.saved_id)
      if (!undoing && !repeat) {
        if (method === "DELETE") this.inverse = { method: "POST", row: { ...before, id: null, lock_version: null } }
        else if (method === "POST" && saved) this.inverse = { method: "DELETE", row: saved }
        else if (saved) this.inverse = { method: "PATCH", row: { ...before, lock_version: saved.lock_version } }
      }
      const fromDialog = this.dialogTarget.open
      this.close()
      if (saved && (!this.week || saved.date < this.date || saved.date > shift(this.date, 6))) {
        this.dateTarget.value = saved.date
      }
      if (saved && this.audience && saved.event_organization_id && !this.columns.some(col => col.id === saved.event_organization_id)
          && fromDialog) this.audienceTarget.value = saved.event_organization_id
      this.draw()
      if (saved && fromDialog) {
        const el = this.gridTarget.querySelector('[data-id="' + saved.id + '"]')
        el?.scrollIntoView({ block: "center", inline: "nearest" })
      }
      this.message(undoing ? "Change undone" : "Draft saved")
    } catch (error) {
      const text = error.name === "Error" ? error.message : "Save unconfirmed. Reload before retrying."
      this.message(text, true)
      this.errorTarget.textContent = text
    } finally {
      this.formTarget.inert = false
      this.busy = false
      this.undoTarget.disabled = !this.inverse
    }
  }
}

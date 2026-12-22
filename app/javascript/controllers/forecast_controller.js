import { Controller } from "@hotwired/stimulus"

const panels = [
  ["Temperature", "°F", [["air", "Air", "#002580"], ["heat", "Heat index", "#bf2033"], ["chill", "Wind chill", "#007392"], ["wbgt", "Est. WBGT", "#9140a0"]]],
  ["Humidity and precipitation chance", "%", [["humidity", "Humidity", "#00695c"], ["chance", "Precip. chance", "#3949ab"]]],
  ["Wind speed", " mph", [["wind", "Wind", "#6a3991"]]],
  ["Precipitation", " in", [["rain", "Precipitation", "#006eaa"]]]
]

// Pastel fills keep all four temperature curves legible, including over a black flag.
const flagColors = { White: "#f1f5f9", Green: "#bbf7d0", Yellow: "#fef08a", Red: "#fecaca", Black: "#a8b1bf" }
const heatColors = { low: flagColors.Green, moderate: flagColors.Yellow, high: flagColors.Red, extreme: flagColors.Black }
const coldColors = { low: "#e0f2fe", moderate: "#a5e1fc", high: "#93baff", extreme: "#ad9be7" }

function svgNode(name, attrs) {
  const el = document.createElementNS("http://www.w3.org/2000/svg", name)
  for (const [key, value] of Object.entries(attrs)) el.setAttribute(key, value)
  return el
}

export default class extends Controller {
  static targets = ["plots", "day", "stamp", "slider"]
  static values = { hours: Array }

  connect() {
    this.hours = this.hoursValue
    this.hiddenSeries = new Set()
    this.filter()
    this.resize = new ResizeObserver(() => {
      if (this.width !== this.plotsTarget.clientWidth) this.draw()
    })
    this.resize.observe(this.plotsTarget)
  }

  disconnect() { this.resize?.disconnect() }

  filter() {
    const date = this.dayTarget.value
    this.rows = this.hours.filter(row => !date || row.date === date)
    this.sliderTarget.max = this.rows.length - 1
    this.sliderTarget.value = 0
    this.draw()
  }

  inspectRisk(event) {
    const hour = this.hours[Number(event.currentTarget.dataset.index)]
    this.dayTarget.value = hour.date
    this.filter()
    this.sliderTarget.value = this.rows.indexOf(hour)
    this.inspectHour()
    this.sliderTarget.focus({ preventScroll: true })
    this.dayTarget.scrollIntoView({ block: "start" })
  }

  inspectHour() {
    const i = Number(this.sliderTarget.value)
    const row = this.rows[i]
    this.stampTarget.textContent = [row.label, row.risk].filter(Boolean).join(" · ")
    this.sliderTarget.setAttribute("aria-valuetext", row.label)
    for (const update of this.updaters) update(row, i)
  }

  draw() {
    this.width = this.plotsTarget.clientWidth
    this.updaters = []
    this.plotsTarget.replaceChildren()
    for (const panel of panels) this.plot(...panel)
    this.inspectHour()
  }

  shadeRisk(graph, box, x, right) {
    const used = new Set()
    let split = false
    this.rows.forEach((row, i) => {
      const bands = [
        ["WBGT", flagColors[row.flag]],
        ["Heat", heatColors[row.heatRisk]],
        ["Cold", coldColors[row.coldRisk]]
      ].filter(([, color]) => color)
      if (!bands.length) return

      // Match the nearest-hour selection used by the cursor, including both endpoints.
      const left = i === 0 ? 43 : x(i - 0.5)
      const end = i === this.rows.length - 1 ? right : x(i + 0.5)
      const height = 116 / bands.length
      if (bands.length > 1) split = true
      bands.forEach(([kind, color], index) => {
        used.add(kind)
        graph.append(svgNode("rect", {
          x: left, y: 16 + index * height, width: end - left, height, fill: color, "data-risk": kind
        }))
      })
    })

    for (const [kind, colors] of [["WBGT", flagColors], ["Heat", heatColors], ["Cold", coldColors]]) {
      if (!used.has(kind)) continue
      const key = document.createElement("div")
      key.className = "mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-slate-800"
      const title = document.createElement("b")
      title.textContent = kind === "WBGT" ? "WBGT flag" : "CAP " + kind.toLowerCase()
      key.append(title)
      for (const [name, color] of Object.entries(colors)) {
        const item = document.createElement("span")
        item.className = "inline-flex items-center gap-1"
        const swatch = document.createElement("span")
        swatch.className = "size-3 rounded-sm border border-slate-400"
        swatch.style.backgroundColor = color
        item.append(swatch, name[0].toUpperCase() + name.slice(1))
        key.append(item)
      }
      box.append(key)
    }
    if (split) {
      const note = document.createElement("p")
      note.className = "mt-2 text-xs"
      note.textContent = "Where both apply, the upper half shows the WBGT flag and the lower half shows CAP heat risk."
      box.append(note)
    }
  }

  plot(title, unit, series) {
    const width = Math.max(230, this.width)
    const right = width - 27
    const x = i => this.rows.length === 1 ? width / 2 : 43 + (right - 43) * i / (this.rows.length - 1)
    const visible = series.filter(([key]) => !this.hiddenSeries.has(key))
    const values = visible.flatMap(([key]) => this.rows.map(row => row[key])).filter(Number.isFinite)
    const low = unit === "°F" && values.length ? Math.floor(Math.min(...values) / 5) * 5 - 5 : 0
    const high = unit === "%" ? 100 : unit === "°F" ? Math.ceil(Math.max(...values, low + 5) / 5) * 5 + 5 :
      unit === " in" ? Math.ceil(Math.max(0.04, ...values) * 25) / 25 : Math.ceil(Math.max(4, ...values) / 4) * 4
    const y = value => 132 - 116 * (value - low) / (high - low)
    const box = document.createElement("section")
    const heading = document.createElement("h4")
    heading.className = "text-sm font-bold"
    heading.textContent = title
    const legend = document.createElement("div")
    legend.className = "my-1 flex flex-wrap gap-2"
    const graph = svgNode("svg", { width: "100%", height: 160, viewBox: `0 0 ${width} 160`, role: "img", "aria-label": title })
    box.append(heading, legend, graph)
    if (unit === "°F") this.shadeRisk(graph, box, x, right)
    this.plotsTarget.append(box)
    const label = (text, x, y, anchor) => {
      const el = svgNode("text", { x, y, "text-anchor": anchor, fill: "#475569", "font-size": 11 })
      el.textContent = text
      graph.append(el)
    }
    for (let n = 0; n <= 4; n++) {
      const value = low + n * (high - low) / 4
      graph.append(svgNode("line", { x1: 43, x2: right, y1: y(value), y2: y(value), stroke: "#dbe2ee" }))
      label(Number(value.toFixed(2)), 37, y(value) + 4, "end")
    }
    const short = this.rows.length <= 25
    const count = Math.min(this.rows.length - 1, Math.max(1, Math.floor((right - 43) / (short ? 70 : 100))))
    for (let n = 0; n <= count; n++) {
      const i = count ? Math.round(n * (this.rows.length - 1) / count) : 0
      const tick = short ? this.rows[i].clock : this.rows[i].tick + " " + this.rows[i].clock
      label(tick, x(i), 151, n === count && count > 0 ? "end" : "middle")
    }
    const cursor = svgNode("line", { y1: 10, y2: 132, stroke: "#475569", "stroke-dasharray": "4 3" })
    graph.append(cursor)
    this.updaters.push((row, i) => {
      cursor.setAttribute("x1", x(i))
      cursor.setAttribute("x2", x(i))
    })
    for (const [key, name, color] of series) {
      const button = document.createElement("button")
      const active = !this.hiddenSeries.has(key)
      button.type = "button"
      button.className = "rounded border px-2 py-1 text-sm font-semibold tabular-nums aria-pressed:false:line-through"
      button.style.color = color
      button.setAttribute("aria-pressed", active)
      button.setAttribute("aria-label", name)
      button.onclick = () => {
        if (active) this.hiddenSeries.add(key)
        else this.hiddenSeries.delete(key)
        this.draw()
        this.plotsTarget.querySelector(`[aria-label="${name}"][type="button"]`).focus({ preventScroll: true })
      }
      legend.append(button)
      this.updaters.push(row => { button.textContent = name + " " + (row[key] == null ? "—" : row[key] + unit) })
      if (!active) continue

      let path = ""
      this.rows.forEach((row, i) => {
        if (row[key] == null) return
        const start = this.rows[i-1]?.[key] == null
        path += (start ? "M" : "L") + x(i) + " " + y(row[key])
        if (start && this.rows[i+1]?.[key] == null) graph.append(svgNode("circle", { cx: x(i), cy: y(row[key]), r: 3, fill: color }))
      })
      const dot = svgNode("circle", { r: 4, fill: color, stroke: "white" })
      graph.append(svgNode("path", { d: path, stroke: color, "stroke-width": 2, fill: "none" }), dot)
      this.updaters.push((row, i) => {
        dot.setAttribute("visibility", row[key] == null ? "hidden" : "visible")
        dot.setAttribute("cx", x(i))
        dot.setAttribute("cy", y(row[key] ?? low))
      })
    }
    graph.onpointermove = graph.onpointerdown = event => {
      const px = event.clientX - graph.getBoundingClientRect().left
      this.sliderTarget.value = Math.round((px - 43) / (right - 43) * (this.rows.length - 1))
      this.inspectHour()
    }
  }
}

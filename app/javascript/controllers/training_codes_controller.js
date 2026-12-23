import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["select", "picker", "tags", "query", "results", "menu"]

  connect() {
    this.selectTarget.hidden = true
    this.selectTarget.style.display = "none"
    this.pickerTarget.hidden = false
    this.render()
  }

  reset() {
    this.queryTarget.value = ""
    this.menuTarget.open = false
    this.render()
  }

  focus() {
    if (this.menuTarget.open) this.queryTarget.focus()
  }

  close(event) {
    event?.preventDefault()
    this.menuTarget.open = false
    this.menuTarget.querySelector("summary").focus()
  }

  choose(event) {
    event.preventDefault()
    this.resultsTarget.querySelector("button")?.click()
  }

  render() {
    this.tagsTarget.replaceChildren()
    for (const option of this.selectTarget.selectedOptions) {
      const tag = document.createElement("button")
      tag.type = "button"
      tag.className = "rounded-full bg-cap px-3 py-1 text-sm text-white"
      tag.textContent = option.label.split(" · ").slice(0, 2).join(" · ") + " ×"
      tag.setAttribute("aria-label", "Remove " + option.value)
      tag.onclick = () => {
        option.selected = false
        this.render()
        this.menuTarget.querySelector("summary").focus()
      }
      this.tagsTarget.append(tag)
    }
    this.filter()
  }

  filter() {
    const query = this.queryTarget.value.trim().toLowerCase()
    this.resultsTarget.replaceChildren()
    for (const group of this.selectTarget.children) {
      const choices = Array.from(group.children).filter(option =>
        !option.selected && (group.label + " " + option.label).toLowerCase().includes(query))
      if (!choices.length) continue

      const heading = document.createElement("strong")
      heading.textContent = group.label
      this.resultsTarget.append(heading)
      for (const option of choices) {
        const button = document.createElement("button")
        button.type = "button"
        button.className = "block w-full p-2 text-left text-sm hover:underline"
        button.textContent = option.label
        button.onclick = () => {
          option.selected = true
          this.queryTarget.value = ""
          this.render()
          this.close()
        }
        this.resultsTarget.append(button)
      }
    }
    if (!this.resultsTarget.childElementCount) this.resultsTarget.textContent = "No matching codes"
  }
}

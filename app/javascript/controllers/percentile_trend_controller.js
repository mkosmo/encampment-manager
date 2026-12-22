import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["bucket", "slider", "readout"]

  connect() {
    this.select()
  }

  inspect(event) {
    this.sliderTarget.value = this.bucketTargets.indexOf(event.currentTarget)
    this.select()
  }

  select() {
    this.current?.setAttribute("fill-opacity", "0")
    this.current = this.bucketTargets[this.sliderTarget.valueAsNumber]
    this.current.setAttribute("fill-opacity", "0.08")
    this.readoutTarget.textContent = this.current.dataset.label
    this.sliderTarget.setAttribute("aria-valuetext", this.current.dataset.label)
  }
}

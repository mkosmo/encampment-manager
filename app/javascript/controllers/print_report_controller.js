import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  async connect() {
    const url = new URL(window.location.href)
    if (url.searchParams.get("print") !== "1") return

    url.searchParams.delete("print")
    history.replaceState(history.state, "", url)
    await this.print()
  }

  async print() {
    await document.fonts.ready
    if (this.element.isConnected) window.print()
  }
}

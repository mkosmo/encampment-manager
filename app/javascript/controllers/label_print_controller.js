import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  open(event) {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return

    // Script-created tabs can close themselves. Keep the normal link as a fallback.
    const tab = window.open("about:blank", "_blank")
    if (!tab) return

    tab.opener = null
    tab.location.replace(event.currentTarget.href)
    event.preventDefault()
  }
}

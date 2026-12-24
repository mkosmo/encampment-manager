import { Controller } from "@hotwired/stimulus"

const formats = ["Code39", "Code93", "Code128", "DataMatrix", "QRCode"]
let reader

// Load the reader only after the operator chooses to scan. Keep both assets local.
async function decoder() {
  if (!reader) {
    reader = import("/vendor/zxing-wasm-3.1.9/reader.js").then(async ({ default: zxing }) => {
      const response = await fetch("/vendor/zxing-wasm-3.1.9/zxing_reader.wasm")
      if (!response.ok) throw new Error("Reader unavailable")
      await zxing.prepareZXingModule({ overrides: { wasmBinary: await response.arrayBuffer() }, fireImmediately: true })
      return zxing
    }).catch(error => {
      reader = null
      throw error
    })
  }
  return reader
}

export default class extends Controller {
  static values = { field: String }
  static targets = ["dialog", "video", "preview", "canvas", "file", "message"]

  connect() {
    this.form = this.element.closest("form")
    this.video = this.videoTarget
    this.dialog = this.dialogTarget
    this.preview = this.previewTarget
    this.canvas = this.canvasTarget
    this.canvas.width = 0
    this.canvasContext = this.canvas.getContext("2d", { willReadFrequently: true })
  }

  disconnect() {
    this.stop()
  }

  async start() {
    this.dialog.showModal()
    if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia) {
      this.messageTarget.textContent = "Live scanning needs HTTPS and a camera-enabled browser. Scan a photo or type the CAPID."
      return
    }
    const session = this.session = {}
    this.messageTarget.textContent = "Allow camera access to scan a CAPID."
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        audio: false, video: { facingMode: { ideal: "environment" }, width: { ideal: 1280 }, height: { ideal: 720 } }
      })
      if (this.session !== session) {
        stream.getTracks().forEach(track => track.stop())
        return
      }
      this.preview.hidden = false
      this.video.muted = true
      this.video.playsInline = true
      this.video.srcObject = stream
      await this.video.play()
    } catch (error) {
      if (this.session !== session) return
      this.release()
      this.messageTarget.textContent = error.name === "NotAllowedError"
        ? "Camera access denied. Allow camera access in browser settings, scan a photo or type the CAPID."
        : "Camera unavailable. Scan a photo or type the CAPID."
      return
    }

    if (this.session !== session) return
    this.messageTarget.textContent = "Fit one barcode in view and hold steady."
    this.paintPreview(session)
    this.scan(session)
  }

  // Safari can decode camera frames while leaving the inline video blank.
  // Display the same pixels we scan, independently of the slower decoder.
  paintPreview(session, now = performance.now()) {
    if (this.session !== session) return
    if (now >= (session.nextFrame || 0) && this.video.readyState >= 2 && this.video.videoWidth && this.video.videoHeight) {
      session.nextFrame = now + 1000 / 30
      this.drawFrame(this.video)
    }
    this.frame = requestAnimationFrame(time => this.paintPreview(session, time))
  }

  async scan(session) {
    try {
      if (this.canvas.width && this.canvas.height) await this.read(session)
      if (this.session === session) this.timer = setTimeout(() => this.scan(session), 200)
    } catch {
      if (this.session !== session) return
      this.release()
      this.messageTarget.textContent = "Could not start the barcode reader. Type the CAPID or try again."
    }
  }

  drawFrame(source) {
    const width = source.videoWidth || source.naturalWidth
    const height = source.videoHeight || source.naturalHeight
    const scale = Math.min(1, 1600 / Math.max(width, height))
    const targetWidth = Math.round(width * scale)
    const targetHeight = Math.round(height * scale)
    if (this.canvas.width !== targetWidth) this.canvas.width = targetWidth
    if (this.canvas.height !== targetHeight) this.canvas.height = targetHeight
    this.canvasContext.drawImage(source, 0, 0, this.canvas.width, this.canvas.height)
  }

  async read(session) {
    const zxing = await decoder()
    if (session !== this.session) return
    const pixels = this.canvasContext.getImageData(0, 0, this.canvas.width, this.canvas.height)
    const results = await zxing.readBarcodes(pixels, { formats, maxNumberOfSymbols: 2 })
    if (session !== this.session) return
    if (results.length === 0 && !this.preview.hidden) return
    const code = results[0]?.text.trim()
    if (results.length !== 1 || !/^[0-9]+$/.test(code)) {
      this.messageTarget.textContent = "Show one clear barcode containing only a numeric CAPID."
      return
    }

    this.stop()
    if (this.hasFieldValue) {
      const field = document.getElementById(this.fieldValue)
      field.focus()
      field.value = code
      field.dispatchEvent(new Event("input", { bubbles: true }))
      this.dispatch("scan", { target: field })
      return
    }
    this.form.elements.scan_code.value = code
    // A lookup is read-only. A presence check needs an explicit operator action.
    if (this.form.elements.check_id) {
      this.form.querySelector("[type=submit]").focus()
    } else {
      this.form.requestSubmit()
    }
  }

  photo() {
    this.release()
    this.choosingPhoto = true
    this.fileTarget.click()
  }

  cancelPhoto() {
    this.choosingPhoto = false
    this.messageTarget.textContent = "Choose a barcode photo or type the CAPID."
  }

  async readPhoto() {
    this.choosingPhoto = false
    const file = this.fileTarget.files[0]
    if (!file || !this.dialog.open) return
    this.fileTarget.value = ""
    const session = this.session = {}
    const image = new Image()
    image.src = URL.createObjectURL(file)
    this.messageTarget.textContent = "Reading photo…"
    try {
      await image.decode()
      if (this.session !== session) return
      this.drawFrame(image)
      await this.read(session)
    } catch {
      if (session === this.session) this.messageTarget.textContent = "Could not read this photo. Try another photo or type the CAPID."
    } finally {
      URL.revokeObjectURL(image.src)
    }
  }

  visibility() {
    if (document.hidden && !this.choosingPhoto) this.stop()
  }

  manual() {
    this.stop()
    const field = this.hasFieldValue ? document.getElementById(this.fieldValue) : this.form.elements.scan_code
    field.focus()
  }

  release() {
    this.session = null
    clearTimeout(this.timer)
    this.video.srcObject?.getTracks().forEach(track => track.stop())
    this.video.srcObject = null
    cancelAnimationFrame(this.frame)
    this.preview.hidden = true
    this.canvas.width = 0
  }

  stop() {
    this.release()
    this.choosingPhoto = false
    if (this.dialog.open) this.dialog.close()
  }
}

// Shared by the event editor, calibration page and both printed labels.
window.renderLabelBarcode = function(canvas, settings) {
  const format = settings.barcode_type
  const matrix = format === "datamatrix"
  const qr = format === "qrcode"
  const options = { text: canvas.dataset.capid, scale: 6, backgroundcolor: "FFFFFF" }
  if (format === "code93") options.includecheck = true
  if (matrix && settings.matrix_version !== "auto") options.version = settings.matrix_version
  if (qr) {
    options.eclevel = settings.qr_level
    options.fixedeclevel = true
  }

  LabelBarcodes[format](canvas, options)
  const width = matrix || qr ? settings.square_mm : settings.bar_width_mm
  const height = matrix || qr ? settings.square_mm : settings.bar_height_mm
  // At scale 6 bwip-js renders each module at 12 pixels. Reserve clear
  // space outside the symbol so the selected dimensions refer to the ink.
  const moduleMM = width * 2 * options.scale / canvas.width
  const quiet = moduleMM * (qr ? 4 : matrix ? 1 : 10)
  Object.assign(canvas.style, {
    width: width + "mm", height: height + "mm", flexShrink: "0",
    imageRendering: "pixelated", marginInline: quiet + "mm",
    marginBlock: (matrix || qr ? quiet : 1) + "mm"
  })
}
window.dispatchEvent(new Event("barcode-ready"))

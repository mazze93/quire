import AppKit

// Draw in a 1024-point coordinate system. All variants use the same paths.
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let width = size * scale
    let image = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)!
    let factor = Double(width) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
    let cover = NSBezierPath(
      roundedRect: NSRect(x: 98, y: 98, width: 828, height: 828), xRadius: 189, yRadius: 189)
    let pine = NSColor(srgbRed: 0.07, green: 0.19, blue: 0.17, alpha: 1)
    let jade = NSColor(srgbRed: 0.16, green: 0.32, blue: 0.29, alpha: 1)
    NSGradient(starting: pine, ending: jade)!.draw(in: cover, angle: 75)
    let gold = NSColor(srgbRed: 0.96, green: 0.65, blue: 0.32, alpha: 1)
    gold.setFill()
    let ribbon = NSBezierPath()
    ribbon.move(to: NSPoint(x: 657, y: 926))
    for (x, y) in [(756, 926), (756, 728), (706, 766), (657, 728)] {
      ribbon.line(to: NSPoint(x: x, y: y))
    }
    ribbon.close()
    ribbon.fill()
    let ring = NSBezierPath(ovalIn: NSRect(x: 251, y: 263, width: 503, height: 509))
    ring.appendOval(in: NSRect(x: 345, y: 304, width: 315, height: 427))
    ring.windingRule = .evenOdd
    NSColor(srgbRed: 1, green: 0.963, blue: 0.86, alpha: 1).setFill()
    ring.fill()
    let stroke = NSBezierPath()
    stroke.move(to: NSPoint(x: 390, y: 388))
    stroke.curve(
      to: NSPoint(x: 802, y: 251), controlPoint1: NSPoint(x: 510, y: 541),
      controlPoint2: NSPoint(x: 655, y: 166))
    stroke.curve(
      to: NSPoint(x: 390, y: 388), controlPoint1: NSPoint(x: 639, y: 90),
      controlPoint2: NSPoint(x: 494, y: 462))
    gold.setFill()
    stroke.fill()
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 1 ? "" : "@2x"
    try image.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: ".build/Quire.iconset/icon_\(size)x\(size)\(suffix).png"))
  }
}

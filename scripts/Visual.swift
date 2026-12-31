import AppKit
import SwiftUI

@main @MainActor struct Visual {
  static func main() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    app.appearance = NSAppearance(named: .aqua)
    let source = try String(contentsOfFile: "Examples/ClassClosure/report.md", encoding: .utf8)
    let suite = UserDefaults(suiteName: "Quire.VisualFixtures")!
    for (width, height, theme) in [(1080, 700, 0), (760, 540, 0), (1080, 700, 1)] {
      suite.set(try JSONEncoder().encode(Palette.styles[theme]), forKey: "design")
      app.appearance = NSAppearance(named: theme == 0 ? .aqua : .darkAqua)
      var draft = Draft()
      draft.parts = Research.sections(source)
      #if VISUAL_TABLES
        let proof = CommandLine.arguments.contains("--tables")
        let measurements = draft.parts.firstIndex { $0.hasPrefix("# Measurements") }!
        let desk = Desk(
          draft: .constant(draft), initialSection: proof ? measurements : nil,
          tablesVisible: proof)
      #else
        let desk = Desk(draft: .constant(draft))
      #endif
      var content = AnyView(desk)
      #if VISUAL_TABLES
        if CommandLine.arguments.contains("--history") {
          content = AnyView(
            HistoryInspector(
              source: source, document: nil, p: Palette.styles[theme],
              compare: { _ in }, example: true, cursor: 3, skip: 2, reveal: width > 760))
        }
      #endif
      let host = NSHostingView(
        rootView: content.defaultAppStorage(suite).transaction {
          $0.animation = nil
        })
      let rect = NSRect(x: 0, y: 0, width: width, height: height)
      let window = NSWindow(
        contentRect: rect, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.contentView = host
      window.setFrame(rect, display: true)
      window.setFrameOrigin(NSPoint(x: -6000, y: -6000))
      window.orderBack(nil)
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.45))
      host.layoutSubtreeIfNeeded()
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
      host.cacheDisplay(in: host.bounds, to: bitmap)
      if width > 760, !CommandLine.arguments.contains("--history"), sidebarColors(bitmap) < 8 {
        print("INCONCLUSIVE the sidebar is blank, so this Mac cannot draw the window offscreen")
        exit(3)
      }
      let suffix = theme == 0 ? "" : "-dark"
      let file = URL(fileURLWithPath: CommandLine.arguments[1] + "-\(width)\(suffix).png")
      try bitmap.representation(using: .png, properties: [:])!.write(to: file)
      print(file.lastPathComponent, host.bounds)
      window.orderOut(nil)
    }
  }

  /// Two equal renders can both be blank. The chapter list always holds text, so it has many colors.
  static func sidebarColors(_ bitmap: NSBitmapImageRep) -> Int {
    var seen = Set<[Int]>()
    for x in stride(from: 20, to: 230, by: 1) {
      for y in stride(from: 110, to: 480, by: 3) {
        var pixel = [Int](repeating: 0, count: 4)
        bitmap.getPixel(&pixel, atX: x, y: y)
        seen.insert(pixel)
      }
    }
    return seen.count
  }
}

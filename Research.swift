import CoreText
import CryptoKit
import Foundation
import PDFKit
import SwiftUI

enum Research {
  static func join(_ parts: [String]) -> String {
    var output = ""
    for part in parts where !part.isEmpty {
      if let last = output.last, !last.isNewline { output += "\n\n" }
      output += part
    }
    return output
  }

  static func fenceBoundary(_ line: String, _ fence: inout String) -> Bool {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    if !fence.isEmpty {
      if trimmed.hasPrefix(fence) && trimmed.allSatisfy({ $0 == fence.first }) {
        fence = ""
        return true
      }
    } else if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
      fence = String(trimmed.prefix(while: { $0 == trimmed.first }))
      return true
    }
    return false
  }

  static func headingLevel(_ line: String) -> Int? {
    let marks = line.prefix(while: { $0 == "#" })
    guard (1...6).contains(marks.count), line.dropFirst(marks.count).first == " " else {
      return nil
    }
    return marks.count
  }

  struct Heading: Equatable {
    let title: String
    let range: Range<String.Index>
  }
  /// Second-level headings outside fenced code, for navigation inside a chapter.
  static func subsections(_ part: String) -> [Heading] {
    var fence = ""
    return part.split(whereSeparator: \.isNewline).compactMap { line in
      guard !fenceBoundary(String(line), &fence), fence.isEmpty,
        headingLevel(String(line)) == 2
      else { return nil }
      return Heading(
        title: line.dropFirst(3).trimmingCharacters(in: .whitespaces),
        range: line.startIndex..<line.endIndex)
    }
  }

  static func sections(_ source: String) -> [String] {
    var result = [String]()
    var current = ""
    var fence = ""
    var metadata = source.hasPrefix("---\n") || source.hasPrefix("---\r\n")
    for line in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .enumerated()
    {
      let s = String(line.element)
      if metadata {
        if line.offset > 0 && s == "---" { metadata = false }
      } else {
        if !fenceBoundary(s, &fence) && fence.isEmpty && s.hasPrefix("# ") && !current.isEmpty {
          result.append(current)
          current = ""
        }
      }
      current += s
      if let newline = line.element.endIndex < source.endIndex ? source[line.element.endIndex] : nil
      {
        current.append(newline)
      }
    }
    result.append(current)
    return result
  }

  struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
  }

  static func rows(_ input: String, separator: Character) throws -> [[String]] {
    var result = [[String]]()
    var row = [String]()
    var field = ""
    var quoted = false
    var closed = false
    var chars = input.drop(while: { $0 == "\u{feff}" })[...]
    while let c = chars.popFirst() {
      if quoted {
        if c == "\"" {
          if chars.first == "\"" {
            chars.removeFirst()
            field.append(c)
          } else {
            quoted = false
            closed = true
          }
        } else {
          field.append(c)
        }
      } else if c == separator || c.isNewline {
        row.append(field)
        field = ""
        closed = false
        if c.isNewline {
          result.append(row)
          row = []
        }
      } else if c == "\"" && field.isEmpty && !closed {
        quoted = true
      } else if closed || c == "\"" {
        throw Problem("Unexpected character in quoted field.")
      } else {
        field.append(c)
      }
    }
    if quoted { throw Problem("Unclosed quote in data.") }
    if !row.isEmpty || !field.isEmpty || closed { result.append(row + [field]) }
    guard let first = result.first, !first.isEmpty, result.allSatisfy({ $0.count == first.count })
    else {
      throw Problem("Expected a header and rows of equal width.")
    }
    return result
  }

  /// Characters stored as numeric entities. The ampersand is last so each is decoded once.
  static let special = "\\|`*_[]<>!~=&"
  static func unescape(_ value: String) -> String {
    special.reduce(value.replacingOccurrences(of: "<br>", with: "\n")) {
      $0.replacingOccurrences(of: "&#\($1.asciiValue!);", with: String($1))
    }
  }

  // Recognize the pipe format emitted by table(). Never rewrite the manuscript.
  static func tableProofs(_ source: String) -> [[[String]]] {
    var fence = ""
    var tables = [[[String]]]()
    var rows = [[String]]()
    func finish() {
      defer { rows.removeAll(keepingCapacity: true) }
      guard rows.count >= 2, rows.allSatisfy({ $0.count == rows[0].count }),
        rows[1].allSatisfy({ $0.wholeMatch(of: #/:?-{3,}:?/#) != nil })
      else { return }
      rows.remove(at: 1)
      tables.append(rows)
    }
    for raw in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
      let line = String(raw).trimmingCharacters(in: .whitespaces)
      guard !fenceBoundary(line, &fence), fence.isEmpty, line.hasPrefix("|"),
        line.hasSuffix("|"), line.count >= 2
      else {
        finish()
        continue
      }
      rows.append(
        line.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false)
          .map { cell in
            unescape(cell.trimmingCharacters(in: .whitespaces))
          })
    }
    finish()
    return tables
  }

  static func table(_ rows: [[String]]) -> String {
    guard let first = rows.first else { return "" }
    var lines = rows.map { row in
      "| "
        + row.map { cell in
          cell.map { c in
            if c.isNewline { return "<br>" }
            if "\\|`*_[]<>!~&".contains(c) { return "&#\(c.asciiValue!);" }
            return String(c)
          }.joined()
        }.joined(separator: " | ") + " |"
    }
    lines.insert(
      "| " + Array(repeating: "---", count: first.count).joined(separator: " | ") + " |", at: 1)
    return lines.joined(separator: "\n")
  }

  static func contents(_ url: URL) throws -> Data {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard info.isRegularFile == true, let size = info.fileSize, size <= 16_777_216 else {
      throw Problem("Select a regular file up to 16 MB.")
    }
    return try Data(contentsOf: url)
  }

  static func evidence(_ url: URL) throws -> String {
    let data = try contents(url)
    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    var output = table([
      ["Source", "Bytes", "SHA-256"], [url.lastPathComponent, String(data.count), hash],
    ])
    let ext = url.pathExtension.lowercased()
    if ["csv", "tsv"].contains(ext) {
      guard data.count <= 250000, let text = String(data: data, encoding: .utf8) else {
        throw Problem("Tables require UTF-8 and at most 250 KB.")
      }
      output += "\n\n" + table(try rows(text, separator: ext == "csv" ? "," : "\t"))
    }
    return output
  }
}

struct Palette: Codable, Hashable {
  var paper: String, ink: String, accent: String, font: String, size: Double, leading: Double,
    css: String = ""
  static let styles = [
    Palette(
      paper: "FAF7EF", ink: "292D29", accent: "9B472C", font: "Georgia", size: 18, leading: 7),
    Palette(paper: "101319", ink: "F0ECE4", accent: "7CD3C3", font: "Menlo", size: 16, leading: 6),
    Palette(
      paper: "FFFFFF", ink: "18253B", accent: "315DB6", font: "Helvetica Neue", size: 17, leading: 8
    ),
  ]
  func color(_ value: String) -> Color {
    let n = Int(value.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
    return Color(
      red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255,
      blue: Double(n & 255) / 255)
  }
  var darkPaper: Bool {
    let rgb = Int(paper.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
    let red = (rgb >> 16) & 255
    let green = (rgb >> 8) & 255
    let blue = rgb & 255
    return red * 299 + green * 587 + blue * 114 < 128000
  }
  var paperColor: Color { color(paper) }
  var inkColor: Color { color(ink) }
  var tint: Color { color(accent) }
}
func render(_ source: String, _ p: Palette) -> String {
  func escape(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
  }
  func inline(_ s: String) -> String {
    escape(s)
      .replacingOccurrences(
        of: #"\[\^([a-zA-Z0-9-]+)\]"#, with: "<sup><a href='#note-$1'>$1</a></sup>",
        options: .regularExpression
      )
      .replacingOccurrences(
        of: #"\*\*(.+?)\*\*"#, with: "<strong>$1</strong>", options: .regularExpression
      )
      .replacingOccurrences(of: #"\*([^*]+)\*"#, with: "<em>$1</em>", options: .regularExpression)
      .replacingOccurrences(of: "`([^`]+)`", with: "<code>$1</code>", options: .regularExpression)
      .replacingOccurrences(
        of: #"\[([^\]]+)\]\((https?://[^)]+)\)"#, with: "<u>$1</u> <small>$2</small>",
        options: .regularExpression
      )
      .replacingOccurrences(of: "&amp;#([0-9]+);", with: "&#$1;", options: .regularExpression)
      .replacingOccurrences(of: "&lt;br&gt;", with: "<br>")
  }
  let style = """
    body{background:#\(p.paper);color:#\(p.ink);font:\(p.size)px '\(p.font)',serif;line-height:\(p.size+p.leading)px;max-width:740px;margin:auto;padding:6%;overflow-wrap:anywhere}
    h1,h2,h3{line-height:1.2;break-after:avoid} h1{margin-top:2em;border-top:2px solid;padding-top:1em} h2,small,u,b,h1{color:#\(p.accent)}
    a{color:inherit}nav{break-before:page}nav li{margin-bottom:.6em}nav a{text-decoration:none}
    table{width:100%;border-collapse:collapse;font:0.8em system-ui;table-layout:fixed} td,th{border-bottom:1px solid;padding:7px;text-align:left;vertical-align:top} tr{break-inside:avoid}
    pre,aside{white-space:pre-wrap;border-left:3px solid #\(p.accent);padding:1em;background:color-mix(in srgb,currentColor 6%, transparent);font-size:0.86em}
    @media print{h1{break-before:page}h1:first-child{break-before:auto}body{padding:0;font-size:11pt;line-height:1.45;-webkit-print-color-adjust:exact}}
    \(p.css)
    """
  var html = """
    <!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"><style>\(style.replacingOccurrences(of:"<",with:""))</style><body>
    """
  let chapters = Research.sections(source).filter { $0.hasPrefix("# ") }
  var chapter = 0
  var block = ""
  var fence = ""
  var table = false
  var meta = false
  var footnotes = [(String, String)]()
  func contents() -> String {
    let links = chapters.enumerated().map { index, part in
      "<li><a href='#ch-\(index)'>"
        + escape(String(part.dropFirst(2).prefix(while: { !$0.isNewline }))) + "</a></li>"
    }.joined()
    return "<nav id='contents'><h2>Contents</h2><ol>" + links + "</ol></nav>"
  }
  let hasMetadata = source.hasPrefix("---\n") || source.hasPrefix("---\r\n")
  if !hasMetadata && chapters.count > 1 { html += contents() }
  for (i, raw) in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    .enumerated()
  {
    let line = String(raw)
    if i == 0 && line == "---" {
      meta = true
      continue
    }
    if meta {
      if line == "---" {
        meta = false
        html += contents()
      }
      if line.hasPrefix("subtitle: ") {
        html +=
          "<p>"
          + escape(
            String(line.dropFirst(10)).trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
          + "</p>"
      }
      if line.hasPrefix("title: ") {
        html +=
          "<h1>"
          + escape(
            String(line.dropFirst(7)).trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
          + "</h1>"
      }
      continue
    }
    if line.hasPrefix("|") && block.isEmpty {
      let tag = table ? "td" : "th"
      if !table {
        html += "<table>"
        table = true
      }
      if line.allSatisfy({ "| :-".contains($0) }) { continue }
      html +=
        "<tr>"
        + line.dropFirst().dropLast(line.hasSuffix("|") ? 1 : 0).split(
          separator: "|", omittingEmptySubsequences: false
        ).map { "<\(tag)>" + inline(String($0)) + "</\(tag)>" }.joined() + "</tr>"
      continue
    }
    if table {
      html += "</table>"
      table = false
    }
    if Research.fenceBoundary(line, &fence) {
      if block.isEmpty {
        block = ["```meta", "```recommendation"].contains(line) ? "aside" : "pre"
        html += "<\(block)>"
      } else {
        html += "</\(block)>"
        block = ""
      }
    } else if !block.isEmpty {
      html += escape(line) + "\n"
    } else if let level = (1...6).first(where: {
      line.hasPrefix(String(repeating: "#", count: $0) + " ")
    }) {
      var anchor = ""
      if level == 1 {
        anchor = " id='ch-\(chapter)'"
        chapter += 1
      }
      html += "<h\(level)\(anchor)>" + inline(String(line.dropFirst(level + 1))) + "</h\(level)>"
    } else if line.hasPrefix("[^"), let split = line.range(of: "]: ") {
      let label = String(line.dropFirst(2).prefix(while: { $0 != "]" }))
      if !label.isEmpty && label.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) {
        footnotes.append((label, String(line[split.upperBound...])))
      } else {
        html += "<p>" + inline(line) + "</p>"
      }
    } else if line.hasPrefix("- ") {
      html += "<div>• " + inline(String(line.dropFirst(2))) + "</div>"
    } else if !line.isEmpty {
      html += "<p>" + inline(line) + "</p>"
    }
  }
  if table { html += "</table>" }
  if !block.isEmpty { html += "</\(block)>" }
  if !footnotes.isEmpty {
    html += "<hr><h2>Notes</h2>"
    for (label, note) in footnotes {
      html += "<p id='note-\(label)'><b>\(label)</b> · " + inline(note) + "</p>"
    }
  }
  return html + "</body>"
}

extension Palette {
  // Apply only attributes. Replacing the characters severs the editor's selection anchors.
  func restyle(
    _ value: inout AttributedString, selection: inout AttributedTextSelection, sourceMode: Bool
  ) {
    let raw = String(value.characters)
    let target = sourceMode ? AttributedString(raw) : manuscript(raw)
    guard target != value else { return }
    value.transform(updating: &selection) { buffer in
      for run in target.runs {
        guard let span = Range(run.range, in: raw),
          let range = Range(span, in: buffer)
        else { continue }
        buffer[range].setAttributes(run.attributes)
      }
    }
  }

  /// One set of heading sizes for the Mac and iOS editors.
  static func headingScale(_ level: Int) -> Double { level == 1 ? 1.85 : 1.25 }
  static let codeScale = 0.85
  static let markerScale = 0.8

  func manuscript(_ source: String) -> AttributedString {
    var result = AttributedString()
    var fence = ""
    for line in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
      let value = String(line)
      var run = AttributedString(value)
      run.font = .custom(font, size: size)
      run.foregroundColor = inkColor
      if Research.fenceBoundary(value, &fence) || !fence.isEmpty || value.hasPrefix("|") {
        run.font = .system(size: size * Self.codeScale, design: .monospaced)
        run.backgroundColor = tint.opacity(0.08)
      } else if let level = Research.headingLevel(value) {
        run.font = .custom(font, size: size * Self.headingScale(level))
        let marker = run.startIndex..<run.index(run.startIndex, offsetByCharacters: level)
        run[marker].font = .system(size: size * Self.markerScale, design: .monospaced)
        run[marker].foregroundColor = tint
      } else if value.hasPrefix("[^") || value.hasPrefix("> ") {
        run.font = .custom(font, size: size * 0.95).italic()
        run.foregroundColor = tint
      } else {
        for match in value.matches(of: #/\*\*[^*]+\*\*/#) {
          if let range = Range(match.range, in: run) {
            run[range].font = .custom(font, size: size).bold()
          }
        }
      }
      result.append(run)
      if line.endIndex < source.endIndex {
        result.append(AttributedString(String(source[line.endIndex])))
      }
    }
    return result
  }
}

extension Research {
  static func fingerprint(_ url: URL) throws -> String {
    SHA256.hash(data: try contents(url)).map { String(format: "%02x", $0) }.joined()
  }
  static func receipts(_ text: String) -> [String] {
    var fence = ""
    var hashes = [String]()
    for line in text.split(whereSeparator: \.isNewline) {
      if fenceBoundary(String(line), &fence) || !fence.isEmpty { continue }
      if line.hasPrefix("| ") || line.hasPrefix("[^source-") {
        let found = line.matches(of: #/\b[a-f0-9]{64}\b/#).map { String($0.output) }
        // A cited row may quote a digest. The receipt is the last one on the line.
        hashes += line.hasPrefix("[^source-") ? Array(found.suffix(1)) : found
      }
    }
    return hashes
  }
}

enum Press {
  static func pdf(_ manuscript: String, theme: Palette) throws -> Data {
    let parts = Research.sections(manuscript)
    let chapters = parts.filter { $0.hasPrefix("# ") }
    let settings =
      parts.first?.hasPrefix("---\n") == true || parts.first?.hasPrefix("---\r\n") == true
    func field(_ name: String) -> String? {
      guard settings else { return nil }
      return parts[0].split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix(name + ": ") })
        .map {
          String($0.dropFirst(name.count + 2)).trimmingCharacters(
            in: CharacterSet(charactersIn: "\""))
        }
    }
    let title = field("title") ?? "Quire"
    let buffer = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let sink = CGDataConsumer(data: buffer),
      let context = CGContext(consumer: sink, mediaBox: &box, nil)
    else {
      throw Research.Problem("Could not initialize PDF")
    }
    func color(_ hex: String) -> CGColor {
      let value = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
      return CGColor(
        red: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255,
        blue: CGFloat(value & 255) / 255, alpha: 1)
    }
    func string(_ value: String, _ size: CGFloat, _ accent: Bool = false, _ font: String? = nil)
      -> NSAttributedString
    {
      NSAttributedString(
        string: value,
        attributes: [
          NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(
            (font ?? theme.font) as CFString, size, nil),
          NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(
            accent ? theme.accent : theme.ink),
        ])
    }
    enum Block {
      /// Marks are subsection headings and their positions in the text.
      case text(NSAttributedString, marks: [(String, Int)])
      case table([[String]])
    }
    let margin: CGFloat = 54
    let measure: CGFloat = 504
    let top: CGFloat = 724
    let bottom: CGFloat = 64
    var page = 0
    var outline = [(name: String, page: Int, children: [(String, Int)])]()
    func draw(_ text: NSAttributedString, _ x: CGFloat, _ y: CGFloat) {
      context.textPosition = CGPoint(x: x, y: y)
      CTLineDraw(CTLineCreateWithAttributedString(text), context)
    }
    func paginate(_ heading: String, _ blocks: [Block]) throws {
      outline.append((heading, page, []))
      var y = top
      func begin() throws {
        guard page < 256 else { throw Research.Problem("Export exceeded 256 pages.") }
        context.beginPDFPage(nil)
        context.setFillColor(color(theme.paper))
        context.fill(box)
        context.textMatrix = .identity
        draw(string(String(title.prefix(42)).uppercased(), 9, true, "Helvetica-Bold"), margin, 747)
        draw(string("QUIRE    /    \(page+1)", 9, true, "Helvetica-Bold"), 477, 34)
        y = top
      }
      func turn() throws {
        context.endPDFPage()
        page += 1
        try begin()
      }
      func write(_ text: NSAttributedString, _ marks: [(String, Int)]) throws {
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        var cursor = 0
        while cursor < text.length {
          let path = CGPath(
            rect: CGRect(x: margin, y: bottom, width: measure, height: max(1, y - bottom)),
            transform: nil)
          let frame = CTFramesetterCreateFrame(
            framesetter, CFRange(location: cursor, length: 0), path, nil)
          let count = CTFrameGetVisibleStringRange(frame).length
          guard count > 0 else {
            guard y < top else { throw Research.Problem("Pagination could not advance.") }
            try turn()
            continue
          }
          CTFrameDraw(frame, context)
          for (name, location) in marks where location >= cursor && location < cursor + count {
            outline[outline.count - 1].children.append((name, page))
          }
          let lines = CTFrameGetLines(frame) as! [CTLine]
          var origin = CGPoint.zero
          var descent: CGFloat = 0
          CTFrameGetLineOrigins(frame, CFRange(location: lines.count - 1, length: 1), &origin)
          CTLineGetTypographicBounds(lines[lines.count - 1], nil, &descent, nil)
          y = bottom + origin.y - descent
          cursor += count
          if cursor < text.length { try turn() }
        }
      }
      func table(_ rows: [[String]]) throws {
        let width = measure / CGFloat(rows[0].count)
        let inset: CGFloat = 5
        // Cells narrower than this break words apart. Fall back to one labeled line per cell.
        guard width >= 48 else {
          for row in rows.dropFirst() {
            let line = zip(rows[0], row).map { $0 + ": " + $1 }.joined(separator: "\n")
            try write(string(line + "\n\n", 9), [])
          }
          return
        }
        func layout(_ row: [String], _ header: Bool) -> (cells: [CTFramesetter], height: CGFloat) {
          let cells = row.map {
            CTFramesetterCreateWithAttributedString(
              string($0.isEmpty ? " " : $0, 9, header, header ? "Helvetica-Bold" : "Helvetica"))
          }
          let height = cells.map {
            CTFramesetterSuggestFrameSizeWithConstraints(
              $0, CFRange(), nil,
              CGSize(width: width - inset * 2, height: .greatestFiniteMagnitude), nil
            ).height
          }.max()!
          return (cells, ceil(height) + inset * 2)
        }
        func place(_ row: (cells: [CTFramesetter], height: CGFloat), _ header: Bool) {
          for (i, cell) in row.cells.enumerated() {
            let rect = CGRect(
              x: margin + CGFloat(i) * width + inset, y: y - row.height,
              width: width - inset * 2, height: row.height - inset)
            CTFrameDraw(
              CTFramesetterCreateFrame(cell, CFRange(), CGPath(rect: rect, transform: nil), nil),
              context)
          }
          y -= row.height
          context.setStrokeColor(color(header ? theme.accent : theme.ink))
          context.setLineWidth(header ? 1 : 0.3)
          context.strokeLineSegments(between: [
            CGPoint(x: margin, y: y), CGPoint(x: margin + measure, y: y),
          ])
        }
        let header = layout(rows[0], true)
        let body = rows.dropFirst().map { layout($0, false) }
        guard ([header] + body).allSatisfy({ $0.height + header.height <= top - bottom }) else {
          throw Research.Problem("A table row is taller than a page. Shorten it before exporting.")
        }
        y -= 6
        // Keep the header with its first row and repeat it on every page.
        if y - header.height - (body.first?.height ?? 0) < bottom { try turn() }
        place(header, true)
        for row in body {
          if y - row.height < bottom {
            try turn()
            place(header, true)
          }
          place(row, false)
        }
        y -= 10
      }
      try begin()
      for block in blocks {
        switch block {
        case .text(let text, let marks): try write(text, marks)
        case .table(let rows): try table(rows)
        }
      }
      context.endPDFPage()
      page += 1
    }
    let cover = NSMutableAttributedString(
      attributedString: string("\n\n\n\n" + title + "\n\n", 36, true))
    cover.append(
      string(
        (field("subtitle") ?? "Research notebook") + "\n\n" + (field("author") ?? "") + "\n"
          + (field("date") ?? ""), 16))
    try paginate(title, [.text(cover, marks: [])])
    if !chapters.isEmpty {
      let toc = NSMutableAttributedString(attributedString: string("Contents\n\n", 28, true))
      for (i, chapter) in chapters.enumerated() {
        toc.append(string(String(format: "%02d    ", i + 1), 12, true, "Menlo"))
        toc.append(
          string(String(chapter.dropFirst(2).prefix(while: { !$0.isNewline })) + "\n\n", 15))
      }
      try paginate("Contents", [.text(toc, marks: [])])
    }
    for (i, part) in parts.enumerated() {
      var body = part
      if settings && i == 0 {
        let lines = part.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        if let end = lines.dropFirst().firstIndex(of: "---") {
          body = lines.dropFirst(end + 1).joined(separator: "\n")
        }
      }
      if body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
      var blocks = [Block]()
      var chapter = NSMutableAttributedString(string: "")
      var marks = [(String, Int)]()
      var pipes = [String]()
      func flushText() {
        if chapter.length > 0 { blocks.append(.text(chapter, marks: marks)) }
        chapter = NSMutableAttributedString(string: "")
        marks = []
      }
      // Lines that only look like a table keep their source form.
      func flushTable() {
        guard !pipes.isEmpty else { return }
        let source = pipes.joined(separator: "\n")
        pipes = []
        if let rows = Research.tableProofs(source).first {
          flushText()
          blocks.append(.table(rows))
        } else {
          chapter.append(string(source + "\n", 9, false, "Menlo"))
        }
      }
      var fence = ""
      for raw in body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
        let line = String(raw)
        let boundary = Research.fenceBoundary(line, &fence)
        if !boundary && fence.isEmpty && line.hasPrefix("|") {
          pipes.append(line)
          continue
        }
        flushTable()
        if boundary { continue }
        if !fence.isEmpty {
          chapter.append(string(line + "\n", 9, false, "Menlo"))
        } else if let level = Research.headingLevel(line) {
          let name = String(line.dropFirst(level + 1))
          if level == 2 { marks.append((name, chapter.length)) }
          chapter.append(string(name + "\n", level == 1 ? 25 : 16, true))
        } else if line.hasPrefix("[^") {
          chapter.append(string(Research.unescape(line) + "\n", 9))
        } else {
          chapter.append(string(line + "\n", theme.size * 0.67))
        }
      }
      flushTable()
      flushText()
      if !blocks.isEmpty {
        try paginate(
          String(body.prefix(while: { !$0.isNewline }).drop(while: { "# ".contains($0) })), blocks)
      }
    }
    func entry(_ name: String, _ number: Int) -> [String: Any] {
      [kCGPDFOutlineTitle as String: name, kCGPDFOutlineDestination as String: number + 1]
    }
    let entries = outline.map { item in
      var value = entry(item.name, item.page)
      if !item.children.isEmpty {
        value[kCGPDFOutlineChildren as String] = item.children.map { entry($0.0, $0.1) }
      }
      return value
    }
    CGPDFContextSetOutline(context, [kCGPDFOutlineChildren as String: entries] as CFDictionary)
    context.closePDF()
    guard let doc = PDFDocument(data: buffer as Data), doc.pageCount == page else {
      throw Research.Problem("PDF validation failed")
    }
    return buffer as Data
  }
}

extension Research {
  /// The draft is a literal suffix. Never rejoin or normalize existing chapters here.
  static func appending(_ suffix: String, to parts: [String]) -> [String] {
    guard !suffix.isEmpty else { return parts }
    var result = parts
    guard let last = result.lastIndex(where: { !$0.isEmpty }) else { return [suffix] }
    result.removeSubrange((last + 1)..<result.count)
    result[last].append(contentsOf: suffix)
    return result
  }
}

extension Research {
  static func firstChapter(_ parts: [String]) -> Int {
    guard parts.count > 1, let first = parts.first,
      first.hasPrefix("---\n") || first.hasPrefix("---\r\n"),
      parts[1].hasPrefix("# ")
    else { return 0 }
    return 1
  }
}

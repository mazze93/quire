import CommonCrypto
import CoreText
import CryptoKit
import Foundation
import JavaScriptCore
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
            var value = cell.trimmingCharacters(in: .whitespaces)
              .replacingOccurrences(of: "<br>", with: "\n")
            // Decode Quire escapes once, with ampersand last.
            for c in "\\|`*_[]<>!~&" {
              value = value.replacingOccurrences(of: "&#\(c.asciiValue!);", with: String(c))
            }
            return value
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

  static func evidence(_ url: URL) throws -> String {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard info.isRegularFile == true, let size = info.fileSize, size <= 16_777_216 else {
      throw Problem("Select a regular file up to 16 MB.")
    }
    let data = try Data(contentsOf: url)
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

  static func checkJS(_ code: String) -> String {
    guard let context = JSGlobalContextCreate(nil) else { return "JavaScript parser unavailable" }
    defer { JSGlobalContextRelease(context) }
    let script = JSStringCreateWithCFString(code as CFString)
    defer { JSStringRelease(script) }
    var error: JSValueRef?
    if JSCheckScriptSyntax(context, script, nil, 1, &error) {
      return "JavaScript syntax accepted • script mode"
    }
    guard let error, let message = JSValueToStringCopy(context, error, nil) else {
      return "Invalid JavaScript"
    }
    defer { JSStringRelease(message) }
    return JSStringCopyCFString(nil, message) as String
  }
}

#if os(macOS)
  enum SwiftService {
    static func inspect(_ code: String) throws -> String {
      let process = Process()
      let input = Pipe()
      let output = Pipe()
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: folder) }
      process.executableURL = URL(fileURLWithPath: "/usr/bin/sourcekit-lsp")
      process.currentDirectoryURL = folder
      process.standardInput = input
      process.standardOutput = output
      process.standardError = FileHandle.nullDevice
      try process.run()
      let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
      DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: timer)
      defer {
        timer.cancel()
        try? input.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
      }
      typealias Object = [String: Any]
      func send(_ method: String, _ params: Object, _ id: Int? = nil) throws {
        var request: Object = ["jsonrpc": "2.0", "method": method, "params": params]
        if let id { request["id"] = id }
        let data = try JSONSerialization.data(withJSONObject: request)
        try input.fileHandleForWriting.write(
          contentsOf: Data("Content-Length: \(data.count)\r\n\r\n".utf8) + data)
      }
      func receive(_ id: Int) throws -> Object {
        let stream = output.fileHandleForReading
        while true {
          var header = Data()
          while !header.suffix(4).elementsEqual([13, 10, 13, 10]) {
            guard let byte = try stream.read(upToCount: 1), !byte.isEmpty, header.count < 8192
            else { throw Research.Problem("SourceKit stopped or timed out.") }
            header += byte
          }
          guard
            let length = Int(
              String(decoding: header, as: UTF8.self).split(whereSeparator: \.isWhitespace)
                .dropFirst().first ?? ""), length > 0, length < 8_000_000
          else { throw Research.Problem("Unexpected server response.") }
          var data = Data()
          while data.count < length {
            guard let chunk = try stream.read(upToCount: length - data.count), !chunk.isEmpty else {
              throw Research.Problem("Incomplete response.")
            }
            data += chunk
          }
          if let obj = try JSONSerialization.jsonObject(with: data) as? Object,
            obj["id"] as? Int == id
          {
            return obj
          }
        }
      }
      try send(
        "initialize",
        [
          "processId": ProcessInfo.processInfo.processIdentifier, "rootUri": folder.absoluteString,
          "capabilities": [
            "textDocument": ["documentSymbol": ["hierarchicalDocumentSymbolSupport": true]]
          ],
        ], 1)
      _ = try receive(1)
      try send("initialized", [:])
      let uri = folder.appendingPathComponent("Note.swift").absoluteString
      try send(
        "textDocument/didOpen",
        ["textDocument": ["uri": uri, "languageId": "swift", "version": 1, "text": code]])
      try send("textDocument/documentSymbol", ["textDocument": ["uri": uri]], 2)
      let response = try receive(2)
      guard let symbols = response["result"] as? [Object] else {
        throw Research.Problem("No symbol response from SourceKit.")
      }
      return "Swift • "
        + (symbols.isEmpty
          ? "No declarations"
          : symbols.compactMap { $0["name"] as? String }.joined(separator: ", "))
    }
  }
#endif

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

  func manuscript(_ source: String) -> AttributedString {
    var result = AttributedString()
    var fence = ""
    for line in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
      let value = String(line)
      var run = AttributedString(value)
      run.font = .custom(font, size: size)
      run.foregroundColor = inkColor
      if Research.fenceBoundary(value, &fence) || !fence.isEmpty || value.hasPrefix("|") {
        run.font = .system(size: size * 0.85, design: .monospaced)
        run.backgroundColor = tint.opacity(0.08)
      } else if let level = (1...6).first(where: {
        value.hasPrefix(String(repeating: "#", count: $0) + " ")
      }) {
        run.font = .custom(font, size: size * (level == 1 ? 1.68 : 1.2)).bold()
        run.foregroundColor = tint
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
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard info.isRegularFile == true, let size = info.fileSize, size <= 16_777_216 else {
      throw Problem("Select a regular file up to 16 MB.")
    }
    return SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
  }
  static func receipts(_ text: String) -> [String] {
    var fence = ""
    var hashes = [String]()
    for line in text.split(whereSeparator: \.isNewline) {
      if fenceBoundary(String(line), &fence) || !fence.isEmpty { continue }
      if line.hasPrefix("| ") || line.hasPrefix("[^source-") {
        for match in line.matches(of: #/\b[a-f0-9]{64}\b/#) { hashes.append(String(match.output)) }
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
    var page = 0
    var outline = [(String, Int)]()
    func draw(_ text: NSAttributedString, _ x: CGFloat, _ y: CGFloat) {
      context.textPosition = CGPoint(x: x, y: y)
      CTLineDraw(CTLineCreateWithAttributedString(text), context)
    }
    func paginate(_ heading: String, _ text: NSAttributedString) throws {
      outline.append((heading, page))
      let framesetter = CTFramesetterCreateWithAttributedString(text)
      var cursor = 0
      let path = CGPath(rect: CGRect(x: 54, y: 64, width: 504, height: 660), transform: nil)
      while cursor < text.length {
        guard page < 256 else { throw Research.Problem("Export exceeded 256 pages.") }
        let frame = CTFramesetterCreateFrame(
          framesetter, CFRange(location: cursor, length: 0), path, nil)
        let count = CTFrameGetVisibleStringRange(frame).length
        guard count > 0 else { throw Research.Problem("Pagination could not advance.") }
        context.beginPDFPage(nil)
        context.setFillColor(color(theme.paper))
        context.fill(box)
        context.textMatrix = .identity
        draw(string(String(title.prefix(42)).uppercased(), 9, true, "Helvetica-Bold"), 54, 747)
        draw(string("QUIRE    /    \(page+1)", 9, true, "Helvetica-Bold"), 477, 34)
        CTFrameDraw(frame, context)
        context.endPDFPage()
        cursor += count
        page += 1
      }
    }
    let cover = NSMutableAttributedString(
      attributedString: string("\n\n\n\n" + title + "\n\n", 36, true))
    cover.append(
      string(
        (field("subtitle") ?? "Research notebook") + "\n\n" + (field("author") ?? "") + "\n"
          + (field("date") ?? ""), 16))
    try paginate(title, cover)
    if !chapters.isEmpty {
      let toc = NSMutableAttributedString(attributedString: string("Contents\n\n", 28, true))
      for (i, chapter) in chapters.enumerated() {
        toc.append(string(String(format: "%02d    ", i + 1), 12, true, "Menlo"))
        toc.append(
          string(String(chapter.dropFirst(2).prefix(while: { !$0.isNewline })) + "\n\n", 15))
      }
      try paginate("Contents", toc)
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
      let chapter = NSMutableAttributedString(string: "")
      var fence = ""
      for raw in body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
        let line = String(raw)
        if Research.fenceBoundary(line, &fence) { continue }
        if !fence.isEmpty || line.hasPrefix("|") {
          chapter.append(string(line + "\n", 9, false, "Menlo"))
        } else if line.hasPrefix("#") {
          chapter.append(
            string(
              String(line.drop(while: { "# ".contains($0) })) + "\n",
              line.hasPrefix("# ") ? 25 : 16, true))
        } else {
          chapter.append(string(line + "\n", theme.size * 0.67))
        }
      }
      if chapter.length > 0 {
        try paginate(
          String(body.prefix(while: { !$0.isNewline }).drop(while: { "# ".contains($0) })), chapter)
      }
    }
    let entries = outline.map { name, number in
      [kCGPDFOutlineTitle as String: name, kCGPDFOutlineDestination as String: number + 1]
        as [String: Any]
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

// Checkpoints are explicit. The manuscript remains ordinary Markdown.
struct History: Codable {
  struct Entry: Codable {
    let decision: String
    let source: String
    var digest: String { History.digest(source) }
  }
  var entries: [Entry] = []
  static func digest(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  static func location(_ document: URL) throws -> URL {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask,
      appropriateFor: nil, create: true)
    return base.appendingPathComponent("Quire/History")
      .appendingPathComponent(digest(document.standardizedFileURL.path) + ".json")
  }
  struct Key {
    let salt: Data
    let secret: SymmetricKey
    static func create(_ password: String) throws -> Key {
      guard password.count >= 12 else { throw Research.Problem("Use at least 12 characters.") }
      let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
      return try derive(password, salt: salt)
    }
    static func derive(_ password: String, salt: Data) throws -> Key {
      var bytes = Data(count: 32)
      let status = password.withCString { pass in
        salt.withUnsafeBytes { s in
          bytes.withUnsafeMutableBytes { out in
            CCKeyDerivationPBKDF(
              CCPBKDFAlgorithm(kCCPBKDF2), pass, password.utf8.count,
              s.bindMemory(to: UInt8.self).baseAddress, salt.count,
              CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
              600_000, out.bindMemory(to: UInt8.self).baseAddress, 32)
          }
        }
      }
      guard status == kCCSuccess else { throw Research.Problem("Key derivation failed.") }
      return Key(salt: salt, secret: SymmetricKey(data: bytes))
    }
  }
  // Byte offsets keep normalization, CRLF and edits inside grapheme clusters lossless.
  private struct Delta: Codable {
    let decision: String
    let prefix: Int
    let suffix: Int
    let inserted: Data
  }

  private func pack() throws -> Data {
    var previous = [UInt8]()
    let changes = entries.map { entry in
      let next = Array(entry.source.utf8)
      let length = min(previous.count, next.count)
      var prefix = 0
      var suffix = 0
      while prefix < length && previous[prefix] == next[prefix] { prefix += 1 }
      while suffix < length - prefix
        && previous[previous.count - 1 - suffix] == next[next.count - 1 - suffix]
      { suffix += 1 }
      previous = next
      return Delta(
        decision: entry.decision, prefix: prefix, suffix: suffix,
        inserted: Data(next[prefix..<(next.count - suffix)]))
    }
    return try PropertyListEncoder().encode(changes)
  }

  private static func unpack(_ data: Data) throws -> History {
    let changes = try PropertyListDecoder().decode([Delta].self, from: data)
    var previous = Data()
    let entries = try changes.map { delta in
      guard delta.prefix >= 0, delta.suffix >= 0, delta.prefix <= previous.count,
        delta.suffix <= previous.count - delta.prefix
      else { throw Research.Problem("Invalid checkpoint range.") }
      previous.replaceSubrange(delta.prefix..<(previous.count - delta.suffix), with: delta.inserted)
      guard let source = String(data: previous, encoding: .utf8) else {
        throw Research.Problem("Invalid checkpoint text.")
      }
      return Entry(decision: delta.decision, source: source)
    }
    return History(entries: entries)
  }

  static let magic = Data("QuireHistory1".utf8)
  func sealed(_ key: Key) throws -> Data {
    let header = Self.magic + key.salt
    let data = try (pack() as NSData).compressed(using: .lzfse) as Data
    guard let box = try AES.GCM.seal(data, using: key.secret, authenticating: header).combined
    else {
      throw Research.Problem("Could not protect checkpoint.")
    }
    return header + box
  }
  static func unlock(_ url: URL, password: String) throws -> (History, Key) {
    let data = try Data(contentsOf: url)
    guard data.starts(with: magic), data.count >= magic.count + 16 + 28 else {
      throw Research.Problem("Unrecognized history format.")
    }
    let salt = Data(data.dropFirst(magic.count).prefix(16))
    let key = try Key.derive(password, salt: salt)
    return (try open(data, key: key), key)
  }
  static func open(_ data: Data, key: Key) throws -> History {
    let header = magic + key.salt
    guard data.starts(with: header) else {
      throw Research.Problem("History changed. Reopen the inspector.")
    }
    let box = try AES.GCM.SealedBox(combined: data.dropFirst(header.count))
    let clear = try AES.GCM.open(box, using: key.secret, authenticating: header)
    return try unpack((clear as NSData).decompressed(using: .lzfse) as Data)
  }
  static func protectLegacy(_ url: URL, key: Key) throws -> History {
    var history = History()
    try NSFileCoordinator().coordinateHistory(url) { target in
      history = try JSONDecoder().decode(History.self, from: Data(contentsOf: target))
      try history.sealed(key).write(to: target, options: .atomic)
    }
    return history
  }
  mutating func save(_ entry: Entry, to url: URL, key: Key) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var next = self
    next.entries.append(entry)
    try NSFileCoordinator().coordinateHistory(url) { target in
      let current: History
      do { current = try History.open(Data(contentsOf: target), key: key) } catch let error
        as CocoaError where error.code == .fileReadNoSuchFile
      { current = History() }
      guard current.entries.count == entries.count,
        zip(current.entries, entries).allSatisfy({
          $0.source.utf8.elementsEqual($1.source.utf8)
            && $0.decision.utf8.elementsEqual($1.decision.utf8)
        })
      else { throw Research.Problem("History changed. Reopen the inspector before saving.") }
      try next.sealed(key).write(to: target, options: .atomic)
    }
    self = next
  }

  static func lines(_ source: String) -> [String] {
    source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).compactMap {
      let end = $0.endIndex
      if end < source.endIndex { return String($0) + String(source[end]) }
      return $0.isEmpty ? nil : String($0)
    }
  }

  // One contiguous replacement per checkpoint. Keep the original line terminators.
  struct Patch {
    let start: Int
    let before: [String]
    let after: [String]
    init(_ old: String, _ new: String) {
      let a = History.lines(old)
      let b = History.lines(new)
      var i = 0
      var j = 0
      while i < min(a.count, b.count) && a[i].utf8.elementsEqual(b[i].utf8) { i += 1 }
      while j < min(a.count, b.count) - i
        && a[a.count - j - 1].utf8.elementsEqual(b[b.count - j - 1].utf8)
      { j += 1 }
      start = i
      before = Array(a[i..<(a.count - j)])
      after = Array(b[i..<(b.count - j)])
    }
  }
  struct Reading {
    let source: String
    let blocked: Int?
  }

  // Project subsequent edits onto the surviving lines. Never guess across the omitted span.
  func replay(to end: Int, omitting skip: Int?) -> Reading {
    guard let skip, skip > 0, skip <= end else {
      return Reading(source: entries[end].source, blocked: nil)
    }
    var alternate = History.lines(entries[skip - 1].source)
    let omitted = Patch(entries[skip - 1].source, entries[skip].source)
    var boundary = omitted.start
    let delta = omitted.before.count - omitted.after.count
    for i in (skip + 1)..<(end + 1) {
      let edit = Patch(entries[i - 1].source, entries[i].source)
      let limit = edit.start + edit.before.count
      let at: Int
      if limit <= boundary && edit.start < boundary {
        at = edit.start
        boundary += edit.after.count - edit.before.count
      } else if edit.start >= boundary + omitted.after.count
        && !(edit.before.isEmpty && edit.start == boundary && omitted.after.isEmpty)
      {
        at = edit.start + delta
      } else {
        return Reading(source: alternate.joined(), blocked: i)
      }
      guard at >= 0, at + edit.before.count <= alternate.count,
        alternate[at..<(at + edit.before.count)].joined().utf8.elementsEqual(
          edit.before.joined().utf8)
      else {
        return Reading(source: alternate.joined(), blocked: i)
      }
      alternate.replaceSubrange(at..<(at + edit.before.count), with: edit.after)
    }
    return Reading(source: alternate.joined(), blocked: nil)
  }

  static func missingSources(_ source: String) -> [String] {
    var fence = ""
    var cited = Set<String>()
    var defined = Set<String>()
    for line in source.split(whereSeparator: \.isNewline) {
      if Research.fenceBoundary(String(line), &fence) || !fence.isEmpty { continue }
      for match in line.matches(of: #/\[\^source-[A-Za-z0-9-]+\]/#) {
        let key = String(match.output)
        if match.range.lowerBound == line.startIndex && line.hasPrefix(key + ":") {
          defined.insert(key)
        } else {
          cited.insert(key)
        }
      }
    }
    return cited.subtracting(defined).sorted()
  }

  static var lesson: History {
    let counts = "Reader,Count\nIndex,2\nPreview,2\n"
    let a =
      "# Class Closure\n\nBoth readers report two chapters.\n\nAgreement establishes accuracy.\n"
    let b = a + "\n[^source-example]: readers.csv · rows 2–3 · SHA-256 " + digest(counts) + "\n"
    let c = b.replacingOccurrences(
      of: "Agreement establishes accuracy.",
      with: "Agreement alone cannot establish accuracy.")
    let d = c.replacingOccurrences(of: "two chapters.", with: "two chapters.[^source-example]")
    return History(entries: [
      Entry(decision: "First reading", source: a),
      Entry(decision: "Record the two counts", source: b),
      Entry(decision: "Qualify the conclusion", source: c),
      Entry(decision: "Cite the observation", source: d),
    ])
  }
}

extension NSFileCoordinator {
  fileprivate func coordinateHistory(_ url: URL, action: (URL) throws -> Void) throws {
    var error: NSError?
    var failure: Error?
    coordinate(writingItemAt: url, options: [], error: &error) { target in
      do { try action(target) } catch { failure = error }
    }
    if let error { throw error }
    if let failure { throw failure }
  }
}

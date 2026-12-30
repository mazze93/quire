import CryptoKit
import Foundation

/// A claim cites one row of a file. The footnote keeps the row's values beside the file digest,
/// so a later copy can show what changed without a sidecar.
struct Citation: Equatable {
  struct Cell: Equatable {
    let name: String
    let value: String
  }
  let key: String
  let file: String
  let row: Int?
  let cells: [Cell]
  let digest: String

  var definition: String {
    var line = "[^\(key)]: \(file)"
    if let row { line += " · row \(row)" }
    if !cells.isEmpty {
      line +=
        " · "
        + cells.map { Self.escape($0.name) + " = " + Self.escape($0.value) }
        .joined(separator: " | ")
    }
    return line + " · SHA-256 " + digest
  }

  private static func escape(_ value: String) -> String {
    value.map { c in
      if c.isNewline { return "<br>" }
      return Research.special.contains(c) ? "&#\(c.asciiValue!);" : String(c)
    }.joined()
  }
  init(key: String, file: String, row: Int?, cells: [Cell], digest: String) {
    self.key = key
    self.file = file
    self.row = row
    self.cells = cells
    self.digest = digest
  }

  init?(line: String) {
    guard
      let match = line.wholeMatch(
        of: #/\[\^(source-[A-Za-z0-9-]+)\]: (.*) · SHA-256 ([a-f0-9]{64})\s*/#)
    else { return nil }
    key = String(match.1)
    digest = String(match.3)
    let body = String(match.2)
    guard let split = body.firstRange(of: " · row ") else {
      file = body
      row = nil
      cells = []
      return
    }
    file = String(body[..<split.lowerBound])
    let rest = body[split.upperBound...]
    row = Int(rest.prefix(while: \.isNumber))
    guard let values = rest.firstRange(of: " · ") else {
      cells = []
      return
    }
    cells = rest[values.upperBound...].components(separatedBy: " | ").compactMap {
      guard let equal = $0.firstRange(of: " = ") else { return nil }
      return Cell(
        name: Research.unescape(String($0[..<equal.lowerBound])),
        value: Research.unescape(String($0[equal.upperBound...])))
    }
  }

  static func safeName(_ url: URL) -> String {
    String(
      url.lastPathComponent.map {
        $0.isLetter || $0.isNumber || " .-_".contains($0) ? $0 : "_"
      })
  }
}

/// A file read once, so its digest and its rows describe the same bytes.
struct SourceFile {
  let name: String
  let digest: String
  /// The header is row 1, as in a spreadsheet. Nil when the file is not a readable table.
  let rows: [[String]]?

  init(name: String, digest: String, rows: [[String]]?) {
    self.name = name
    self.digest = digest
    self.rows = rows
  }
  init(_ url: URL) throws {
    let data = try Research.contents(url)
    name = Citation.safeName(url)
    digest = Research.hex(SHA256.hash(data: data))
    let kind = url.pathExtension.lowercased()
    if ["csv", "tsv"].contains(kind), data.count <= 250_000,
      let text = String(data: data, encoding: .utf8)
    {
      rows = try? Research.rows(text, separator: kind == "csv" ? "," : "\t")
    } else {
      rows = nil
    }
  }

  func citation(row: Int?, key: String = "source-" + UUID().uuidString.lowercased()) throws
    -> Citation
  {
    guard let row else {
      return Citation(key: key, file: name, row: nil, cells: [], digest: digest)
    }
    guard let rows, row > 1, row <= rows.count else {
      throw Research.Problem("Choose a row below the header.")
    }
    let cells = zip(rows[0], rows[row - 1]).map { Citation.Cell(name: $0, value: $1) }
    let result = Citation(key: key, file: name, row: row, cells: cells, digest: digest)
    guard result.definition.utf8.count <= 4096 else {
      throw Research.Problem("This row is too long for a footnote. Cite the whole file.")
    }
    return result
  }

  struct Change: Equatable {
    let name: String
    let before: String
    let after: String?
  }
  enum Finding: Equatable {
    /// The bytes match, or the cited row does.
    case same
    case moved(Int)
    case changed(Int, [Change])
    /// No row can be identified. Quire does not guess which one replaced it.
    case missing
    /// The file differs and the footnote recorded no values to compare.
    case unrecorded
  }

  func recheck(_ citation: Citation) -> Finding {
    if citation.digest == digest { return .same }
    guard let row = citation.row, !citation.cells.isEmpty else { return .unrecorded }
    guard let rows, rows.count > 1 else { return .missing }
    let names = citation.cells.map(\.name)
    let columns: [Int?] =
      rows[0] == names
      ? names.indices.map { $0 }
      : names.map { name in
        let found = rows[0].indices.filter { rows[0][$0] == name }
        return found.count == 1 && names.filter { $0 == name }.count == 1 ? found[0] : nil
      }
    func values(_ n: Int) -> [String?] { columns.map { $0.map { rows[n - 1][$0] } } }
    let before = citation.cells.map(\.value)
    // The footnote stores line breaks one way. Compare in that form.
    func equal(_ a: String?, _ b: String) -> Bool {
      a.map { String($0.map { $0.isNewline ? "\n" : $0 }) } == b
    }
    func exact(_ n: Int) -> Bool { zip(values(n), before).allSatisfy(equal) }
    if row <= rows.count, exact(row) { return .same }
    let numbers = 2...rows.count
    let twins = numbers.filter(exact)
    if twins.count == 1 { return .moved(twins[0]) }
    guard twins.isEmpty, !before[0].isEmpty else { return .missing }
    // Leading columns name a row. Use as many as it takes to be left with one.
    var named = numbers.filter { equal(values($0)[0], before[0]) }
    for column in before.indices.dropFirst() where named.count > 1 {
      named = named.filter { equal(values($0)[column], before[column]) }
    }
    guard named.count == 1 else { return .missing }
    return .changed(
      named[0],
      zip(citation.cells, values(named[0])).filter { !equal($1, $0.value) }.map {
        Change(name: $0.name, before: $0.value, after: $1)
      })
  }
}

extension Research {
  static func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
    digest.map { String(format: "%02x", $0) }.joined()
  }

  struct Cited: Equatable, Identifiable {
    let citation: Citation
    let section: Int
    /// The paragraph that carries the marker, or empty when nothing refers to the source.
    let claim: String
    var id: String { "\(section)-" + citation.key }
  }

  /// Every line outside fenced code, with its terminator left out.
  private static func prose(_ source: String) -> [Substring] {
    var fence = ""
    return source.split(whereSeparator: \.isNewline).filter {
      !fenceBoundary(String($0), &fence) && fence.isEmpty
    }
  }

  static func citations(_ parts: [String]) -> [Cited] {
    let lines = parts.map(prose)
    return lines.indices.flatMap { section in
      lines[section].compactMap { line -> Cited? in
        guard let citation = Citation(line: String(line)) else { return nil }
        let marker = "[^\(citation.key)]"
        let claim =
          ([lines[section]] + lines).lazy.flatMap { $0 }
          .first { $0.contains(marker) && !$0.hasPrefix(marker + ":") }
        return Cited(citation: citation, section: section, claim: claim.map(String.init) ?? "")
      }
    }
  }

  /// Put the marker after the selected words and the definition at the end of the section.
  static func cite(_ citation: Citation, in text: String, claim range: Range<String.Index>) throws
    -> String
  {
    let words = text[range]
    guard let last = words.lastIndex(where: { !$0.isWhitespace }) else {
      throw Problem("Select a claim first.")
    }
    let end = text.index(after: last)
    func fenced(_ value: Substring) -> Bool {
      var fence = ""
      for line in value.split(whereSeparator: \.isNewline) {
        _ = fenceBoundary(String(line), &fence)
      }
      return !fence.isEmpty
    }
    guard !fenced(text[..<end]) else { throw Problem("Select prose outside a code block.") }
    guard !fenced(text[...]) else {
      throw Problem("Close the code block in this section before citing a source.")
    }
    var value = text
    value.insert(contentsOf: "[^\(citation.key)]", at: end)
    let gap = value.hasSuffix("\n\n") ? "" : value.last?.isNewline == true ? "\n" : "\n\n"
    return value + gap + citation.definition + "\n"
  }

  /// Replace one definition line. The claim itself is the author's to change.
  static func replace(_ old: Citation, with new: Citation, in text: String) -> String {
    var fence = ""
    var result = ""
    var rest = text[...]
    while !rest.isEmpty {
      let line = rest.prefix(while: { !$0.isNewline })
      rest = rest[line.endIndex...]
      let code = fenceBoundary(String(line), &fence) || !fence.isEmpty
      result += !code && Citation(line: String(line)) == old ? new.definition : String(line)
      if let newline = rest.popFirst() { result.append(newline) }
    }
    return result
  }
}

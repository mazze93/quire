import Foundation
import PDFKit
import SwiftUI

@main struct Tests {
  static func main() throws {
    tryTypingInline()
    let lesson = History.lesson
    let example = URL(fileURLWithPath: "Examples/ClassClosure/readers.csv")
    let exampleDigest = try Research.fingerprint(example)
    precondition(Research.receipts(lesson.entries[3].source) == [exampleDigest])
    let missing = lesson.replay(to: 3, omitting: 1)
    precondition(History.missingSources(missing.source) == ["[^source-example]"])
    precondition(History.missingSources(lesson.entries[3].source).isEmpty)
    precondition(History.missingSources("~~~\n[^source-example]\n~~~").isEmpty)
    let alternate = lesson.replay(to: 3, omitting: 2)
    precondition(
      alternate.source.contains("Agreement establishes") && alternate.source.contains("chapters.[^")
        && alternate.blocked == nil)
    precondition(lesson.replay(to: 1, omitting: 2).source == lesson.entries[1].source)
    let changes = History(
      entries: ["a\r\nb\n", "A\r\nb\n", "A\r\nc\n", "B\r\nc\n"].map {
        History.Entry(decision: "Change", source: $0)
      })
    let conflict = changes.replay(to: 3, omitting: 1)
    precondition(conflict.blocked == 3 && conflict.source == "a\r\nc\n")
    let shifted = History(
      entries: ["a\nb\n", "a\nX\nb\n", "a\nX\nB\n"].map {
        History.Entry(decision: "Insert", source: $0)
      })
    precondition(shifted.replay(to: 2, omitting: 1).source == "a\nB\n")
    try checkHistory(lesson)
    try checkRecords()
    try checkCitations()
    try checkPrint()
    let cells = [["Name", "Count"], ["a|b\nc", "2"], ["&#124;<br>", ""]]
    let pipes = Research.table(cells)
    let fixtures = "~~~\n" + pipes + "\n~~~\n" + pipes + "\n\n" + pipes
    precondition(Research.tableProofs(fixtures) == [cells, cells])
    precondition(Research.tableProofs(pipes + "\n| incomplete |").isEmpty)
    precondition(Research.tableProofs("| prose |\n| more |").isEmpty)
    for initial in [[""], ["a", ""], ["a", "b"], ["first\r\n", "👩🏽‍🔬"], ["A\n", "Cafe\u{301}\n"]] {
      var parts = initial
      for suffix in ["", " more", "\n", "two\nlines", "👩🏽‍🔬", "\u{301}"] {
        let expected = Research.join(parts) + suffix
        parts = Research.appending(suffix, to: parts)
        precondition(Research.join(parts).utf8.elementsEqual(expected.utf8))
      }
    }
    print("Literal end-of-manuscript appends passed")
    let report = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
    let parts = Research.sections(report)
    precondition(Research.firstChapter(parts) == 1)
    precondition(Research.firstChapter(["# New"]) == 0)
    precondition(Research.firstChapter(["Introduction", "# Chapter"]) == 0)
    precondition(Research.firstChapter(["---\r\ntitle: Q\r\n---\r\n", "# Start"]) == 1)
    precondition(Palette.styles.map(\.darkPaper) == [false, true, false])
    precondition(parts.count == 10 && Research.join(parts).utf8.elementsEqual(report.utf8))
    precondition(Research.join(["# A", "# B"]) == "# A\n\n# B")
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".csv")
    defer { try? FileManager.default.removeItem(at: temp) }
    try "a,b\n1,2".write(to: temp, atomically: true, encoding: .utf8)
    let table = try Research.evidence(temp)
    precondition(table.contains("| 1 | 2 |") && table.contains("SHA-256"))
    let sample = "# Intro\n\n~~~md\n# Example\n~~~\n\n# End\nText[^a]\n\n[^a]: Reference"
    let rendered = render(sample, Palette.styles[0])
    precondition(rendered.contains("<pre># Example") && !rendered.contains("id='ch-2'"))
    precondition(rendered.contains("href='#note-a'") && rendered.contains("id='note-a'"))
    let printed = render(report, Palette.styles[1])
    precondition(printed.components(separatedBy: "id='ch-").count == 10)
    print("Nine chapter anchors, fenced sample and footnote passed")
    for part in parts + ["# 👩🏽‍🔬\r\nCafe\u{301} **research**\n"] {
      let styled = Palette.styles[0].manuscript(part)
      precondition(String(styled.characters).utf8.elementsEqual(part.utf8))
    }
    let digest = try Research.fingerprint(temp)
    precondition(Research.receipts(table) == [digest])
    try "changed".write(to: temp, atomically: true, encoding: .utf8)
    let changed = try Research.fingerprint(temp)
    precondition(digest != changed)
    precondition(Research.receipts("~~~\n" + table + "\n~~~").isEmpty)
    print("Styled bytes, source receipt and changed data passed")
    let tricky = "# One\r\n```swift\r\n# comment\r\n```\r\n# Two"
    precondition(
      Research.sections(tricky).count == 2 && Research.sections(tricky).joined() == tricky)
    let rows = try Research.rows("a,b\r\n\"a,b\",\"c\"\"d\ne\"\r\n", separator: ",")
    precondition(rows == [["a", "b"], ["a,b", "c\"d\ne"]])
    precondition((try? Research.rows("a,b\n1", separator: ",")) == nil)
    precondition((try? Research.rows("a,b\n1,\"x", separator: ",")) == nil)
    precondition(Research.table([["a|b"]]).contains("&#124;"))
    print("Report, fences and CSV passed")
  }

  static func tryTypingInline() {
    for prefix in ["", "A ", "# ", "👩🏽‍🔬 Cafe\u{301} ", "A\r\n**"] {
      for sourceMode in [false, true] {
        var buffer = AttributedString(prefix + "tail")
        let start = buffer.characters.index(buffer.startIndex, offsetBy: prefix.count)
        var caret = AttributedTextSelection(insertionPoint: start)
        var expected = prefix
        for letter in "edit** here " {
          buffer.replaceSelection(&caret, withCharacters: [letter])
          expected.append(letter)
          Palette.styles[0].restyle(&buffer, selection: &caret, sourceMode: sourceMode)
          precondition(String(buffer.characters) == expected + "tail")
          guard case .insertionPoint(let pos) = caret.indices(in: buffer) else {
            fatalError("Lost caret")
          }
          precondition(String(buffer.characters[..<pos]) == expected)
        }
      }
    }
    var buffer = AttributedString("before old after")
    var selection = AttributedTextSelection(range: buffer.range(of: "old")!)
    Palette.styles[1].restyle(&buffer, selection: &selection, sourceMode: false)
    buffer.replaceSelection(&selection, withCharacters: "new")
    precondition(String(buffer.characters) == "before new after")
    print("Inline typing and range replacement passed")
  }

  static func expect(_ passed: Bool, line: UInt = #line) {
    guard passed else { fatalError("Check failed", line: line) }
  }
  static func folder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }
  static func fails(_ work: () throws -> Void) -> Bool {
    do { try work() } catch { return true }
    return false
  }

  static func checkHistory(_ lesson: History) throws {
    let folder = try folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("history.quire")
    let document = UUID()
    let password = "Cafe\u{301} " + UUID().uuidString
    let key = try History.Key.create(password, document: document)
    let unicode = History(
      entries: ["", "👩🏽‍🔬", "👩🏾‍🔬", "Café\r\n", "Cafe\u{301}\r\n", "", "tail"].map {
        History.Entry(decision: "Test", source: $0)
      })
    expect(try History.open(unicode.sealed(key), key: key).matches(unicode))
    var saved = History()
    var stale = saved
    try saved.save(lesson.entries[0], to: url, key: key)
    expect(fails { try stale.save(lesson.entries[1], to: url, key: key) })
    let encrypted = try Data(contentsOf: url)
    expect(encrypted.range(of: Data(lesson.entries[0].decision.utf8)) == nil)
    expect((encrypted.count - key.header.count - 28) % 4096 == 0)
    // Composed and decomposed accents unlock the same archive.
    let composed = password.precomposedStringWithCanonicalMapping
    expect(!composed.utf8.elementsEqual(password.utf8))
    let loaded = try History.unlock(url, password: composed, document: document).0
    expect(loaded.matches(saved))
    expect(fails { _ = try History.unlock(url, password: "wrong passphrase", document: document) })
    expect(fails { _ = try History.unlock(url, password: password, document: UUID()) })
    // Every header field and the sealed body are authenticated.
    for index in [0, 13, 29, 32, 33, encrypted.count - 1] {
      var damaged = encrypted
      damaged[index] ^= 1
      let copy = folder.appendingPathComponent("damaged")
      try damaged.write(to: copy)
      expect(fails { _ = try History.unlock(copy, password: password, document: document) })
    }
    // Relabeling another document's archive must fail even with the right passphrase.
    let other = UUID()
    var relabeled = encrypted
    relabeled.replaceSubrange(13..<29, with: withUnsafeBytes(of: other.uuid) { Data($0) })
    let swapped = folder.appendingPathComponent("swapped")
    try relabeled.write(to: swapped)
    expect(fails { _ = try History.unlock(swapped, password: password, document: other) })

    let changed = try saved.changePassphrase(url, from: key, to: "a second passphrase")
    expect(fails { _ = try History.unlock(url, password: password, document: document) })
    expect(
      try History.unlock(url, password: "a second passphrase", document: document).0.matches(saved))
    expect(changed.salt != key.salt)
    expect(fails { try stale.save(lesson.entries[1], to: url, key: key) })

    // Written by the published 33a0880 build. Keep these bytes to prove old archives open.
    let first = folder.appendingPathComponent("first.json")
    try Data(base64Encoded: versionOne)!.write(to: first)
    let next = folder.appendingPathComponent("first.quire")
    expect(
      fails {
        _ = try History.upgrade(first, to: next, password: "wrong passphrase", document: document)
      })
    expect(FileManager.default.fileExists(atPath: first.path))
    let old = "version one Cafe\u{301}"
    let upgraded = try History.upgrade(first, to: next, password: old, document: document).0
    expect(upgraded.matches(History(entries: Array(lesson.entries.prefix(2)))))
    expect(!FileManager.default.fileExists(atPath: first.path))
    expect(try History.unlock(next, password: old, document: document).0.matches(upgraded))
    let plain = folder.appendingPathComponent("plain.json")
    try JSONEncoder().encode(lesson).write(to: plain)
    expect(try History.isPlaintext(plain) && !History.isPlaintext(next))
    expect(
      fails { _ = try History.upgrade(plain, to: next, password: old, document: document) })
    expect(FileManager.default.fileExists(atPath: plain.path))
    let last = folder.appendingPathComponent("plain.quire")
    expect(
      try History.upgrade(plain, to: last, password: old, document: document).0.matches(lesson))
    print("History sealing, binding, passphrase change and upgrades passed")
  }

  static func checkRecords() throws {
    let folder = try folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let files = FileManager.default
    let records = Records(root: folder.appendingPathComponent("Documents"))
    let paper = folder.appendingPathComponent("paper.md")
    try "one".write(to: paper, atomically: true, encoding: .utf8)
    expect(records.match(paper) == .unrecorded)
    let id = UUID()
    try records.claim(paper, as: id)
    expect(records.match(paper) == .known(id))
    let moved = folder.appendingPathComponent("moved.md")
    try files.moveItem(at: paper, to: moved)
    expect(records.match(moved) == .known(id))
    // A different file at the old location must not inherit anything silently.
    try "two".write(to: paper, atomically: true, encoding: .utf8)
    expect(records.match(paper) == .uncertain(id))
    let second = UUID()
    try records.claim(paper, as: second)
    expect(records.match(paper) == .known(second) && records.match(moved) == .known(id))
    try records.claim(moved, as: id)
    let copy = folder.appendingPathComponent("copy.md")
    try files.copyItem(at: moved, to: copy)
    expect(records.match(copy) == .unrecorded && records.match(moved) == .known(id))
    // Another editor can replace the file and drop its attribute.
    try "rewritten".write(to: moved, atomically: true, encoding: .utf8)
    expect(records.match(moved) == .uncertain(id))
    try records.claim(moved, as: id)
    expect(records.match(moved) == .known(id))

    let base = "# A\n"
    expect(try records.recover(id, manuscript: base) == "")
    try records.keep("draft 👩🏽‍🔬\r\n", for: id)
    expect(try records.recover(id, manuscript: base).utf8.elementsEqual("draft 👩🏽‍🔬\r\n".utf8))
    let draft = records.folder(id).appendingPathComponent("draft.json")
    expect(
      try files.attributesOfItem(atPath: draft.path)[.posixPermissions] as? Int == 0o600)
    // Appended text comes back if the document on disk never received it.
    try records.appended("x", to: base, for: id)
    try records.appended("y", to: base + "x", for: id)
    try records.keep("z", for: id)
    expect(try records.recover(id, manuscript: base) == "xyz")
    try records.keep("", for: id)
    expect(!files.fileExists(atPath: draft.path))
    try records.appended("x", to: base, for: id)
    try records.appended("y", to: base + "x", for: id)
    expect(try records.recover(id, manuscript: base + "x") == "y")
    try records.appended("y", to: base + "x", for: id)
    expect(try records.recover(id, manuscript: base + "xy") == "")
    expect(!files.fileExists(atPath: draft.path))
    print("Document identity, moves, copies and draft recovery passed")
  }

  static func checkCitations() throws {
    let rows = [["Run", "ms", "note"], ["a", "10", "x | y = z · &"], ["b", "20", ""], ["c", "30", "<br>"]]
    let one = SourceFile(name: "runs.csv", digest: String(repeating: "a", count: 64), rows: rows)
    for n in 2...4 {
      let cited = try one.citation(row: n)
      expect(Citation(line: cited.definition) == cited)
      expect(Research.receipts(cited.definition) == [one.digest])
    }
    let whole = try one.citation(row: nil)
    expect(Citation(line: whole.definition) == whole)
    expect(fails { _ = try one.citation(row: 1) } && fails { _ = try one.citation(row: 5) })
    expect(Citation(line: History.lesson.entries[1].source.split(separator: "\n").last.map(String.init)!) != nil)

    func file(_ rows: [[String]]?) -> SourceFile {
      SourceFile(name: "runs.csv", digest: String(repeating: "b", count: 64), rows: rows)
    }
    let b = try one.citation(row: 3)
    expect(one.recheck(b) == .same)
    expect(file(rows + [["d", "40", ""]]).recheck(b) == .same)
    expect(file([rows[0], rows[2], rows[1]]).recheck(b) == .moved(2))
    let edited = [rows[0], ["new", "1", ""], rows[1], ["b", "25", ""]]
    expect(
      file(edited).recheck(b) == .changed(4, [.init(name: "ms", before: "20", after: "25")]))
    expect(file([rows[0], rows[1]]).recheck(b) == .missing)
    expect(file([rows[0], ["b", "1", ""], ["b", "2", ""]]).recheck(b) == .missing)
    expect(file([rows[0], rows[1], rows[1], rows[2], rows[2]]).recheck(b) == .missing)
    expect(file(nil).recheck(b) == .missing && file(rows).recheck(whole) == .unrecorded)
    let reordered = rows.map { [$0[1], $0[0], $0[2]] }
    expect(file(reordered).recheck(b) == .same)
    expect(
      file(rows.map { [$0[0], $0[2]] }).recheck(b)
        == .changed(3, [.init(name: "ms", before: "20", after: nil)]))

    let text = "# Results\r\n\r\nIt took 20 ms. \r\n"
    let claim = text.range(of: "It took 20 ms. \r\n")!
    let cited = try Research.cite(b, in: text, claim: claim)
    expect(cited.contains("It took 20 ms.[^\(b.key)] \r\n"))
    expect(History.missingSources(cited).isEmpty)
    let found = Research.citations(["# Intro\n", cited])
    expect(found.count == 1 && found[0].section == 1 && found[0].citation == b)
    expect(found[0].claim.hasPrefix("It took 20 ms."))
    let next = try file(edited).citation(row: 4, key: b.key)
    let updated = Research.replace(b, with: next, in: cited)
    expect(Research.citations([updated])[0].citation == next)
    expect(
      Research.replace(next, with: b, in: updated).utf8.elementsEqual(cited.utf8))
    let fenced = "~~~\n" + b.definition + "\nclaim\n~~~\n"
    expect(Research.citations([fenced]).isEmpty)
    expect(Research.replace(b, with: next, in: fenced) == fenced)
    expect(fails { _ = try Research.cite(b, in: fenced, claim: fenced.range(of: "claim")!) })
    expect(fails { _ = try Research.cite(b, in: text, claim: text.range(of: " \r\n")!) })
    print("Row citations, rechecks and receipt updates passed")
  }

  static func checkPrint() throws {
    let rows = [["Reader", "Count"]] + (1...90).map { ["Reader number \($0)", "\($0) | &"] }
    let source =
      "# One\n\n## First part\n\ntext\n\n" + Research.table(rows) + "\n\n## Second part\n\nafter\n"
    let document = PDFDocument(data: try Press.pdf(source, theme: Palette.styles[0]))!
    let text = document.string!
    expect(text.contains("Reader number 90") && text.contains("90 | &"))
    expect(!text.contains("---") && !text.contains("&#"))
    // Contents and cover precede the chapter. Its table repeats the header on every page.
    let pages = (2..<document.pageCount).map { document.page(at: $0)!.string! }
    expect(pages.count >= 3 && pages.allSatisfy { $0.contains("Count") })
    let chapter = document.outlineRoot!.child(at: 2)!
    expect(chapter.numberOfChildren == 2)
    let places = (0..<2).map { chapter.child(at: $0)!.destination!.page! }.map(document.index)
    expect(places[0] == 2 && places[1] == document.pageCount - 1)
    expect(
      fails {
        _ = try Press.pdf(
          "# A\n" + Research.table([["a"], [String(repeating: "x\n", count: 200)]]),
          theme: Palette.styles[0])
      })
    let part = "# A\n## B\n~~~\n## no\n~~~\n##no\n## C \n"
    expect(Research.subsections(part).map(\.title) == ["B", "C"])
    print("Paginated tables and subsection bookmarks passed")
  }

  static let versionOne =
    "UXVpcmVIaXN0b3J5MVtpMGLjZlRSZ52VsC/s3OAn5fwFRJND5XPWKurSki4k1r5+WkEqzRSLrBeX0D5AOlc9pf0F/JEsyHYBap8JECe0NIMAcRBsIMN875d/ijmXbVZyDFHrObXa7hFhUeJ5u3ew8NqkAUIHQNgSTv4zyMDRzOT+bAVFqdU9jzK53i+itU36Whck3YnEVko4rYlJSBVDCj0DP+G/egVDsKH2pq8z2NmeyMEN28cU1paA3dAmdfUQKOrj+cFg8gCVXumhf/m945GFqLlbmFkaTDbteOxMaZimHEb6JQ2hKk8dDs9T5YgBscryUFitQF3R4HwYqlVcDMq7dBL+fkmgcvnjSgcDw1yCaF2opjyBW7KiqxKXQrHq7pI57om2GgYx3PuzsHXobKO8LFaAqPYvbVIPkait9ipFtesb/Gt21jrt5TLmvgnw+6JPStj+IdHghtUMVr3PtMNv0jdfyZ/g17CyXjnnb8n/g+nWPaHIO2JgMO3k2BRYEna4k5/JbHIpv1hAeEvVixGKsdZVnzRf3ABQ5KhRXW9IOjPJgRsk5Bg1sF2U3LPM"
}

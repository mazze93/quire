import Foundation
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
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      .appendingPathComponent("history.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let password = UUID().uuidString
    let key = try History.Key.create(password)
    let unicode = History(
      entries: ["", "👩🏽‍🔬", "👩🏾‍🔬", "Café\r\n", "Cafe\u{301}\r\n", "", "tail"].map {
        History.Entry(decision: "Test", source: $0)
      })
    let recovered = try History.open(unicode.sealed(key), key: key)
    precondition(recovered.entries.count == unicode.entries.count)
    precondition(
      zip(unicode.entries, recovered.entries).allSatisfy {
        $0.source.utf8.elementsEqual($1.source.utf8)
      })
    var saved = History()
    var stale = saved
    try saved.save(lesson.entries[0], to: url, key: key)
    do {
      try stale.save(lesson.entries[1], to: url, key: key)
      preconditionFailure("Lost update")
    } catch is Research.Problem {}
    let loaded = try History.unlock(url, password: password).0
    let encrypted = try Data(contentsOf: url)
    precondition(encrypted.range(of: Data(lesson.entries[0].decision.utf8)) == nil)
    precondition((try? History.unlock(url, password: UUID().uuidString)) == nil)
    var damaged = encrypted
    damaged[damaged.count - 1] ^= 1
    precondition((try? History.open(damaged, key: key)) == nil)
    try JSONEncoder().encode(lesson).write(to: url, options: .atomic)
    let migrated = try History.protectLegacy(url, key: key)
    let reopened = try History.unlock(url, password: password).0
    precondition(
      migrated.entries.count == 4 && reopened.entries.last?.digest == lesson.entries.last?.digest)
    precondition(loaded.entries.first?.digest == lesson.entries[0].digest)
    print("History round trip, stale writer, independent replay and conflicts passed")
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
    precondition(Research.checkJS("throw Error()").contains("accepted"))
    precondition(!Research.checkJS("let = ;").contains("accepted"))
    print("Report, fences, CSV and JS passed")
    let symbols = try SwiftService.inspect("struct Sample {}\nfunc measure() {}")
    print(symbols)
    precondition(symbols.contains("Sample") && symbols.contains("measure"))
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
}

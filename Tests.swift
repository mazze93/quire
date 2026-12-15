import Foundation

@main struct Tests {
  static func main() throws {
    let report = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
    let parts = Research.sections(report)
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
}

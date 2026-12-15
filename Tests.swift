import Foundation
@main struct Tests {
 static func main() throws {
    let report = try String(contentsOfFile:CommandLine.arguments[1],encoding:.utf8)
    let parts = Research.sections(report)
    precondition(parts.count == 10 && Research.join(parts).utf8.elementsEqual(report.utf8))
    precondition(Research.join(["# A","# B"]) == "# A\n\n# B")
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".csv")
    defer { try? FileManager.default.removeItem(at:temp) }
    try "a,b\n1,2".write(to:temp,atomically:true,encoding:.utf8)
    let table = try Research.evidence(temp)
    precondition(table.contains("| 1 | 2 |") && table.contains("SHA-256"))
    let tricky = "# One\r\n```swift\r\n# comment\r\n```\r\n# Two"
    precondition(Research.sections(tricky).count == 2 && Research.sections(tricky).joined() == tricky)
    let rows = try Research.rows("a,b\r\n\"a,b\",\"c\"\"d\ne\"\r\n",separator:",")
    precondition(rows == [["a","b"],["a,b","c\"d\ne"]])
    precondition((try? Research.rows("a,b\n1",separator:",")) == nil)
    precondition((try? Research.rows("a,b\n1,\"x",separator:",")) == nil)
    precondition(Research.table([["a|b"]]).contains("&#124;"))
    precondition(Research.checkJS("throw Error()").contains("accepted"))
    precondition(!Research.checkJS("let = ;").contains("accepted"))
    print("Report, fences, CSV and JS passed")
    let symbols = try SwiftService.inspect("struct Sample {}\nfunc measure() {}")
    print(symbols)
    precondition(symbols.contains("Sample") && symbols.contains("measure"))
 }
}

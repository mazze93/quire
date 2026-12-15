import Foundation
import PDFKit

@main struct Proof {
  static func main() throws {
    let source = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
    let data = try Press.pdf(source, theme: Palette.styles[0])
    guard let doc = PDFDocument(data: data), let outline = doc.outlineRoot,
      outline.numberOfChildren == 11, doc.pageCount >= 11,
      (doc.string?.count ?? 0) > 500
    else { throw Research.Problem("Invalid PDF") }
    for i in 0..<outline.numberOfChildren {
      precondition(outline.child(at: i)?.destination?.page != nil)
    }
    print(
      "Pages", doc.pageCount, "bookmarks", outline.numberOfChildren, "extracted characters",
      doc.string?.count ?? 0)
    try data.write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
  }
}

import CryptoKit
import Foundation

@main struct Journal {
  static func main() throws {
    let args = CommandLine.arguments
    let url = URL(fileURLWithPath: "docs/journal/SESSION.md")
    let source = try String(contentsOf: url, encoding: .utf8)
    var chapters = Research.sections(source)
    guard Research.join(chapters).utf8.elementsEqual(source.utf8) else {
      throw Research.Problem("Lossy chapter split")
    }
    if args.count == 2 && args[1] == "append" {
      let input = FileHandle.standardInput.readDataToEndOfFile()
      guard let entry = String(data: input, encoding: .utf8), entry.hasPrefix("# "),
        !source.contains(entry)
      else { throw Research.Problem("Expected a new chapter") }
      chapters.append(entry)
      try Research.join(chapters).write(to: url, atomically: true, encoding: .utf8)
    } else {
      let bytes = FileHandle.standardInput.readDataToEndOfFile()
      let sample = String(decoding: bytes, as: UTF8.self)
      let pieces = Research.sections(sample)
      guard Research.join(pieces).utf8.elementsEqual(bytes) else {
        throw Research.Problem("Lossy snapshot")
      }
      let record: [String: Any] = [
        "parts": pieces,
        "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
      ]
      FileHandle.standardOutput.write(
        try JSONSerialization.data(withJSONObject: record, options: .sortedKeys))
    }
  }
}

import Foundation

/// Cite and recheck sources from the command line with the app's own citation code.
///   sources cite FILE ROW          print a marker and its footnote
///   sources check MANUSCRIPT DIR   compare every row citation with the files in DIR
@main struct Sources {
  static func main() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    switch args.first {
    case "cite" where args.count == 3:
      let citation = try SourceFile(URL(fileURLWithPath: args[1])).citation(row: Int(args[2]))
      print("[^\(citation.key)]\n\n\(citation.definition)")
    case "check" where args.count == 3:
      let text = try String(contentsOfFile: args[1], encoding: .utf8)
      let folder = URL(fileURLWithPath: args[2])
      let cited = Research.citations(Research.sections(text))
      var stale = 0
      for item in cited {
        let url = folder.appendingPathComponent(item.citation.file)
        let finding = (try? SourceFile(url))?.recheck(item.citation)
        guard finding != .same || item.claim.isEmpty else { continue }
        stale += 1
        print("STALE", item.citation.file, "row", item.citation.row ?? 0)
        print("  finding:", finding.map { "\($0)" } ?? "file not found")
        print("  claim:", item.claim.isEmpty ? "no passage refers to this footnote" : item.claim)
      }
      let missing = History.missingSources(text)
      for key in missing { print("UNDEFINED", key) }
      print("Sources:", cited.count, "cited,", stale + missing.count, "need review")
      if stale + missing.count > 0 { exit(1) }
    default:
      print("Usage: sources cite FILE ROW | sources check MANUSCRIPT DIR")
      exit(2)
    }
  }
}

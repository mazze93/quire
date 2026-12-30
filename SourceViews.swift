import SwiftUI

/// The selection a source will support, captured before the file picker takes focus.
struct Claim {
  let section: Int
  let text: String
  let range: Range<String.Index>
  var words: String { String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Choose the row that supports a claim, with its values in view.
struct RowPicker: View {
  let claim: Claim
  let file: SourceFile
  let palette: Palette
  let cite: (Int?) -> Void
  @State private var search = ""

  var body: some View {
    let rows = file.rows ?? []
    let shown = rows.indices.dropFirst().filter { n in
      search.isEmpty || rows[n].contains { $0.localizedCaseInsensitiveContains(search) }
    }
    VStack(alignment: .leading, spacing: 12) {
      Text(verbatim: "“" + claim.words + "”").font(.custom(palette.font, size: palette.size))
        .lineLimit(3)
      Text(verbatim: file.name).font(.caption.monospaced())
      if rows.count > 1 {
        TextField("Find a row", text: $search).textFieldStyle(.roundedBorder)
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown), id: \.self) { n in
              Button {
                cite(n + 1)
              } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                  Text("\(n + 1)").font(.caption.monospaced()).frame(width: 40, alignment: .trailing)
                    .foregroundStyle(palette.tint)
                  Text(
                    verbatim: zip(rows[0], rows[n]).map { $0 + ": " + $1 }.joined(separator: "  ·  ")
                  ).multilineTextAlignment(.leading)
                  Spacer(minLength: 0)
                }.padding(.vertical, 9).contentShape(Rectangle())
              }.buttonStyle(.plain).accessibilityIdentifier("row-\(n + 1)")
              Divider()
            }
          }
        }
        Text("Row numbers count the header as row 1. The footnote records this row’s values.")
          .font(.caption)
      } else {
        Text("Quire can list rows from UTF-8 CSV and TSV files up to 250 KB.").font(.caption)
        Spacer()
      }
      Button("Cite the whole file") { cite(nil) }
    }.padding()
  }
}

/// Compare a new copy of a source with every claim that cites it.
struct SourceCheck: View {
  let file: SourceFile
  let cited: [Research.Cited]
  let palette: Palette
  let open: (Research.Cited) -> Void
  let accept: (Research.Cited, Citation) -> Void

  private func describe(_ finding: SourceFile.Finding, _ item: Research.Cited) -> (
    String, String, Bool
  ) {
    switch finding {
    case .same:
      return item.citation.digest == file.digest
        ? ("Unchanged", "checkmark.circle", false)
        : ("The file changed. This row did not.", "checkmark.circle", false)
    case .moved(let row): return ("Same values, now in row \(row)", "arrow.up.arrow.down", false)
    case .changed(let row, _):
      return ("Values changed in row \(row). Review this claim.", "exclamationmark.triangle", true)
    case .missing:
      return (
        "The cited row cannot be identified. Review this claim.", "exclamationmark.triangle", true
      )
    case .unrecorded:
      return (
        "The file changed. This footnote records no row values to compare.",
        "exclamationmark.triangle", true
      )
    }
  }
  private func replacement(_ finding: SourceFile.Finding, _ item: Research.Cited) -> Citation? {
    switch finding {
    case .same where item.citation.digest == file.digest: return nil
    case .same: return try? file.citation(row: item.citation.row, key: item.citation.key)
    case .moved(let row), .changed(let row, _):
      return try? file.citation(row: row, key: item.citation.key)
    case .missing, .unrecorded: return nil
    }
  }

  var body: some View {
    let results = cited.map { ($0, file.recheck($0.citation)) }
      .sorted { describe($0.1, $0.0).2 && !describe($1.1, $1.0).2 }
    let flagged = results.filter { describe($0.1, $0.0).2 }.count
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Text(
          flagged == 0
            ? "No claims need review" : flagged == 1 ? "1 claim needs review" : "\(flagged) claims need review"
        ).font(.title2).accessibilityIdentifier("review-count")
        Text(verbatim: file.name).font(.caption.monospaced())
        ForEach(results, id: \.0.id) { item, finding in
          let (label, symbol, warn) = describe(finding, item)
          VStack(alignment: .leading, spacing: 10) {
            Label(label, systemImage: symbol).foregroundStyle(warn ? palette.tint : palette.inkColor)
              .font(.callout.weight(warn ? .semibold : .regular))
            Text(
              verbatim: item.claim.isEmpty
                ? "No passage refers to this footnote."
                : item.claim.replacingOccurrences(of: "[^\(item.citation.key)]", with: " ▸")
            ).font(.custom(palette.font, size: palette.size)).textSelection(.enabled)
            if case .changed(_, let changes) = finding {
              ForEach(changes, id: \.name) { change in
                HStack(alignment: .firstTextBaseline) {
                  Text(verbatim: change.name).bold()
                  Text(verbatim: change.before).strikethrough()
                  Image(systemName: "arrow.right").accessibilityLabel("is now")
                  Text(verbatim: change.after ?? "column missing")
                }.font(.callout)
              }
            }
            HStack {
              Button("Open passage") { open(item) }
              if let next = replacement(finding, item) {
                Button("Update footnote") { accept(item, next) }
              }
            }
          }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background((warn ? palette.tint : palette.inkColor).opacity(0.06))
        }
        Text("Updating a footnote records the new values. Your sentence stays as written.")
          .font(.caption)
      }.padding()
    }
  }
}

import SwiftUI

struct HistoryInspector: View {
  let source: String
  let document: URL?
  let p: Palette
  var identify: () throws -> UUID = { throw Research.Problem("Save the document first.") }
  let compare: (String) -> Void
  @State var example = false
  @State var cursor = 0
  @State var skip: Int?
  @State private var key: History.Key?
  @State private var password = ""
  @State private var confirmation = ""
  @State private var existing = false
  @State private var legacy = false
  @State private var lockError = ""
  /// An archive from a build before 0.2, still at its path-based location.
  @State private var earlier: URL?
  @State private var changing = false
  @State private var working = false

  /// Deriving a key takes a noticeable moment, so it runs away from the interface.
  private func work(_ action: @escaping @Sendable () throws -> (History, History.Key)) {
    working = true
    lockError = ""
    Task { @MainActor in
      defer { working = false }
      do {
        let result = try await Task.detached(operation: action).value
        (saved, key) = result
        (password, confirmation) = ("", "")
        (existing, changing) = (true, false)
        earlier = nil
        reset()
      } catch {
        lockError =
          error is Research.Problem
          ? error.localizedDescription
          : "Cannot open history. Check the passphrase and archive."
      }
    }
  }

  func unlockHistory() {
    do {
      let id = try identify()
      let url = try Records.standard.history(id)
      let password = password
      let creating = creating
      guard !creating || password == confirmation else {
        throw Research.Problem("Passphrases differ.")
      }
      if changing, let key {
        let saved = saved
        work { (saved, try saved.changePassphrase(url, from: key, to: password)) }
      } else if let earlier {
        work { try History.upgrade(earlier, to: url, password: password, document: id) }
      } else if existing {
        work { try History.unlock(url, password: password, document: id) }
      } else {
        work { (History(), try History.Key.create(password, document: id)) }
      }
    } catch { lockError = error.localizedDescription }
  }

  private var creating: Bool { changing || legacy || !existing }

  /// Look without claiming. Opening the inspector must not mark a file.
  private func locate() throws {
    guard let document else { return }
    let records = try Records.standard
    if case .known(let id) = records.match(document) {
      existing = FileManager.default.fileExists(atPath: records.history(id).path)
    }
    let old = try History.legacyLocation(document)
    if !existing, FileManager.default.fileExists(atPath: old.path) {
      earlier = old
      existing = true
      legacy = try History.isPlaintext(old)
    }
  }

  var lockView: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label(
        changing
          ? "Change passphrase"
          : legacy
            ? "Protect existing plaintext history"
            : creating ? "Protect new history" : "Unlock history", systemImage: "lock"
      )
      .font(.headline)
      if creating {
        Text(
          changing
            ? "Quire seals the history again with a new key. Older backups still open with the old passphrase."
            : legacy
            ? "Replace the local plaintext archive with an encrypted copy. Older backups may still contain text. Lost passphrases cannot be recovered."
            : "Choose a unique passphrase of at least 12 characters. Keep it safe. There is no recovery. The Markdown file stays readable."
        ).font(.caption)
      } else if earlier != nil {
        Text("Unlocking moves this history to the current format and checks it before removing the old file.")
          .font(.caption)
      }
      SecureField("History passphrase", text: $password)
      if creating { SecureField("Confirm passphrase", text: $confirmation) }
      if !lockError.isEmpty { Text(lockError).foregroundStyle(p.tint) }
      HStack {
        Button(
          legacy ? "Encrypt existing history" : creating ? "Set passphrase" : "Unlock",
          action: unlockHistory
        )
        .disabled(working || password.isEmpty || (creating && confirmation.isEmpty))
        if changing {
          Button("Cancel") {
            changing = false
            (password, confirmation, lockError) = ("", "", "")
          }.disabled(working)
        }
        if working { ProgressView().controlSize(.small) }
      }
    }
  }
  @State private var saved = History()
  @State private var reason = ""
  @State private var problem = ""
  @State var reveal = false

  var entries: [History.Entry] {
    if example { return History.lesson.entries }
    var list = saved.entries
    if list.last?.source.utf8.elementsEqual(source.utf8) != true {
      list.append(.init(decision: "Working manuscript", source: source))
    }
    return list
  }

  func reset() {
    cursor = entries.count - 1
    skip = nil
    reveal = false
  }

  func eyebrow(_ label: String) -> some View {
    Text(label).font(.system(size: 10, weight: .semibold, design: .monospaced))
      .tracking(1.4).foregroundStyle(p.tint)
  }

  var body: some View {
    let list = entries
    let i = min(cursor, list.count - 1)
    VStack(spacing: 0) {
      HStack {
        eyebrow(example ? "CLASS CLOSURE  /  EXAMPLE" : "MANUSCRIPT  /  LOCAL")
        Spacer()
        Button(example ? "My history" : "Try example") {
          example.toggle()
          reset()
        }
      }.buttonStyle(.borderless).padding(18)
      Divider()
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 0) {
          ScrollView { timeline(list, i) }.frame(width: 225).background(p.tint.opacity(0.04))
          Divider()
          ScrollView { reading(list, i) }.frame(minWidth: 390)
        }
        ScrollView {
          timeline(list, i)
          Divider()
          reading(list, i)
        }
      }
      if !example {
        Divider()
        VStack(alignment: .leading, spacing: 6) {
          if document != nil && problem.isEmpty && (key == nil || changing) {
            lockView
          } else if let key, document != nil && problem.isEmpty {
            HStack {
              TextField("What changed, and why?", text: $reason)
              Button("Save checkpoint") {
                do {
                  try saved.save(
                    .init(decision: reason, source: source),
                    to: Records.standard.history(key.document), key: key)
                  existing = true
                  reason = ""
                  reset()
                } catch { problem = error.localizedDescription }
              }.disabled(
                reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  || saved.entries.last?.source.utf8.elementsEqual(source.utf8) == true)
            }
            HStack {
              Text(
                "Encrypted history stays on this device and follows this file when it moves. Closing the inspector locks it."
              )
              Spacer()
              Button("Change passphrase…") { changing = true }.buttonStyle(.borderless)
                .disabled(saved.entries.isEmpty)
            }.font(.caption)
          } else {
            Text(problem.isEmpty ? "Save your document to begin recording checkpoints." : problem)
          }
        }.padding(16)
      }
    }.foregroundStyle(p.inkColor).background(p.paperColor).tint(p.tint)
      .preferredColorScheme(p.darkPaper ? .dark : .light)
      .onAppear {
        if example { return }
        do {
          try locate()
        } catch { problem = error.localizedDescription }
        reset()
      }
  }

  func timeline(_ list: [History.Entry], _ i: Int) -> some View {
    LazyVStack(alignment: .leading, spacing: 0) {
      eyebrow("DECISIONS").padding(.bottom, 14)
      ForEach(list.indices, id: \.self) { n in
        Button {
          cursor = n
          reveal = false
        } label: {
          HStack(spacing: 10) {
            Canvas { context, size in
              let y = size.height / 2
              let x: CGFloat = 8
              let center = CGPoint(x: x, y: y)
              var track = Path()
              track.move(to: CGPoint(x: x, y: n == 0 ? y : 0))
              track.addLine(to: CGPoint(x: x, y: n == list.count - 1 ? y : size.height))
              context.stroke(track, with: .color(p.tint.opacity(0.4)), lineWidth: 1)
              if let skip, n >= skip {
                var branch = Path()
                branch.move(to: CGPoint(x: n == skip ? x : 24, y: 0))
                branch.addCurve(
                  to: CGPoint(x: 24, y: y),
                  control1: CGPoint(x: n == skip ? x : 24, y: y * 0.55),
                  control2: CGPoint(x: 24, y: y * 0.45))
                if n < list.count - 1 { branch.addLine(to: CGPoint(x: 24, y: size.height)) }
                context.stroke(branch, with: .color(p.tint), lineWidth: 1.6)
                context.fill(
                  Path(ellipseIn: CGRect(x: 21, y: y - 3, width: 6, height: 6)),
                  with: .color(p.tint))
              }
              let node = Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
              context.fill(node, with: .color(n == skip ? p.paperColor : p.tint))
              context.stroke(node, with: .color(p.tint), lineWidth: 1)
              if n == i {
                let point = (skip ?? list.count) <= n ? CGPoint(x: 24, y: y) : center
                context.stroke(
                  Path(ellipseIn: CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14)),
                  with: .color(p.tint), lineWidth: 1.3)
              }
            }.frame(width: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
              eyebrow(String(format: "%02d", n + 1) + (n == skip ? "   OMITTED" : ""))
              Text(list[n].decision).font(.system(size: 14, weight: n == i ? .semibold : .regular))
                .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
            }.padding(.vertical, 12)
            Spacer(minLength: 0)
          }.padding(.horizontal, 6).background(
            p.tint.opacity(n == i ? 0.11 : 0), in: RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain)
      }
    }.padding(16)
  }

  func reading(_ list: [History.Entry], _ i: Int) -> some View {
    let result = History(entries: list).replay(to: i, omitting: skip)
    let hashes = Research.receipts(result.source)
    let missing = History.missingSources(result.source)
    let original = list[i].source
    let comparing = skip.map { $0 <= i } ?? false
    let patch = History.Patch(comparing ? original : list[max(0, i - 1)].source, result.source)
    return VStack(alignment: .leading, spacing: 16) {
      HStack {
        Button {
          cursor = i - 1
          reveal = false
        } label: {
          Image(systemName: "chevron.left")
        }
        .disabled(i == 0).accessibilityLabel("Previous revision")
        eyebrow(String(format: "%02d  /  %02d", i + 1, list.count))
        Button {
          cursor = i + 1
          reveal = false
        } label: {
          Image(systemName: "chevron.right")
        }
        .disabled(i + 1 == list.count).accessibilityLabel("Next revision")
        Spacer()
        if skip != nil {
          Button("Restore reading") { skip = nil }
        } else if i > 0 {
          Button("Omit this edit") { skip = i }
        }
      }
      .buttonStyle(.borderless)
      Text(list[i].decision).font(.system(size: 26, weight: .medium, design: .serif))
      if let skip {
        eyebrow("WITHOUT  ·  " + list[skip].decision.uppercased())
        if let stop = result.blocked {
          Label(
            "Stopped before step \(stop+1). Its lines depend on the omitted span. Showing the last safe reading.",
            systemImage: "exclamationmark.triangle")
        } else if !comparing {
          Text("The omitted step is still ahead.")
        }
      }
      if !missing.isEmpty {
        Label(
          "Missing source definitions · " + missing.joined(separator: ", "),
          systemImage: "exclamationmark.triangle"
        )
        .foregroundStyle(p.tint)
      }
      if i == 0 && list.count == 1 {
        Text(
          "Save a starting point, edit the manuscript, then return here to compare the two readings."
        ).font(.callout)
      }
      if i == 0 {
        Text(verbatim: String(result.source.prefix(320))).font(.custom(p.font, size: p.size))
          .lineLimit(5)
      }
      if i > 0 && result.blocked == nil {
        excerpt(comparing ? "RECORDED" : "BEFORE", patch.before, false)
        excerpt(comparing ? "ALTERNATE" : "AFTER", patch.after, true)
      }
      Divider()
      DisclosureGroup(
        "Evidence  ·  \(hashes.count) \(hashes.count == 1 ? "receipt" : "receipts")",
        isExpanded: $reveal
      ) {
        if hashes.isEmpty {
          Text("Cite a file or import an evidence table to record its fingerprint.").font(.caption)
        }
        ForEach(hashes.indices, id: \.self) { n in
          let hash = hashes[n]
          VStack(alignment: .leading, spacing: 6) {
            if let line = result.source.split(whereSeparator: \.isNewline).first(where: {
              $0.contains(hash)
            }) {
              Text(String(line).replacingOccurrences(of: hash, with: "")).font(.caption)
            }
            eyebrow("RECORDED STEPS  /  FILLED WHEN PRESENT")
            ScrollView(.horizontal) {
              HStack(spacing: 0) {
                ForEach(list.indices, id: \.self) { step in
                  let present = Research.receipts(list[step].source).contains(hash)
                  Button {
                    cursor = step
                    skip = nil
                    reveal = true
                  } label: {
                    VStack(spacing: 4) {
                      ZStack {
                        Rectangle().frame(height: 1).opacity(0.35)
                        Circle().fill(present ? p.tint : p.paperColor)
                          .overlay(Circle().stroke(p.tint, lineWidth: 1))
                          .frame(width: 10, height: 10)
                      }.frame(height: 14)
                      Text(String(format: "%02d", step + 1)).font(.caption.monospaced())
                    }.frame(width: 42, height: 44)
                  }.buttonStyle(.plain).foregroundStyle(p.tint)
                    .accessibilityLabel(
                      "Recorded step \(step+1), receipt \(present ? "present" : "absent")")
                }
              }
            }
            Text(hash).font(.caption.monospaced()).textSelection(.enabled)
            Button("Compare with file…") { compare(hash) }
          }.padding(.vertical, 8)
        }
      }
      DisclosureGroup("Read full text") {
        Text(verbatim: result.source).textSelection(.enabled).frame(
          maxWidth: .infinity, alignment: .leading
        ).padding(.top, 10)
      }
      DisclosureGroup("Snapshot SHA-256") {
        Text(History.digest(result.source)).font(.caption.monospaced()).textSelection(.enabled)
      }
    }.padding(22)
  }

  func excerpt(_ title: String, _ lines: [String], _ accent: Bool) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      eyebrow(title)
      Text(verbatim: lines.isEmpty ? "—" : lines.joined().trimmingCharacters(in: .newlines))
        .font(.custom(p.font, size: p.size)).lineSpacing(4).textSelection(.enabled)
    }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
      .background((accent ? p.tint : p.inkColor).opacity(0.055))
      .overlay(alignment: .leading) {
        Rectangle().fill(accent ? p.tint : p.inkColor.opacity(0.3)).frame(width: 2)
      }
  }
}

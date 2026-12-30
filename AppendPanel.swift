import SwiftUI

/// Read the manuscript and compose its continuation. The draft survives a closed window.
struct AppendPanel: View {
  let text: String
  let destination: String
  let position: Int
  let atEnd: Bool
  let palette: Palette
  /// Changes whenever the writer asks to return to the end.
  let request: Int
  let status: String
  @Binding var pending: String
  let goToEnd: () -> Void
  let commit: () -> Void
  /// Present while the last change was an append. The draft field keeps its own undo history, so
  /// an empty field would otherwise swallow the command.
  let undoAppend: (() -> Void)?
  @FocusState private var composing: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label("Append only", systemImage: "lock.fill").font(.headline)
        Spacer()
        Button("Go to end", action: goToEnd)
      }.padding()
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          Text(palette.manuscript(text)).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(22)
          Color.clear.frame(height: 1).id("tail")
        }
        .onAppear {
          proxy.scrollTo("tail", anchor: .bottom)
          composing = true
        }
        .onChange(of: request) {
          proxy.scrollTo("tail", anchor: .bottom)
          composing = true
        }
        .onChange(of: position) { proxy.scrollTo("tail", anchor: atEnd ? .bottom : .top) }
        .onChange(of: text) { proxy.scrollTo("tail", anchor: .bottom) }
        .onChange(of: composing) { if composing { proxy.scrollTo("tail", anchor: .bottom) } }
      }
      Divider()
      VStack(alignment: .leading, spacing: 10) {
        Text("Append to the end of " + destination).font(.caption).bold()
        TextField("Continue the last line…", text: $pending, axis: .vertical)
          .lineLimit(1...6).textFieldStyle(.roundedBorder)
          .foregroundStyle(.primary).focused($composing).autocorrectionDisabled()
          .accessibilityIdentifier("append-draft")
        HStack {
          Text(pending.isEmpty ? "Return adds a line break" : status).font(.caption)
          Spacer()
          if !pending.isEmpty {
            Button("Clear") { pending = "" }
          } else if let undoAppend {
            Button("Undo append", action: undoAppend).keyboardShortcut("z", modifiers: .command)
          }
          Button("Append", action: commit)
            .keyboardShortcut(.return, modifiers: .command)
            .buttonStyle(.borderedProminent).disabled(pending.isEmpty)
        }
      }.padding()
    }
  }
}

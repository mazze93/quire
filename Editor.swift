import SwiftUI

#if os(macOS)
  typealias EditorColor = NSColor
  typealias EditorFont = NSFont
  typealias EditorDelegate = NSTextViewDelegate
  typealias EditorText = NSTextView

  extension NSTextView {
    fileprivate var source: String {
      get { string }
      set { string = newValue }
    }
    fileprivate var caret: NSRange {
      get { selectedRange() }
      set { setSelectedRange(newValue) }
    }
    fileprivate var composing: Bool { hasMarkedText() }
    fileprivate var storage: NSTextStorage? { textStorage }
  }
#else
  typealias EditorColor = UIColor
  typealias EditorFont = UIFont
  typealias EditorDelegate = UITextViewDelegate
  typealias EditorText = UITextView

  extension UITextView {
    fileprivate var source: String {
      get { text }
      set { text = newValue }
    }
    fileprivate var caret: NSRange {
      get { selectedRange }
      set { selectedRange = newValue }
    }
    fileprivate var composing: Bool { markedTextRange != nil }
    fileprivate var storage: NSTextStorage? { textStorage }
  }

  /// The undo gesture and Command-Z reach the first responder's undo manager. Pass them on to the
  /// document and drop the text view's own steps, which would outlive the view.
  final class DocumentUndo: UndoManager {
    weak var document: UndoManager?
    override init() {
      super.init()
      disableUndoRegistration()
    }
    override var canUndo: Bool { document?.canUndo ?? false }
    override var canRedo: Bool { document?.canRedo ?? false }
    override var isUndoing: Bool { document?.isUndoing ?? false }
    override var isRedoing: Bool { document?.isRedoing ?? false }
    override var undoActionName: String { document?.undoActionName ?? "" }
    override var redoActionName: String { document?.redoActionName ?? "" }
    override func undo() { document?.undo() }
    override func undoNestedGroup() { document?.undo() }
    override func redo() { document?.redo() }
  }

  final class DocumentTextView: UITextView {
    let steps = DocumentUndo()
    override var undoManager: UndoManager? { steps }
  }
#endif

/// Keep the native text view in charge of selection and text input. Undo belongs to the document:
/// a view discarded with its chapter would leave the undo stack pointing at it. SwiftUI supplies
/// chapter changes. Styling only touches storage attributes.
@MainActor struct ManuscriptView {
  var text: String
  @Binding var selected: NSRange
  var palette: Palette
  var plain: Bool
  var undoManager: UndoManager?
  let edit: (String, String) -> Void
  @Binding var jump: Jump?

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  private func fill(_ view: EditorText, _ coordinator: Coordinator) {
    view.source = text
    view.delegate = coordinator
    coordinator.decorate(view)
    // Wait for layout, or the scroll has no line to reach.
    DispatchQueue.main.async { coordinator.follow(view) }
  }

  private func refresh(_ view: EditorText, _ coordinator: Coordinator) {
    let themeChanged = coordinator.owner.palette != palette || coordinator.owner.plain != plain
    coordinator.owner = self
    guard !view.composing else { return }
    let changed = !view.source.utf8.elementsEqual(text.utf8)
    if changed {
      let previous = view.caret
      coordinator.syncing = true
      view.source = text
      view.caret = NSRange(location: min(previous.location, view.source.utf16.count), length: 0)
      coordinator.syncing = false
    }
    if changed || themeChanged { coordinator.decorate(view) }
    if jump != nil { DispatchQueue.main.async { coordinator.follow(view) } }
  }

  @MainActor final class Coordinator: NSObject, EditorDelegate {
    var owner: ManuscriptView
    var syncing = false
    private var run = TypingRun()
    private var changing = false
    init(_ owner: ManuscriptView) { self.owner = owner }

    func follow(_ view: EditorText) {
      guard let jump = owner.jump, NSMaxRange(jump.range) <= view.source.utf16.count
      else { return }
      owner.jump = nil
      view.caret = jump.range
      view.scrollRangeToVisible(jump.range)
      #if os(macOS)
        view.window?.makeFirstResponder(view)
      #else
        // Undo keeps the keyboard. Choosing a heading should not raise it.
        if jump.typing { view.becomeFirstResponder() }
      #endif
    }

    private func change(_ range: NSRange, _ replacement: String) {
      run.change(range, replacement)
      changing = true
    }
    private func changed(_ view: EditorText) {
      changing = false
      guard !syncing else { return }
      owner.edit(view.source, run.id)
      if !view.composing { decorate(view) }
      owner.selected = view.caret
    }
    private func moved(_ view: EditorText) {
      guard !syncing else { return }
      if !changing { run.end() }
      owner.selected = view.caret
    }

    #if os(macOS)
      func textView(
        _ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?
      ) -> Bool {
        if let replacementString { change(range, replacementString) }
        return true
      }
      func textDidChange(_ notification: Notification) {
        if let view = notification.object as? NSTextView { changed(view) }
      }
      func textViewDidChangeSelection(_ notification: Notification) {
        if let view = notification.object as? NSTextView { moved(view) }
      }
    #else
      func textView(
        _ view: UITextView, shouldChangeTextIn range: NSRange, replacementText: String
      ) -> Bool {
        change(range, replacementText)
        return true
      }
      func textViewDidChange(_ view: UITextView) { changed(view) }
      func textViewDidChangeSelection(_ view: UITextView) { moved(view) }
    #endif

    private func font(_ scale: Double = 1, bold: Bool = false, italic: Bool = false) -> EditorFont {
      let size = owner.palette.size * scale
      let plain = EditorFont(name: owner.palette.font, size: size) ?? .systemFont(ofSize: size)
      guard bold || italic else { return plain }
      #if os(macOS)
        let traits = plain.fontDescriptor.symbolicTraits.union(bold ? .bold : .italic)
        return NSFont(descriptor: plain.fontDescriptor.withSymbolicTraits(traits), size: size)
          ?? plain
      #else
        let traits = plain.fontDescriptor.symbolicTraits.union(bold ? .traitBold : .traitItalic)
        return plain.fontDescriptor.withSymbolicTraits(traits)
          .map { UIFont(descriptor: $0, size: size) } ?? plain
      #endif
    }
    private func code(_ scale: Double) -> EditorFont {
      .monospacedSystemFont(ofSize: owner.palette.size * scale, weight: .regular)
    }

    func decorate(_ view: EditorText) {
      guard let storage = view.storage else { return }
      syncing = true
      defer { syncing = false }
      let p = owner.palette
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineSpacing = p.leading
      let ink = EditorColor(p.inkColor)
      let tint = EditorColor(p.tint)
      let base: [NSAttributedString.Key: Any] = [
        .font: font(), .foregroundColor: ink, .paragraphStyle: paragraph,
      ]
      #if os(macOS)
        view.insertionPointColor = ink
      #else
        view.tintColor = tint
      #endif
      storage.beginEditing()
      storage.setAttributes(base, range: NSRange(location: 0, length: storage.length))
      if !owner.plain {
        let string = view.source as NSString
        var fence = ""
        string.enumerateSubstrings(
          in: NSRange(location: 0, length: string.length), options: .byLines
        ) { line, span, _, _ in
          guard let line else { return }
          if Research.fenceBoundary(line, &fence) || !fence.isEmpty || line.hasPrefix("|") {
            storage.addAttribute(.font, value: self.code(Palette.codeScale), range: span)
          } else if let level = Research.headingLevel(line) {
            storage.addAttribute(
              .font, value: self.font(Palette.headingScale(level)), range: span)
            storage.addAttributes(
              [.font: self.code(Palette.markerScale), .foregroundColor: tint],
              range: NSRange(location: span.location, length: level))
          } else if line.hasPrefix("[^") || line.hasPrefix("> ") {
            storage.addAttributes(
              [.font: self.font(0.95, italic: true), .foregroundColor: tint], range: span)
          } else {
            for match in line.matches(of: #/\*\*[^*]+\*\*/#) {
              let place = NSRange(match.range, in: line)
              storage.addAttribute(
                .font, value: self.font(bold: true),
                range: NSRange(location: span.location + place.location, length: place.length))
            }
          }
        }
      }
      storage.endEditing()
      view.typingAttributes = base
    }
  }
}

#if os(macOS)
  extension ManuscriptView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSScrollView {
      let scroll = NSTextView.scrollableTextView()
      let view = scroll.documentView as! NSTextView
      scroll.drawsBackground = false
      view.drawsBackground = false
      view.isRichText = false
      view.allowsUndo = false
      view.isAutomaticSpellingCorrectionEnabled = false
      view.isAutomaticQuoteSubstitutionEnabled = false
      view.isAutomaticDashSubstitutionEnabled = false
      fill(view, context.coordinator)
      return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
      if let view = scroll.documentView as? NSTextView { refresh(view, context.coordinator) }
    }
  }
#else
  extension ManuscriptView: UIViewRepresentable {
    func makeUIView(context: Context) -> DocumentTextView {
      let view = DocumentTextView(frame: .zero, textContainer: nil)
      view.backgroundColor = .clear
      view.autocorrectionType = .no
      view.smartQuotesType = .no
      view.smartDashesType = .no
      view.smartInsertDeleteType = .no
      view.keyboardDismissMode = .interactive
      view.steps.document = undoManager
      fill(view, context.coordinator)
      return view
    }
    func updateUIView(_ view: DocumentTextView, context: Context) {
      view.steps.document = undoManager
      refresh(view, context.coordinator)
    }
  }
#endif

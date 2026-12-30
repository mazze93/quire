import AppKit
import SwiftUI

/// Drive the real document window from inside the process. Built only by scripts/trial.sh.
/// It uses AppKit's text input and undo paths, so it needs no screen control permission.
///
/// A verdict counts only when the harness can vouch for itself. Anything that could have
/// influenced the run from outside makes it INCONCLUSIVE, never a pass or a failure.
@MainActor enum Trial {
  /// Stamped into the bundle when it is built, so a log cannot come from another build.
  private static func stamp(_ key: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "missing"
  }
  nonisolated static var folder: URL {
    URL(fileURLWithPath: Bundle.main.object(forInfoDictionaryKey: "QuireTrialFolder") as! String)
  }
  private static var doubts = [String]()
  struct Hooks {
    let go: (Int) -> Void
    let parts: () -> [String]
    let pending: () -> String
    let compose: (String) -> Void
    let commit: () -> Void
  }
  static var hooks: Hooks?
  private static var started = false
  private static var failures = 0

  static func attach(_ hooks: Hooks) {
    self.hooks = hooks
    guard !started else { return }
    started = true
    print("STAMP", stamp("QuireTrialRun"), stamp("QuireTrialSource"))
    fflush(stdout)
    // A planted bug may take the app down. Log where and leave, so macOS has no crash to report.
    for number in [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT] {
      signal(number) { _ in
        let text: StaticString = "CRASHED\n"
        write(STDOUT_FILENO, text.utf8Start, text.utf8CodeUnitCount)
        var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 24)
        backtrace_symbols_fd(&frames, backtrace(&frames, 24), STDOUT_FILENO)
        _exit(3)
      }
    }
    // A person clicking or typing in this window would change the result.
    NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) {
      doubts.append("someone used the trial window")
      return $0
    }
    Task { @MainActor in
      do { try await run() } catch { report("trial stopped: \(error.localizedDescription)", false) }
      for doubt in Set(doubts) { print("DOUBT", doubt) }
      let verdict = !doubts.isEmpty ? "INCONCLUSIVE" : failures == 0 ? "PASSED" : "FAILED"
      print("TRIAL", verdict, stamp("QuireTrialRun"))
      fflush(stdout)
      exit(0)
    }
  }
  /// Compare exact text, and on failure show where it differs.
  private static func same(_ name: String, _ expected: String) {
    let actual = text
    let passed = actual.utf8.elementsEqual(expected.utf8)
    report(name, passed)
    if !passed {
      let start = zip(actual, expected).prefix { $0 == $1 }.count
      print("      expected", expected.dropFirst(max(0, start - 12)).prefix(48).debugDescription)
      print("      found   ", actual.dropFirst(max(0, start - 12)).prefix(48).debugDescription)
    }
  }
  private static func report(_ name: String, _ passed: Bool) {
    if !passed { failures += 1 }
    print((passed ? "ok    " : "FAIL  ") + name)
    fflush(stdout)
  }
  private static func settle(_ seconds: Double = 0.6) async {
    // AppKit closes an undo group when it finishes an event. Without one, separate keystrokes
    // would merge here in a way they never do for a person typing.
    let event = NSEvent.otherEvent(
      with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
      windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0)
    NSApp.postEvent(event!, atStart: false)
    try? await Task.sleep(for: .seconds(seconds))
  }
  private static func find(_ view: NSView?) -> NSTextView? {
    guard let view else { return nil }
    if let text = view as? NSTextView, text.isEditable, !text.isFieldEditor,
      text.enclosingScrollView != nil
    {
      return text
    }
    return view.subviews.lazy.compactMap(find).first
  }
  private static var document: NSDocument? { NSDocumentController.shared.documents.first }
  private static var window: NSWindow? { document?.windowControllers.first?.window }
  private static var editor: NSTextView? { find(window?.contentView) }
  private static var text: String { Research.join(hooks!.parts()) }

  private static func type(_ value: String, before word: String) async throws {
    guard let editor else { throw Research.Problem("No editor") }
    editor.window?.makeFirstResponder(editor)
    let place = (editor.string as NSString).range(of: word)
    guard place.location != NSNotFound else { throw Research.Problem("No \(word)") }
    editor.setSelectedRange(NSRange(location: place.location, length: 0))
    for letter in value {
      editor.insertText(String(letter), replacementRange: editor.selectedRange())
      await settle(0.05)
    }
    await settle()
    // Control: every keystroke must have closed its own undo group, as it does for a person.
    if document?.undoManager?.groupingLevel != 0 { doubts.append("undo groups stayed open") }
  }
  /// Offer the key equivalent to the window first and then send the menu's command, which is the
  /// order AppKit uses. Both go straight to the window so other apps can stay in front.
  private static func undo(_ action: String = "undo:") async {
    let shift = action == "redo:"
    let key = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: shift ? [.command, .shift] : .command,
      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window?.windowNumber ?? 0,
      context: nil, characters: shift ? "Z" : "z", charactersIgnoringModifiers: shift ? "Z" : "z",
      isARepeat: false, keyCode: 6)
    if let key, window?.performKeyEquivalent(with: key) == true {
      await settle()
      return
    }
    if !NSApp.sendAction(Selector((action)), to: window, from: nil) {
      doubts.append("no responder for \(action)")
    }
    await settle()
  }

  static func run() async throws {
    await settle(1.5)
    guard let document = NSDocumentController.shared.documents.first, let url = document.fileURL
    else { throw Research.Problem("No document") }
    let original = text
    let parts = hooks!.parts()

    hooks!.go(1)
    await settle()
    try await type("xyz", before: "chapter index")
    report("typing marks the document unsaved", document.hasUnautosavedChanges)
    report("typing stays at the caret", text.contains("A xyzchapter index"))
    report("typing touches nothing else", text.replacingOccurrences(of: "xyz", with: "") == original)
    var steps = 0
    while !text.utf8.elementsEqual(original.utf8), steps < 6 {
      await undo()
      steps += 1
    }
    print("      steps to undo one word:", steps)
    report("one undo returns a typed word", steps == 1 && text.utf8.elementsEqual(original.utf8))
    guard text.utf8.elementsEqual(original.utf8) else { throw Research.Problem("Undo is broken") }

    try await type("one ", before: "chapter index")
    hooks!.go(2)
    await settle()
    try await type("two ", before: "first-level")
    let both = text
    let first = original.replacingOccurrences(of: "A chapter index", with: "A one chapter index")
    report(
      "both chapters edited",
      both == first.replacingOccurrences(of: "A first-level", with: "A two first-level"))
    await undo()
    same("undo reverts the latest chapter first", first)
    await undo()
    same("undo continues into the earlier chapter", original)
    report("undo shows the chapter it changed", editor?.string.contains("A chapter index") == true)
    await undo("redo:")
    await undo("redo:")
    same("redo restores both edits", both)
    await undo()
    await undo()
    same("undo works again after redo", original)
    report("chapters keep their boundaries", hooks!.parts().count == parts.count)

    // Leaving a chapter and coming back must not merge two stretches of typing.
    try await type("p", before: "chapter index")
    hooks!.go(3)
    await settle(0.3)
    hooks!.go(1)
    await settle(0.3)
    try await type("q", before: "chapter index")
    await undo()
    same(
      "separate visits undo separately",
      original.replacingOccurrences(of: "A chapter index", with: "A pchapter index"))
    await undo()
    same("the document returns to its original bytes", original)

    hooks!.compose("An unfinished thought\n")
    await settle()
    document.save(nil)
    await settle(1)
    let id = Records.identifier(url.path).id
    report("the file carries an ID after saving", id != nil)

    let moved = url.deletingLastPathComponent().appendingPathComponent("renamed.md")
    try? FileManager.default.removeItem(at: moved)
    document.close()
    await settle(1)
    try FileManager.default.moveItem(at: url, to: moved)
    hooks = nil
    let (reopened, _) = try await NSDocumentController.shared.openDocument(
      withContentsOf: moved, display: true)
    await settle(2)
    guard hooks != nil else { throw Research.Problem("Reopened document has no window") }
    report("the draft survives close and rename", hooks!.pending() == "An unfinished thought\n")
    same("a draft never enters the manuscript", original)

    let before = text
    hooks!.commit()
    await settle()
    same("append adds the exact draft", (before + "An unfinished thought\n"))
    reopened.save(nil)
    await settle(1)
    let disk = try String(contentsOf: moved, encoding: .utf8)
    report("the appended text reaches the file", disk.utf8.elementsEqual(text.utf8))
    let responder = window?.firstResponder
    print(
      "      first responder", responder.map { "\(Swift.type(of: $0))" } ?? "none",
      "shares the document's undo:", responder?.undoManager === reopened.undoManager,
      "document can undo:", reopened.undoManager?.canUndo ?? false,
      reopened.undoManager?.undoActionName ?? "")
    await undo()
    same("undo removes an append", before)
    report("the ID survives the save", Records.identifier(moved.path).id == id)
  }
}

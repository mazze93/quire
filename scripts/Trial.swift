import SwiftUI

/// Drive the real document window from inside the process. Built only by scripts/trial.sh.
/// It uses the platform's text input and undo paths, so it needs no screen control permission.
///
/// A verdict counts only when the harness can vouch for itself. Anything that could have
/// influenced the run from outside makes it INCONCLUSIVE, never a pass or a failure.
@MainActor enum Trial {
  /// Stamped into the bundle when it is built, so a log cannot come from another build.
  private static func stamp(_ key: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "missing"
  }
  nonisolated static var folder: URL {
    #if os(macOS)
      URL(fileURLWithPath: Bundle.main.object(forInfoDictionaryKey: "QuireTrialFolder") as! String)
    #else
      .applicationSupportDirectory
    #endif
  }
  private static var doubts = [String]()
  struct Hooks {
    let go: (Int) -> Void
    let parts: () -> [String]
    let pending: () -> String
    let compose: (String) -> Void
    let commit: () -> Void
    let url: () -> URL?
    let undoManager: () -> UndoManager?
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
    #if os(macOS)
      // A person clicking or typing in this window would change the result.
      NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) {
        doubts.append("someone used the trial window")
        return $0
      }
    #endif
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
#if os(macOS)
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
  private static func insert(_ letter: String, in editor: NSTextView) {
    editor.insertText(letter, replacementRange: editor.selectedRange())
  }
  private static func focus(_ editor: NSTextView, at place: NSRange) {
    editor.window?.makeFirstResponder(editor)
    editor.setSelectedRange(place)
  }
  private static func content(_ editor: NSTextView) -> String { editor.string }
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
#else
  private static func settle(_ seconds: Double = 0.6) async {
    try? await Task.sleep(for: .seconds(seconds))
  }
  private static func find(_ view: UIView?) -> UITextView? {
    guard let view, !view.isHidden else { return nil }
    if let text = view as? UITextView, text.isEditable { return text }
    return view.subviews.lazy.compactMap(find).first
  }
  private static var window: UIWindow? {
    UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
  }
  private static var editor: UITextView? { find(window) }
  private static func insert(_ letter: String, in editor: UITextView) { editor.insertText(letter) }
  private static func focus(_ editor: UITextView, at place: NSRange) {
    if !editor.becomeFirstResponder() { doubts.append("the editor refused focus") }
    editor.selectedRange = place
  }
  private static func content(_ editor: UITextView) -> String { editor.text }

  /// The undo gesture and a hardware keyboard both reach the first responder's undo manager.
  private static func undo(_ action: String = "undo:") async {
    let manager = editor?.isFirstResponder == true ? editor?.undoManager : hooks?.undoManager()
    if manager == nil { doubts.append("no undo manager for \(action)") }
    if action == "redo:" { manager?.redo() } else { manager?.undo() }
    await settle()
  }
#endif
  private static var text: String { Research.join(hooks!.parts()) }

  private static func type(_ value: String, before word: String) async throws {
    guard let editor else { throw Research.Problem("No editor") }
    let place = (content(editor) as NSString).range(of: word)
    guard place.location != NSNotFound else { throw Research.Problem("No \(word)") }
    focus(editor, at: NSRange(location: place.location, length: 0))
    for letter in value {
      insert(String(letter), in: editor)
      await settle(0.05)
    }
    await settle()
    // Control: every keystroke must have closed its own undo group, as it does for a person.
    if hooks?.undoManager()?.groupingLevel != 0 { doubts.append("undo groups stayed open") }
  }

  static func run() async throws {
    await settle(1.5)
    guard let url = hooks!.url() else { throw Research.Problem("No document") }
    #if os(iOS)
      if url.lastPathComponent == "renamed.md" { return try await reopened(url) }
    #endif
    let original = text
    try await editing(original)
    try await documents(url, original)
  }

  private static func editing(_ original: String) async throws {
    let parts = hooks!.parts()

    hooks!.go(1)
    await settle()
    try await type("xyz", before: "chapter index")
    #if os(macOS)
      report("typing marks the document unsaved", document?.hasUnautosavedChanges == true)
    #endif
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
    report("undo shows the chapter it changed", editor.map(content)?.contains("A chapter index") == true)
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
  }

#if os(macOS)
  private static func documents(_ url: URL, _ original: String) async throws {
    guard let document else { throw Research.Problem("No document") }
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
    await undo()
    same("undo removes an append", before)
    report("the ID survives the save", Records.identifier(moved.path).id == id)
  }
#else
  /// Open the one file in Documents the way a tap in the document browser does.
  static func pick() {
    Task { @MainActor in
      for _ in 0..<40 where hooks == nil {
        try? await Task.sleep(for: .seconds(0.5))
        let files = try? FileManager.default.contentsOfDirectory(
          at: .documentsDirectory, includingPropertiesForKeys: nil)
        guard let file = files?.first(where: { $0.pathExtension == "md" }),
          let browser = browser(window?.rootViewController)
        else { continue }
        browser.delegate?.documentBrowser?(browser, didPickDocumentsAt: [file])
        return
      }
    }
  }
  private static func browser(_ root: UIViewController?) -> UIDocumentBrowserViewController? {
    guard let root else { return nil }
    if let found = root as? UIDocumentBrowserViewController { return found }
    if let found = (root as? UIDocumentViewController)?.launchOptions.browserViewController {
      return found
    }
    let next = root.children + [root.presentedViewController].compactMap { $0 }
    return next.lazy.compactMap(browser).first
  }
  /// iOS has no save command. Give autosave time, then let the script rename the file outside
  /// the app and open it again in a new process.
  private static func documents(_ url: URL, _ original: String) async throws {
    try await type("saved ", before: "chapter index")
    hooks!.compose("An unfinished thought\n")
    await settle()
    UIApplication.shared.sendAction(
      #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    // iOS chooses when to save. Measure it, since a fixed wait would test the clock.
    let start = Date()
    var disk = original
    while !disk.utf8.elementsEqual(text.utf8), Date().timeIntervalSince(start) < 45 {
      await settle(0.5)
      disk = try String(contentsOf: url, encoding: .utf8)
    }
    print("      seconds until autosave:", Int(Date().timeIntervalSince(start)))
    report("autosave writes the edit", disk.utf8.elementsEqual(text.utf8) && disk != original)
    if disk.utf8.elementsEqual(original.utf8) { print("      the file still holds the original") }
    report("the file carries an ID after saving", Records.identifier(url.path).id != nil)
    report("a draft never enters the manuscript", !disk.contains("An unfinished thought"))
  }
  private static func reopened(_ url: URL) async throws {
    let before = text
    report("the ID survives a rename", Records.identifier(url.path).id != nil)
    report("the saved edit survives a new process", before.contains("A saved chapter index"))
    report("the draft survives a new process", hooks!.pending() == "An unfinished thought\n")
    hooks!.compose(hooks!.pending())
    await settle()
    hooks!.commit()
    await settle()
    same("append adds the exact draft", before + "An unfinished thought\n")
    hooks!.undoManager()?.undo()
    await settle()
    same("undo removes an append", before)
  }
#endif
}

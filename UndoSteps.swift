import Foundation

extension UndoManager.UserInfoKey {
  /// Changes that share a value belong to one stretch of typing.
  static let run = UndoManager.UserInfoKey(rawValue: "quire.run")
}

/// SwiftUI records every change to the document, one keystroke at a time and across chapters.
/// Undo a stretch of typing together, then show where the text changed.
///
/// This observes the undo manager directly. SwiftUI's onReceive delivers a notice posted during
/// another one late, after the next step has already been undone.
@MainActor final class UndoSteps {
  private var observers = [NSObjectProtocol]()
  private var before: [String]?
  private var run: String?
  private var repeating = false

  func follow(
    _ manager: UndoManager?, parts: @escaping () -> [String],
    reveal: @escaping (Int, NSRange) -> Void
  ) {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    guard let manager else { return }
    func on(_ name: Notification.Name, _ action: @escaping @MainActor (UndoManager) -> Void) {
      observers.append(
        NotificationCenter.default.addObserver(forName: name, object: manager, queue: nil) {
          [weak manager] _ in
          MainActor.assumeIsolated { if let manager { action(manager) } }
        })
    }
    func begin(_ tag: Any?) {
      guard !repeating else { return }
      run = tag as? String
      before = parts()
    }
    func finish(_ tag: () -> Any?, _ again: () -> Void) {
      guard !repeating, let old = before else { return }
      repeating = true
      while let run, tag() as? String == run { again() }
      repeating = false
      before = nil
      if let (section, range) = Self.difference(old, parts()) { reveal(section, range) }
    }
    on(.NSUndoManagerWillUndoChange) { begin($0.undoActionUserInfoValue(forKey: .run)) }
    on(.NSUndoManagerWillRedoChange) { begin($0.redoActionUserInfoValue(forKey: .run)) }
    on(.NSUndoManagerDidUndoChange) { manager in
      finish({ manager.undoActionUserInfoValue(forKey: .run) }, manager.undo)
    }
    on(.NSUndoManagerDidRedoChange) { manager in
      finish({ manager.redoActionUserInfoValue(forKey: .run) }, manager.redo)
    }
  }

  deinit { observers.forEach(NotificationCenter.default.removeObserver) }

  /// The first changed section, and the end of the change inside it.
  static func difference(_ old: [String], _ new: [String]) -> (Int, NSRange)? {
    let shared = zip(old, new).prefix { $0.utf8.elementsEqual($1.utf8) }.count
    guard shared < max(old.count, new.count), !new.isEmpty else { return nil }
    let section = min(shared, new.count - 1)
    guard old.count == new.count else { return (section, NSRange(location: 0, length: 0)) }
    let a = Array(old[section].utf16)
    let b = Array(new[section].utf16)
    let limit = min(a.count, b.count)
    let prefix = zip(a, b).prefix { $0 == $1 }.count
    var suffix = 0
    while suffix < limit - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
    return (section, NSRange(location: b.count - suffix, length: 0))
  }
}

/// Decide where one stretch of typing ends. Moving the caret, starting a new line, or switching
/// between typing and deleting begins another.
struct TypingRun {
  private enum Kind { case typing, deleting }
  private var kind: Kind?
  private var caret = 0
  private(set) var id = UUID().uuidString

  mutating func end() { kind = nil }
  mutating func change(_ range: NSRange, _ replacement: String) {
    let next: Kind? =
      replacement.isEmpty ? (range.length == 1 ? .deleting : nil)
      : range.length == 0 && replacement.count == 1 ? .typing : nil
    let follows = next == .deleting ? NSMaxRange(range) == caret : range.location == caret
    if next == nil || next != kind || !follows { id = UUID().uuidString }
    caret = range.location + replacement.utf16.count
    kind = replacement.last?.isNewline == true ? nil : next
  }
}

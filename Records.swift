import Foundation

/// Drafts and history belong to a document, wherever it moves. The file carries an ID in an
/// extended attribute. The local record remembers where that ID was last seen.
struct Records {
  static let attribute = "com.mazzeleczzare.quire.id#S"
  let root: URL

  static var standard: Records {
    get throws {
      #if TRIAL
        return Records(root: Trial.folder.appendingPathComponent("records"))
      #else
      let base = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      return Records(root: base.appendingPathComponent("Quire/Documents"))
      #endif
    }
  }

  enum Match: Equatable {
    /// The file carries this ID, at its recorded location or after a move.
    case known(UUID)
    /// The location was recorded but the file lost its ID, or a copy cannot be ruled out.
    case uncertain(UUID)
    /// No records yet, or a duplicate of a document that still exists.
    case unrecorded
  }
  private struct Place: Codable { var path: String }

  func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString) }
  func history(_ id: UUID) -> URL { folder(id).appendingPathComponent("history.quire") }
  private func place(_ id: UUID) -> URL { folder(id).appendingPathComponent("place.json") }
  private func drafts(_ id: UUID) -> URL { folder(id).appendingPathComponent("draft.json") }

  private static func path(_ url: URL) -> String {
    url.standardizedFileURL.resolvingSymlinksInPath().path
  }
  private func recorded(_ id: UUID) -> String? {
    (try? Data(contentsOf: place(id)))
      .flatMap { try? JSONDecoder().decode(Place.self, from: $0) }?.path.nonEmpty
  }
  private func recorded(at path: String) -> [UUID] {
    ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
      .compactMap(UUID.init(uuidString:)).filter { recorded($0) == path }
  }

  static func identifier(_ path: String) -> (id: UUID?, error: Int32) {
    var bytes = [UInt8](repeating: 0, count: 64)
    let count = getxattr(path, attribute, &bytes, bytes.count, 0, 0)
    guard count >= 0 else { return (nil, errno) }
    return (UUID(uuidString: String(decoding: bytes[..<count], as: UTF8.self)), 0)
  }

  func match(_ document: URL) -> Match {
    let path = Self.path(document)
    guard let id = Self.identifier(path).id else {
      return recorded(at: path).first.map(Match.uncertain) ?? .unrecorded
    }
    guard let last = recorded(id), last != path else { return .known(id) }
    let other = Self.identifier(last)
    if other.id == id {
      let keys: Set<URLResourceKey> = [.fileResourceIdentifierKey]
      let a = try? URL(fileURLWithPath: last).resourceValues(forKeys: keys).fileResourceIdentifier
      let b = try? URL(fileURLWithPath: path).resourceValues(forKeys: keys).fileResourceIdentifier
      if let a, let b, a.isEqual(b) { return .known(id) }
      return .unrecorded
    }
    // A sandbox can hide the earlier location. Only a visible absence proves a move.
    return [EPERM, EACCES].contains(other.error) ? .uncertain(id) : .known(id)
  }

  /// Bind a document to an ID and release any other record of the same location.
  func claim(_ document: URL, as id: UUID) throws {
    let path = Self.path(document)
    for other in recorded(at: path) where other != id {
      try write(Place(path: ""), to: place(other))
    }
    if Self.identifier(path).id != id {
      let bytes = Array(id.uuidString.utf8)
      // Some volumes refuse attributes. The recorded path still works until the file moves.
      _ = setxattr(path, Self.attribute, bytes, bytes.count, 0, 0)
    }
    if recorded(id) != path { try write(Place(path: path), to: place(id)) }
  }

  private func write<T: Encodable>(_ value: T, to url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }

  // MARK: Drafts

  /// An appended passage stays here until a later open shows that the document kept it.
  private struct Drafts: Codable {
    struct Appended: Codable {
      let text: String
      let before: String
    }
    var pending = ""
    var appended: [Appended] = []
  }
  private func load(_ id: UUID) throws -> Drafts {
    guard FileManager.default.fileExists(atPath: drafts(id).path) else { return Drafts() }
    return try JSONDecoder().decode(Drafts.self, from: Data(contentsOf: drafts(id)))
  }
  private func store(_ value: Drafts, _ id: UUID) throws {
    if value.pending.isEmpty && value.appended.isEmpty {
      if FileManager.default.fileExists(atPath: drafts(id).path) {
        try FileManager.default.removeItem(at: drafts(id))
      }
    } else {
      try write(value, to: drafts(id))
    }
  }
  func keep(_ text: String, for id: UUID) throws {
    var value = try load(id)
    value.pending = text
    try store(value, id)
  }
  func appended(_ text: String, to manuscript: String, for id: UUID) throws {
    var value = try load(id)
    value.pending = ""
    value.appended = value.appended.suffix(31) + [
      .init(text: text, before: History.digest(manuscript))
    ]
    try store(value, id)
  }
  /// Return unfinished text, including passages appended after the version now on disk.
  func recover(_ id: UUID, manuscript: String) throws -> String {
    var value = try load(id)
    let digest = History.digest(manuscript)
    if let first = value.appended.lastIndex(where: { $0.before == digest }) {
      value.pending = value.appended[first...].map(\.text).joined() + value.pending
    }
    value.appended = []
    try store(value, id)
    return value.pending
  }
}

extension String { var nonEmpty: String? { isEmpty ? nil : self } }

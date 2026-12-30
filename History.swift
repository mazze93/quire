import CommonCrypto
import CryptoKit
import Foundation

// Checkpoints are explicit. The manuscript remains ordinary Markdown.
struct History: Codable {
  struct Entry: Codable {
    let decision: String
    let source: String
    var digest: String { History.digest(source) }
  }
  var entries: [Entry] = []
  static func digest(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  /// Where builds before 0.2 kept an archive. The name depended on the path.
  static func legacyLocation(_ document: URL) throws -> URL {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask,
      appropriateFor: nil, create: true)
    return base.appendingPathComponent("Quire/History")
      .appendingPathComponent(digest(document.standardizedFileURL.path) + ".json")
  }

  /// A key belongs to one document. The header is authenticated, so an archive cannot be
  /// passed off as another document's and its work factor cannot be edited.
  struct Key {
    static let rounds: UInt32 = 1_000_000
    static let accepted: ClosedRange<UInt32> = 600_000...10_000_000
    let document: UUID
    let salt: Data
    let rounds: UInt32
    let secret: SymmetricKey

    var header: Data {
      History.magic + withUnsafeBytes(of: document.uuid) { Data($0) }
        + withUnsafeBytes(of: rounds.bigEndian) { Data($0) } + salt
    }
    static func create(_ password: String, document: UUID) throws -> Key {
      guard password.count >= 12 else { throw Research.Problem("Use at least 12 characters.") }
      let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
      return try derive(password, document: document, salt: salt, rounds: rounds)
    }
    static func derive(_ password: String, document: UUID, salt: Data, rounds: UInt32) throws -> Key
    {
      guard accepted.contains(rounds) else { throw Research.Problem("Unsupported work factor.") }
      // The same accented passphrase can arrive composed or decomposed from another keyboard.
      let secret = try History.stretch(
        password.precomposedStringWithCanonicalMapping, salt: salt, rounds: rounds,
        function: CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512))
      return Key(document: document, salt: salt, rounds: rounds, secret: secret)
    }
  }

  private static func stretch(
    _ password: String, salt: Data, rounds: UInt32, function: CCPseudoRandomAlgorithm
  ) throws -> SymmetricKey {
    var bytes = [UInt8](repeating: 0, count: 32)
    defer { _ = bytes.withUnsafeMutableBytes { memset_s($0.baseAddress!, $0.count, 0, $0.count) } }
    let status = password.withCString { pass in
      CCKeyDerivationPBKDF(
        CCPBKDFAlgorithm(kCCPBKDF2), pass, password.utf8.count, [UInt8](salt), salt.count,
        function, rounds, &bytes, bytes.count)
    }
    guard status == kCCSuccess else { throw Research.Problem("Key derivation failed.") }
    return SymmetricKey(data: bytes)
  }

  // Byte offsets keep normalization, CRLF and edits inside grapheme clusters lossless.
  private struct Delta: Codable {
    let decision: String
    let prefix: Int
    let suffix: Int
    let inserted: Data
  }

  private func pack() throws -> Data {
    var previous = [UInt8]()
    let changes = entries.map { entry in
      let next = Array(entry.source.utf8)
      let length = min(previous.count, next.count)
      var prefix = 0
      var suffix = 0
      while prefix < length && previous[prefix] == next[prefix] { prefix += 1 }
      while suffix < length - prefix
        && previous[previous.count - 1 - suffix] == next[next.count - 1 - suffix]
      { suffix += 1 }
      previous = next
      return Delta(
        decision: entry.decision, prefix: prefix, suffix: suffix,
        inserted: Data(next[prefix..<(next.count - suffix)]))
    }
    return try PropertyListEncoder().encode(changes)
  }

  private static func unpack(_ data: Data) throws -> History {
    let changes = try PropertyListDecoder().decode([Delta].self, from: data)
    var previous = Data()
    let entries = try changes.map { delta in
      guard delta.prefix >= 0, delta.suffix >= 0, delta.prefix <= previous.count,
        delta.suffix <= previous.count - delta.prefix
      else { throw Research.Problem("Invalid checkpoint range.") }
      previous.replaceSubrange(delta.prefix..<(previous.count - delta.suffix), with: delta.inserted)
      guard let source = String(data: previous, encoding: .utf8) else {
        throw Research.Problem("Invalid checkpoint text.")
      }
      return Entry(decision: delta.decision, source: source)
    }
    return History(entries: entries)
  }

  static let magic = Data("QuireHistory2".utf8)
  private static let firstMagic = Data("QuireHistory1".utf8)
  private static let block = 4096

  func sealed(_ key: Key) throws -> Data {
    let data = try (pack() as NSData).compressed(using: .lzfse) as Data
    var clear = withUnsafeBytes(of: UInt64(data.count).bigEndian) { Data($0) } + data
    // Whole blocks keep the file size from recording the length of each edit.
    clear.append(Data(count: (Self.block - clear.count % Self.block) % Self.block))
    guard
      let box = try AES.GCM.seal(clear, using: key.secret, authenticating: key.header).combined
    else { throw Research.Problem("Could not protect checkpoint.") }
    return key.header + box
  }

  static func unlock(_ url: URL, password: String, document: UUID) throws -> (History, Key) {
    let data = try Data(contentsOf: url)
    let fields = [UInt8](data.dropFirst(magic.count).prefix(36))
    guard data.starts(with: magic), fields.count == 36 else {
      throw Research.Problem("Unrecognized history format.")
    }
    let owner = fields[0..<16].withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    guard owner == document else {
      throw Research.Problem("This history belongs to a different document.")
    }
    let rounds = fields[16..<20].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
    let key = try Key.derive(
      password, document: document, salt: Data(fields[20..<36]), rounds: rounds)
    return (try open(data, key: key), key)
  }

  static func open(_ data: Data, key: Key) throws -> History {
    guard data.starts(with: key.header) else {
      throw Research.Problem("History changed. Reopen the inspector.")
    }
    let box = try AES.GCM.SealedBox(combined: data.dropFirst(key.header.count))
    let clear = try AES.GCM.open(box, using: key.secret, authenticating: key.header)
    let count = clear.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
    guard clear.count >= 8, count <= UInt64(clear.count - 8) else {
      throw Research.Problem("Invalid history length.")
    }
    let body = Data(clear.dropFirst(8).prefix(Int(count)))
    return try unpack((body as NSData).decompressed(using: .lzfse) as Data)
  }

  static func isPlaintext(_ url: URL) throws -> Bool {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    return try handle.read(upToCount: 1)?.first == UInt8(ascii: "{")
  }

  /// Read an archive from an earlier build. Version 1 used the passphrase as typed.
  private static func openEarlier(_ data: Data, password: String) throws -> History {
    if data.first == UInt8(ascii: "{") { return try JSONDecoder().decode(History.self, from: data) }
    guard data.starts(with: firstMagic), data.count >= firstMagic.count + 16 + 28 else {
      throw Research.Problem("Unrecognized history format.")
    }
    let salt = Data(data.dropFirst(firstMagic.count).prefix(16))
    let header = firstMagic + salt
    let secret = try stretch(
      password, salt: salt, rounds: 600_000,
      function: CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256))
    let box = try AES.GCM.SealedBox(combined: data.dropFirst(header.count))
    let clear = try AES.GCM.open(box, using: secret, authenticating: header)
    return try unpack((clear as NSData).decompressed(using: .lzfse) as Data)
  }

  /// Move an earlier archive into the current format. The old file goes only after the new
  /// one has been read back from disk and matches.
  static func upgrade(_ old: URL, to url: URL, password: String, document: UUID) throws -> (
    History, Key
  ) {
    let history = try openEarlier(Data(contentsOf: old), password: password)
    let key = try Key.create(password, document: document)
    try prepare(url)
    try NSFileCoordinator().coordinateHistory(url) { target in
      guard !FileManager.default.fileExists(atPath: target.path) else {
        throw Research.Problem("A newer history already exists for this document.")
      }
      try history.sealed(key).write(to: target, options: .atomic)
      guard try open(Data(contentsOf: target), key: key).matches(history) else {
        throw Research.Problem("The upgraded history did not match. The earlier file is unchanged.")
      }
    }
    try FileManager.default.removeItem(at: old)
    return (history, key)
  }

  /// Reseal everything under a new salt and key. Earlier copies still open with the old one.
  func changePassphrase(_ url: URL, from key: Key, to password: String) throws -> Key {
    let next = try Key.create(password, document: key.document)
    try NSFileCoordinator().coordinateHistory(url) { target in
      guard try History.open(Data(contentsOf: target), key: key).matches(self) else {
        throw Research.Problem("History changed. Reopen the inspector.")
      }
      try sealed(next).write(to: target, options: .atomic)
    }
    return next
  }

  private static func prepare(_ url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }

  func matches(_ other: History) -> Bool {
    entries.count == other.entries.count
      && zip(entries, other.entries).allSatisfy {
        $0.source.utf8.elementsEqual($1.source.utf8)
          && $0.decision.utf8.elementsEqual($1.decision.utf8)
      }
  }

  mutating func save(_ entry: Entry, to url: URL, key: Key) throws {
    try Self.prepare(url)
    var next = self
    next.entries.append(entry)
    try NSFileCoordinator().coordinateHistory(url) { target in
      let current: History
      do { current = try History.open(Data(contentsOf: target), key: key) } catch let error
        as CocoaError where error.code == .fileReadNoSuchFile
      { current = History() }
      guard current.matches(self) else {
        throw Research.Problem("History changed. Reopen the inspector before saving.")
      }
      try next.sealed(key).write(to: target, options: .atomic)
    }
    self = next
  }

  static func lines(_ source: String) -> [String] {
    source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).compactMap {
      let end = $0.endIndex
      if end < source.endIndex { return String($0) + String(source[end]) }
      return $0.isEmpty ? nil : String($0)
    }
  }

  // One contiguous replacement per checkpoint. Keep the original line terminators.
  struct Patch {
    let start: Int
    let before: [String]
    let after: [String]
    init(_ old: String, _ new: String) {
      let a = History.lines(old)
      let b = History.lines(new)
      var i = 0
      var j = 0
      while i < min(a.count, b.count) && a[i].utf8.elementsEqual(b[i].utf8) { i += 1 }
      while j < min(a.count, b.count) - i
        && a[a.count - j - 1].utf8.elementsEqual(b[b.count - j - 1].utf8)
      { j += 1 }
      start = i
      before = Array(a[i..<(a.count - j)])
      after = Array(b[i..<(b.count - j)])
    }
  }
  struct Reading {
    let source: String
    let blocked: Int?
  }

  // Project subsequent edits onto the surviving lines. Never guess across the omitted span.
  func replay(to end: Int, omitting skip: Int?) -> Reading {
    guard let skip, skip > 0, skip <= end else {
      return Reading(source: entries[end].source, blocked: nil)
    }
    var alternate = History.lines(entries[skip - 1].source)
    let omitted = Patch(entries[skip - 1].source, entries[skip].source)
    var boundary = omitted.start
    let delta = omitted.before.count - omitted.after.count
    for i in (skip + 1)..<(end + 1) {
      let edit = Patch(entries[i - 1].source, entries[i].source)
      let limit = edit.start + edit.before.count
      let at: Int
      if limit <= boundary && edit.start < boundary {
        at = edit.start
        boundary += edit.after.count - edit.before.count
      } else if edit.start >= boundary + omitted.after.count
        && !(edit.before.isEmpty && edit.start == boundary && omitted.after.isEmpty)
      {
        at = edit.start + delta
      } else {
        return Reading(source: alternate.joined(), blocked: i)
      }
      guard at >= 0, at + edit.before.count <= alternate.count,
        alternate[at..<(at + edit.before.count)].joined().utf8.elementsEqual(
          edit.before.joined().utf8)
      else {
        return Reading(source: alternate.joined(), blocked: i)
      }
      alternate.replaceSubrange(at..<(at + edit.before.count), with: edit.after)
    }
    return Reading(source: alternate.joined(), blocked: nil)
  }

  static func missingSources(_ source: String) -> [String] {
    var fence = ""
    var cited = Set<String>()
    var defined = Set<String>()
    for line in source.split(whereSeparator: \.isNewline) {
      if Research.fenceBoundary(String(line), &fence) || !fence.isEmpty { continue }
      for match in line.matches(of: #/\[\^source-[A-Za-z0-9-]+\]/#) {
        let key = String(match.output)
        if match.range.lowerBound == line.startIndex && line.hasPrefix(key + ":") {
          defined.insert(key)
        } else {
          cited.insert(key)
        }
      }
    }
    return cited.subtracting(defined).sorted()
  }

  static var lesson: History {
    let counts = "Reader,Count\nIndex,2\nPreview,2\n"
    let a =
      "# Class Closure\n\nBoth readers report two chapters.\n\nAgreement establishes accuracy.\n"
    let b = a + "\n[^source-example]: readers.csv · rows 2–3 · SHA-256 " + digest(counts) + "\n"
    let c = b.replacingOccurrences(
      of: "Agreement establishes accuracy.",
      with: "Agreement alone cannot establish accuracy.")
    let d = c.replacingOccurrences(of: "two chapters.", with: "two chapters.[^source-example]")
    return History(entries: [
      Entry(decision: "First reading", source: a),
      Entry(decision: "Record the two counts", source: b),
      Entry(decision: "Qualify the conclusion", source: c),
      Entry(decision: "Cite the observation", source: d),
    ])
  }
}

extension NSFileCoordinator {
  fileprivate func coordinateHistory(_ url: URL, action: (URL) throws -> Void) throws {
    var error: NSError?
    var failure: Error?
    coordinate(writingItemAt: url, options: [], error: &error) { target in
      do { try action(target) } catch { failure = error }
    }
    if let error { throw error }
    if let failure { throw failure }
  }
}

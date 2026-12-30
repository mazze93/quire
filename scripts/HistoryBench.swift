import Foundation

@main struct HistoryBench {
  static func main() throws {
    for (count, size) in [(500, 8192), (12, 1_048_576)] {
      let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("sample")
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
      var base = ""
      var n = 0
      while base.utf8.count < size {
        base += "Observation \(n) · reading \(History.digest(String(n)))\n"
        n += 1
      }
      var history = History()
      for i in 0..<count {
        let text = (i == 0 ? "A" : "B") + "\n" + base + "revision \(i == 0 ? 1 : i)\n"
        history.entries.append(.init(decision: "Step \(i)", source: text))
      }
      let start = Date()
      #if BASELINE
        try JSONEncoder().encode(history).write(to: url, options: .atomic)
        var loaded = try History.read(url)
      #else
        let document = UUID()
        let key = try History.Key.create("benchmark passphrase", document: document)
        try history.sealed(key).write(to: url, options: .atomic)
        var loaded = try History.unlock(url, password: "benchmark passphrase", document: document).0
      #endif
      let read = Date()
      let result = loaded.replay(to: count - 1, omitting: 1)
      precondition(result.blocked == nil && result.source == "A\n" + base + "revision \(count-1)\n")
      let end = Date()
      #if BASELINE
        try loaded.save(.init(decision: "Next", source: base), to: url)
      #else
        try loaded.save(.init(decision: "Next", source: base), to: url, key: key)
      #endif
      let finish = Date()
      let bytes = try Data(contentsOf: url).count
      print(
        count, base.utf8.count, bytes, "append ms", Int(finish.timeIntervalSince(end) * 1000),
        "roundtrip ms", Int(read.timeIntervalSince(start) * 1000), "replay ms",
        Int(end.timeIntervalSince(read) * 1000))
    }
  }
}

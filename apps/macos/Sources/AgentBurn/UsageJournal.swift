import Foundation

struct UsageSnapshot: Codable {
  let date: Date
  let source: String
  let payload: Data
  /// A full scan of the overview, the only report restored; missing in the lines written before,
  /// which could hold a period's report.
  var fullScan: Bool? = nil
}

struct UsageJournal {
  let directory: URL
  private var url: URL { directory.appendingPathComponent("usage-journal.jsonl") }
  /// Single JSON array rewritten on every refresh; migrated once to JSON Lines.
  private var legacyURL: URL { directory.appendingPathComponent("usage-journal.json") }

  /// Appends one line per changed report. The history only grows, so a refresh
  /// writes one snapshot instead of rewriting every snapshot ever recorded.
  func record(_ cache: ReportCache) throws {
    guard let snapshot = Self.snapshot(from: cache) else { return }
    migrateLegacyIfNeeded()
    let tail = try? lastRecord()
    if let last = tail?.snapshot, last.source == snapshot.source, last.payload == snapshot.payload,
      last.fullScan == snapshot.fullScan
    {
      return
    }
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var line = try JSONEncoder().encode(snapshot)
    line.append(Self.newline)
    guard FileManager.default.fileExists(atPath: url.path) else {
      try line.write(to: url, options: .atomic)
      return
    }
    // A crash mid-append leaves a partial line; start on a fresh one so it stays isolated.
    if tail?.endsWithNewline == false { line.insert(Self.newline, at: 0) }
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: line)
  }

  func records() throws -> [UsageSnapshot] {
    migrateLegacyIfNeeded()
    guard FileManager.default.fileExists(atPath: url.path) else { return [] }
    let decoder = JSONDecoder()
    return try Data(contentsOf: url).split(separator: Self.newline).compactMap {
      try? decoder.decode(UsageSnapshot.self, from: Data($0))
    }
  }

  func latest(source: String) throws -> ReportCache? {
    try records().last { $0.source == source && $0.fullScan == true }.map(Self.cache(from:))
  }

  private static let newline = UInt8(ascii: "\n")

  /// Reads only the end of the file, growing the window until a whole line fits.
  private func lastRecord() throws -> (snapshot: UsageSnapshot?, endsWithNewline: Bool)? {
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let size = try handle.seekToEnd()
    guard size > 0 else { return (nil, true) }
    var window: UInt64 = 256 * 1024
    while true {
      let start = size > window ? size - window : 0
      try handle.seek(toOffset: start)
      let data = try handle.readToEnd() ?? Data()
      let lines = data.split(separator: Self.newline)
      if let last = lines.last, start == 0 || lines.count > 1 {
        return (
          try? JSONDecoder().decode(UsageSnapshot.self, from: Data(last)),
          data.last == Self.newline
        )
      }
      if start == 0 { return (nil, data.last == Self.newline) }
      window *= 4
    }
  }

  private func migrateLegacyIfNeeded() {
    let manager = FileManager.default
    guard manager.fileExists(atPath: legacyURL.path), !manager.fileExists(atPath: url.path),
      let legacy = try? JSONDecoder().decode(
        [UsageSnapshot].self, from: Data(contentsOf: legacyURL))
    else { return }
    let encoder = JSONEncoder()
    var data = Data()
    for snapshot in legacy {
      guard let line = try? encoder.encode(snapshot) else { continue }
      data.append(line)
      data.append(Self.newline)
    }
    guard (try? data.write(to: url, options: .atomic)) != nil else { return }
    try? manager.removeItem(at: legacyURL)
  }

  private static func snapshot(from cache: ReportCache) -> UsageSnapshot? {
    // Only a full scan of the overview (`all`, or `all~` with harnesses turned off): restored as
    // `all`, it goes back to the days kept, which a period's report must never replace.
    let saved = cache.summaries.filter { !$0.key.contains(":") && metricsRecordsDays(for: $0.key) }
      .values.max { $0.date < $1.date }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    guard let saved, let payload = try? encoder.encode(saved.report) else { return nil }
    return UsageSnapshot(date: saved.date, source: cache.source, payload: payload, fullScan: true)
  }

  fileprivate static func cache(from snapshot: UsageSnapshot) throws -> ReportCache {
    let report = try JSONDecoder().decode(SummaryReport.self, from: snapshot.payload)
    return ReportCache(
      source: snapshot.source,
      summaries: ["all": CachedReport(report: report, date: snapshot.date)],
      harnesses: [:])
  }
}

/// The reports of every period this app shows, kept for its next launch. `report-cache.json` is
/// now Windows' file (`SharedReportFile`); the one this app kept under that name before is read
/// while this one does not exist yet.
struct ReportCacheFile {
  let directory: URL
  var url: URL { directory.appendingPathComponent("period-cache.json") }
  private var backup: URL { url.appendingPathExtension("bak") }
  private var legacy: URL { directory.appendingPathComponent("report-cache.json") }
  private var journal: UsageJournal { UsageJournal(directory: directory) }

  /// This app's old `report-cache.json` becomes `period-cache.json`, and is set aside under
  /// another name: Windows would refuse a copy of this folder with it in place of its own file.
  private func migrateLegacy() {
    let manager = FileManager.default
    guard let primary = try? Data(contentsOf: legacy) else { return }
    // Windows' own file stays.
    if let object = try? JSONSerialization.jsonObject(with: primary) as? [String: Any],
      object["sources"] != nil
    {
      return
    }
    func isOld(_ data: Data) -> Bool {
      (try? JSONDecoder().decode(ReportCache.self, from: data)) != nil
    }
    // The old cache, from the file or, when it is damaged, its recovery copy.
    let old =
      isOld(primary)
      ? primary
      : (try? Data(contentsOf: legacy.appendingPathExtension("bak"))).flatMap {
        isOld($0) ? $0 : nil
      }
    if let old, !manager.fileExists(atPath: url.path) {
      try? manager.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      guard (try? old.write(to: url, options: .atomic)) != nil else { return }
    }
    // One already set aside stays: a later one (a damaged shared file) gets the time in its name.
    var aside = directory.appendingPathComponent("report-cache.mac-old.json")
    if manager.fileExists(atPath: aside.path) {
      let ms = Int64(Date().timeIntervalSince1970 * 1000)
      aside = directory.appendingPathComponent("report-cache.mac-old-\(ms).json")
    }
    try? manager.moveItem(at: legacy, to: aside)
  }

  func load(source: String) throws -> ReportCache? {
    migrateLegacy()
    let saved =
      FileManager.default.fileExists(atPath: url.path)
        || FileManager.default.fileExists(atPath: backup.path)
      ? (try? decode(url)) ?? (try? decode(backup))
      : (try? decode(legacy)) ?? (try? decode(legacy.appendingPathExtension("bak")))
    if let cache = saved, cache.source == source {
      return cache
    }
    return try journal.latest(source: source)
  }

  func save(_ cache: ReportCache) throws {
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    if let previous = try? Data(contentsOf: url), (try? decode(url)) != nil {
      try previous.write(to: backup, options: .atomic)
    }
    try JSONEncoder().encode(cache).write(to: url, options: .atomic)
    try journal.record(cache)
  }

  private func decode(_ file: URL) throws -> ReportCache {
    try JSONDecoder().decode(ReportCache.self, from: Data(contentsOf: file))
  }
}

/// The last full scan of this Mac, in the file and format of the Windows app (`report-cache.json`,
/// `ReportStore`), beside `daily-metrics.json`: what another computer reads of this one. Written
/// only, as Windows' `cacheReport` does: the CLI's report as it came, without its rates.
struct SharedReportFile {
  let directory: URL
  var url: URL { directory.appendingPathComponent("report-cache.json") }

  func save(output: Data, loadedAt: Date) throws {
    guard var report = try JSONSerialization.jsonObject(with: output) as? [String: Any] else {
      throw CLIError.invalidOutput
    }
    // Windows keeps the rates in memory only (`useUsageReports`).
    report["pricing"] = nil
    report["pricingFallback"] = nil
    // Every list and figure Windows checks in another computer's report (`validRows`), even when
    // the CLI left one out.
    // A value left out or null is a zero or an empty list.
    func number(_ value: Any?) -> Any { value is NSNumber ? value! : 0 }
    func list(_ value: Any?) -> Any { value is [Any] ? value! : [Any]() }
    func days(_ value: Any?) -> [[String: Any]] {
      ((value as? [[String: Any]]) ?? []).map { day in
        var day = day
        day["tokens"] = number(day["tokens"])
        return day
      }
    }
    report["agents"] = ((report["agents"] as? [[String: Any]]) ?? []).map { agent in
      var agent = agent
      agent["daily"] = days(agent["daily"])
      agent["models"] = list(agent["models"])
      var split = (agent["tokenBreakdown"] as? [String: Any]) ?? [:]
      for key in ["input", "output", "cacheRead", "cacheWrite"] { split[key] = number(split[key]) }
      agent["tokenBreakdown"] = split
      return agent
    }
    report["daily"] = days(report["daily"])
    report["models"] = list(report["models"])
    let store: [String: Any] = [
      "version": 1,
      "sources": [
        macMetricsSource: [
          "report": report,
          // Milliseconds since 1970, as Windows dates it.
          "loadedAt": Int64((loadedAt.timeIntervalSince1970 * 1000).rounded()),
        ]
      ],
    ]
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try JSONSerialization.data(withJSONObject: store).write(to: url, options: .atomic)
  }
}

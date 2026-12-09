import Foundation

struct QuotaReading: Codable, Sendable {
  let agent: String
  let observedAt: Double
  let window: QuotaWindow
  /// Set when a series is read, never stored: the first reading after a reset inside its cycle.
  var reset = false
  var date: Date { Date(timeIntervalSince1970: observedAt / 1000) }

  private enum CodingKeys: String, CodingKey { case agent, observedAt, window }

  init(agent: String, observedAt: Double, window: QuotaWindow) {
    self.agent = agent
    self.observedAt = observedAt
    self.window = window
  }
  /// Start of the limit window this reading belongs to, derived from the
  /// provider-reported elapsed percent. Readings from the same cycle share
  /// the same start; a provider hiccup can briefly replay a superseded
  /// cycle (same old start, new timestamp), which must not rewind the chart.
  var windowStart: Date {
    date.addingTimeInterval(-window.elapsedPercent / 100 * max(1, window.windowMinutes * 60))
  }
}

/// When a sign-in stops: the CLI's `signInEndsAt` beside a reading, or its `signInEndedAt` when
/// the sign-in has ended and no quota can be read (`ended`). A date in ms, never a secret.
struct SignInEnd: Codable, Equatable, Sendable {
  let endsAt: Double
  var ended = false
}

struct QuotaReset: Equatable {
  let date: Date
  let scheduled: Bool
}

struct QuotaHistory: Codable {
  var version = 1
  var readings: [String: [String: [QuotaReading]]] = [:]
  var failures: [String: [String: String]] = [:]
  /// Optional: archives written before it have none.
  var signIns: [String: [String: SignInEnd]]? = nil

  @discardableResult
  mutating func record(_ reading: QuotaReading, source: String) -> Bool {
    guard reading.observedAt.isFinite, reading.window.isValid,
      reading.observedAt > (latest(agent: reading.agent, source: source)?.observedAt ?? 0)
    else { return false }
    readings[source, default: [:]][reading.agent, default: []].append(reading)
    failures[source]?[reading.agent] = nil
    return true
  }

  mutating func fail(agent: String, source: String, message: String) {
    failures[source, default: [:]][agent] = message
  }

  func signIn(agent: String, source: String) -> SignInEnd? {
    signIns?[source]?[agent]
  }

  /// `nil` forgets the date: the last reading carried none.
  mutating func setSignIn(_ end: SignInEnd?, agent: String, source: String) {
    var all = signIns ?? [:]
    all[source, default: [:]][agent] = end
    signIns = all
  }

  func latest(agent: String, source: String) -> QuotaReading? {
    readings[source]?[agent]?.last
  }

  /// The newest reading safe to show as the live meter. On a weekly window a
  /// reading far above the lowest one of the last half hour is an unconfirmed
  /// provider over-count, so the latest plausible reading stands in for it.
  func current(agent: String, source: String) -> QuotaReading? {
    guard let all = readings[source]?[agent], let newest = all.last else { return nil }
    // The newest cycle's readings of the last half hour, a replay of an older cycle passed over,
    // so the meter weighs the same readings as the history does.
    let recent = all.reversed().prefix { Self.isRecent($0, to: newest) }
      .filter { abs($0.windowStart.timeIntervalSince(newest.windowStart)) <= 300 }
    guard let floor = recent.map(\.window.usedPercent).min() else { return newest }
    return recent.first { !Self.isOverCount($0, floor: floor) } ?? newest
  }

  /// Weekly usage cannot roughly double within half an hour: the readings that confirm or
  /// contradict the newest one, by the time they were read, as the Windows app.
  private static func isRecent(_ reading: QuotaReading, to newest: QuotaReading) -> Bool {
    newest.date.timeIntervalSince(reading.date) <= 1800
  }

  /// 10 points over half as much again, as the Windows app (`quotaFilter.ts`): 3 points held back
  /// real use near 0 (1 to 7% in half an hour), and 49 to 99% is still held back.
  private static func isOverCount(_ reading: QuotaReading, floor: Double) -> Bool {
    reading.window.windowMinutes >= 2 * 24 * 60 && reading.window.usedPercent > floor * 1.5 + 10
  }

  /// Readings with stale replays and over-counts removed. A new window start
  /// means a genuine reset and starts a new segment, but a reading whose window
  /// start matches an older, superseded segment is a provider replay of that old
  /// cycle and is skipped so it cannot carve a dip into the chart. A segment is
  /// cut again where its usage was reset inside the cycle (`resetStarts`), each
  /// part's first reading marked `reset`. Usage never falls between two resets,
  /// so a later, lower reading of the same part proves the higher ones before it
  /// were provider over-counts (Codex served 99% while enforcing 49%); those are
  /// skipped too, and a trailing jump of each part is held back the same way
  /// `current` holds it, as the Windows app filters every cycle: a closed cycle
  /// must not end on an over-count.
  func cycleConsistentReadings(agent: String, source: String) -> [QuotaReading] {
    var segments: [[QuotaReading]] = []
    var segmentStarts: [Date] = []
    for reading in readings[source]?[agent] ?? [] {
      let start = reading.windowStart
      if let last = segmentStarts.last, abs(start.timeIntervalSince(last)) <= 300 {
        segments[segments.count - 1].append(reading)
      } else if segmentStarts.contains(where: { abs(start.timeIntervalSince($0)) <= 300 }) {
        continue
      } else {
        segmentStarts.append(start)
        segments.append([reading])
      }
    }
    return segments.flatMap { segment in
      let starts = Self.resetStarts(segment)
      return starts.enumerated().flatMap { part, start in
        let end = part + 1 < starts.count ? starts[part + 1] : segment.count
        var kept = Self.consistentPart(Array(segment[start..<end]))
        if part > 0, !kept.isEmpty { kept[0].reset = true }
        return kept
      }
    }
  }

  /// A reset inside a cycle (Claude's weekly limit can be reset before its fixed day) drops this
  /// far.
  private static let resetDrop = 20.0
  /// The readings a reset must fall below: those of the hours before the last reading, or of its
  /// last half hour after the app was closed this long.
  private static let resetLookback: TimeInterval = 6 * 3600

  /// Where the usage was reset inside one cycle, as `resetStarts` in the Windows app: the index of
  /// each part's first reading. A reset is a reading at least `resetDrop` points below every
  /// reading of the hours up to the one before it (and the last one before those), which the next
  /// reading confirms, a point higher at most. The hours are counted back from the reading
  /// before, not from the drop. After the app was closed for longer, only its last half hour
  /// counts: a level held that long was real, while an over-count read just before closing is
  /// still measured against the lower readings that preceded it.
  private static func resetStarts(_ readings: [QuotaReading]) -> [Int] {
    var starts = [0]
    for index in readings.indices.dropFirst() {
      let drop = readings[index].window.usedPercent
      // The reading before is always among those it must fall below: no need to look further
      // back when it is not that far below this one.
      guard drop <= readings[index - 1].window.usedPercent - resetDrop else { continue }
      let from = starts[starts.count - 1]
      let last = readings[index - 1].date
      let lookback =
        readings[index].date.timeIntervalSince(last) > resetLookback ? 1800 : resetLookback
      var lowest = Double.infinity
      for before in stride(from: index - 1, through: from, by: -1) {
        lowest = min(lowest, readings[before].window.usedPercent)
        if last.timeIntervalSince(readings[before].date) > lookback { break }
      }
      let threshold = lowest - resetDrop
      // The point of margin is for two sources a point apart, not for a reading far above the
      // drop.
      let next = index + 1 < readings.count ? readings[index + 1].window.usedPercent : nil
      let confirmed = next.map { $0 <= threshold || $0 <= min(threshold, drop) + 1 } ?? true
      if drop <= threshold, confirmed { starts.append(index) }
    }
    return starts
  }

  /// One part of a cycle without the provider's over-counts, oldest first.
  private static func consistentPart(_ readings: [QuotaReading]) -> [QuotaReading] {
    var lowestLater = Double.infinity
    var part: [QuotaReading] = []
    for reading in readings.reversed() {
      let used = reading.window.usedPercent
      if used > lowestLater + 1 { continue }
      lowestLater = min(lowestLater, used)
      part.append(reading)
    }
    part.reverse()
    guard let newest = part.last,
      let floor = part.reversed().prefix(while: { isRecent($0, to: newest) })
        .map(\.window.usedPercent).min()
    else { return part }
    while let last = part.last, isOverCount(last, floor: floor) {
      part.removeLast()
    }
    return part
  }

  func samples(agent: String, source: String) -> [QuotaSample] {
    cycleConsistentReadings(agent: agent, source: source).map {
      QuotaSample(date: $0.date, remaining: 100 - $0.window.usedPercent, reset: $0.reset)
    }
  }

  func resets(agent: String, source: String) -> [QuotaReset] {
    let points = cycleConsistentReadings(agent: agent, source: source)
    var found: [QuotaReset] = []
    for (index, reading) in points.enumerated() {
      guard index > 0 else { continue }
      let previous = points[index - 1]
      let remaining = 100 - reading.window.usedPercent
      let previousRemaining = 100 - previous.window.usedPercent
      guard remaining > previousRemaining + 1 else { continue }
      found.append(
        QuotaReset(
          date: reading.date,
          scheduled: previous.window.elapsedPercent >= 80 && reading.window.elapsedPercent <= 20
        ))
    }
    return found
  }
}

struct QuotaHistoryFile {
  let directory: URL
  var url: URL { directory.appendingPathComponent("quota-archive.json") }
  private var backup: URL { url.appendingPathExtension("bak") }

  private func decode(_ data: Data) throws -> QuotaHistory {
    let history = try JSONDecoder().decode(QuotaHistory.self, from: data)
    guard history.version == 1 else { throw CocoaError(.fileReadCorruptFile) }
    return history
  }

  var journal: QuotaJournal { QuotaJournal(directory: directory) }

  /// Archive, then its backup, then a rebuild from the append-only CSV journal.
  func load() throws -> QuotaHistory? { try loadWithOrigin()?.history }

  /// `fromArchive` tells whether the primary archive itself decoded, so a save
  /// can back it up without reading and decoding it a second time.
  private func loadWithOrigin() throws -> (history: QuotaHistory, fromArchive: Bool)? {
    var failure: Error?
    for candidate in [url, backup] where FileManager.default.fileExists(atPath: candidate.path) {
      do { return (try decode(Data(contentsOf: candidate)), candidate == url) } catch {
        failure = failure ?? error
      }
    }
    if let rebuilt = try? journal.load() { return (rebuilt, false) }
    if let failure { throw failure }
    return nil
  }

  /// Merges readings into the latest archive on disk so concurrent writers
  /// (the app and the background collector) never drop each other's rows.
  /// `strict` refuses to start over when every stored copy is unreadable.
  @discardableResult
  func commit(
    _ readings: [QuotaReading], source: String,
    failures: [String: String?] = [:], signIns: [String: SignInEnd?] = [:], strict: Bool = false
  ) throws -> QuotaHistory {
    let loaded: (history: QuotaHistory, fromArchive: Bool)?
    if strict { loaded = try loadWithOrigin() } else { loaded = try? loadWithOrigin() }
    var history = loaded?.history ?? QuotaHistory()
    try? journal.seedIfMissing(from: history)
    let accepted = readings.filter { history.record($0, source: source) }
    for (agent, message) in failures {
      if let message {
        history.fail(agent: agent, source: source, message: message)
      } else {
        history.failures[source]?[agent] = nil
      }
    }
    for (agent, end) in signIns { history.setSignIn(end, agent: agent, source: source) }
    try? journal.append(accepted.map { (source, $0) })
    try save(history, archiveIsValid: loaded?.fromArchive ?? false)
    return history
  }

  func save(_ history: QuotaHistory) throws { try save(history, archiveIsValid: nil) }

  private func save(_ history: QuotaHistory, archiveIsValid: Bool?) throws {
    let manager = FileManager.default
    try manager.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    let valid =
      archiveIsValid ?? ((try? Data(contentsOf: url)).flatMap { try? decode($0) } != nil)
    if valid, manager.fileExists(atPath: url.path) {
      // copyItem clones on APFS: the backup shares blocks instead of rewriting the archive.
      let staged = backup.appendingPathExtension("tmp")
      try? manager.removeItem(at: staged)
      try manager.copyItem(at: url, to: staged)
      guard rename(staged.path, backup.path) == 0 else {
        try? manager.removeItem(at: staged)
        throw CocoaError(.fileWriteUnknown)
      }
    }
    try JSONEncoder().encode(history).write(to: url, options: .atomic)
  }
}

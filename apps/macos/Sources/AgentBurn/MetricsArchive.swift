import Foundation

/// Daily snapshots are never added together or expired. As on Windows (`cacheReport`), only a
/// full scan read online is recorded: it replaces the days it still includes and keeps the ones
/// a harness purged since. A period scan never is (its report shows its own days, the archive
/// only adds the missing ones), nor an offline one, where models without a built-in price cost $0.
func metricsRecordsDays(for cacheKey: String) -> Bool {
  // The period before the harness (":") and the list of harnesses read ("~").
  let period =
    cacheKey.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
    .first.map { $0.split(separator: "~", maxSplits: 1).first.map(String.init) ?? "" } ?? cacheKey
  return period == "all"
}

/// Saved full scans replayed oldest first, so the newest one has the last word on a day.
func metricsIngestOrder(_ lhs: (String, Date), _ rhs: (String, Date)) -> Bool {
  lhs.1 == rhs.1 ? lhs.0 < rhs.0 : lhs.1 < rhs.1
}

/// This Mac's days in `daily-metrics.json`, the file Windows keeps (`DailyStore`): one source,
/// `mac`, beside the `windows` and `wsl:<name>` ones of a PC, so either app can read the other's.
let macMetricsSource = "mac"

/// A Hermes device's source, `device:<id>`; a PC's are `device:<id>:windows` and are not kept.
func isHermesDeviceSource(_ key: String) -> Bool {
  let parts = key.split(separator: ":", omittingEmptySubsequences: false)
  return parts.count == 2 && parts[0] == "device" && !parts[1].isEmpty
}

struct MetricsArchive: Codable {
  var version = 1
  var agents: [String: [String: DailyUsage]] = [:]
  /// The days of each Hermes device (`device:<id>`), kept as Windows keeps them: its copy only
  /// holds what its server still has.
  var devices: [String: [String: [String: DailyUsage]]] = [:]

  init() {}

  /// A day as Windows stores it (`ArchivedDay`: tokens and cost), and the Cursor split only this
  /// app reads, which Windows leaves aside.
  private struct StoredDay: Codable {
    let tokens: UInt64
    let cost: Double
    var cursorModelsCost: Double? = nil
    var cursorModelsTokens: UInt64? = nil
  }

  private enum CodingKeys: String, CodingKey { case version, sources }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    version = try container.decode(Int.self, forKey: .version)
    let sources = try container.decode(
      [String: [String: [String: StoredDay]]].self, forKey: .sources)
    func usage(_ harnesses: [String: [String: StoredDay]]) -> [String: [String: DailyUsage]] {
      harnesses.mapValues { days in
        Dictionary(
          uniqueKeysWithValues: days.map { date, day in
            (
              date,
              DailyUsage(
                date: date, cost: day.cost, tokens: day.tokens,
                cursorModelsCost: day.cursorModelsCost, cursorModelsTokens: day.cursorModelsTokens)
            )
          })
      }
    }
    agents = usage(sources[macMetricsSource] ?? [:])
    for (key, harnesses) in sources where isHermesDeviceSource(key) {
      devices[key] = usage(harnesses)
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(version, forKey: .version)
    func stored(_ harnesses: [String: [String: DailyUsage]]) -> [String: [String: StoredDay]] {
      harnesses.mapValues { days in
        days.mapValues {
          StoredDay(
            tokens: $0.tokens ?? 0, cost: $0.cost, cursorModelsCost: $0.cursorModelsCost,
            cursorModelsTokens: $0.cursorModelsTokens)
        }
      }
    }
    var sources = devices.mapValues(stored)
    sources[macMetricsSource] = stored(agents)
    try container.encode(sources, forKey: .sources)
  }

  /// A Hermes device's full scan, as `recordDays` on Windows: its days replace those stored, the
  /// ones its server purged since stay.
  mutating func ingest(_ report: SummaryReport, device key: String) {
    var kept = devices[key] ?? [:]
    for agent in report.agents {
      for day in agent.daily ?? [] where day.cost.isFinite && day.cost >= 0 {
        kept[agent.agent, default: [:]][day.date] = DailyUsage(
          date: day.date, cost: day.cost, tokens: day.tokens)
      }
    }
    devices[key] = kept
  }

  mutating func ingest(_ report: SummaryReport) {
    for agent in report.agents {
      for day in agent.daily ?? [] where day.cost.isFinite && day.cost >= 0 {
        let old = agents[agent.agent]?[day.date]
        agents[agent.agent, default: [:]][day.date] = DailyUsage(
          date: day.date, cost: day.cost, tokens: day.tokens ?? old?.tokens,
          cursorModelsCost: day.cursorModelsCost ?? old?.cursorModelsCost,
          cursorModelsTokens: day.cursorModelsTokens ?? old?.cursorModelsTokens)
      }
    }
  }

  /// The report of a period, as Windows' `withArchive`: the days of the report read (`live`), and
  /// the archived days it does not contain, inside the period. Without a report, the archive alone.
  func report(
    period: UsagePeriod, live: SummaryReport?, now: Date = .now, resetStart: Date? = nil
  ) -> SummaryReport {
    let bounds = period.dateBounds(now: now, resetStart: resetStart)
    func inPeriod(_ date: String) -> Bool {
      (bounds.0 == nil || date >= bounds.0!) && date <= bounds.1
    }
    let names = Set(agents.keys).union(live?.agents.map(\.agent) ?? []).sorted()
    let usages = names.compactMap { name -> AgentUsage? in
      let current = live?.agents.first { $0.agent == name }
      // A report of a wider period (the all-time one, while the period's own is not read yet)
      // gives only its days inside this one.
      let read = (current?.daily ?? []).filter { inPeriod($0.date) }
      let known = Set(read.map(\.date))
      let added = (agents[name] ?? [:]).values.filter {
        inPeriod($0.date) && !known.contains($0.date)
      }
      let days = (read + added).sorted { $0.date < $1.date }
      // A harness reported without its days keeps the totals it was given, which its archived
      // days may already be in: they only draw its chart.
      let undated = current != nil && current?.daily == nil
      guard !days.isEmpty || undated else { return nil }
      return AgentUsage(
        agent: name,
        totalCost: undated ? current!.totalCost : days.reduce(0) { $0 + $1.cost },
        totalTokens: undated ? current!.totalTokens : days.reduce(0) { $0 + ($1.tokens ?? 0) },
        models: current?.models, daily: days, tokenBreakdown: current?.tokenBreakdown)
    }
    let days = combinedDays(usages)
    var report = SummaryReport(
      totals: Totals(
        totalCost: usages.reduce(0) { $0 + $1.totalCost },
        totalTokens: usages.reduce(0) { $0 + $1.totalTokens }),
      agents: usages, models: live?.models ?? [], daily: days, subscription: live?.subscription)
    report.cursorAccount = live?.cursorAccount
    report.claudeAccount = live?.claudeAccount
    return report
  }
}

extension UsagePeriod {
  func dateBounds(now: Date, resetStart: Date? = nil) -> (String?, String) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.firstWeekday = 2
    calendar.minimumDaysInFirstWeek = 4
    let today = calendar.startOfDay(for: now)
    let end = self == .yesterday ? calendar.date(byAdding: .day, value: -1, to: today)! : today
    let start: Date?
    switch self {
    case .all: start = nil
    case .rtd: start = resetStart.map { calendar.startOfDay(for: $0) } ?? today
    case .today, .yesterday: start = end
    case .wtd: start = calendar.dateInterval(of: .weekOfYear, for: now)?.start
    case .mtd: start = calendar.dateInterval(of: .month, for: now)?.start
    case .ytd: start = calendar.dateInterval(of: .year, for: now)?.start
    case .week: start = calendar.date(byAdding: .day, value: -6, to: today)
    case .month: start = calendar.date(byAdding: .day, value: -29, to: today)
    }
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = "yyyy-MM-dd"
    return (start.map(formatter.string), formatter.string(from: end))
  }
}

struct MetricsArchiveFile {
  let url: URL
  /// The file this app kept before it wrote Windows' format (`metrics-history.json`), read once
  /// while the new one does not exist yet, and left as it is.
  var legacy: URL? = nil
  private var backup: URL { url.appendingPathExtension("bak") }

  private func decode(_ data: Data) throws -> MetricsArchive {
    let archive = try JSONDecoder().decode(MetricsArchive.self, from: data)
    guard archive.version == 1 else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return archive
  }

  /// The days of the old file: per harness, per day, with the day's date repeated.
  private struct LegacyArchive: Decodable {
    let version: Int
    let agents: [String: [String: DailyUsage]]
  }

  private func loadLegacy() throws -> MetricsArchive? {
    guard let legacy else { return nil }
    func decode(_ file: URL) throws -> MetricsArchive {
      let old = try JSONDecoder().decode(LegacyArchive.self, from: Data(contentsOf: file))
      guard old.version == 1 else { throw CocoaError(.fileReadCorruptFile) }
      var archive = MetricsArchive()
      archive.agents = old.agents
      return archive
    }
    // Its own recovery copy too, as the old file was read.
    let backup = legacy.appendingPathExtension("bak")
    let manager = FileManager.default
    guard manager.fileExists(atPath: legacy.path) else {
      return manager.fileExists(atPath: backup.path) ? try decode(backup) : nil
    }
    do { return try decode(legacy) } catch {
      guard manager.fileExists(atPath: backup.path) else { throw error }
      return try decode(backup)
    }
  }

  /// Whether the file itself can be read, not only its recovery copy.
  var primaryIsReadable: Bool { (try? decode(Data(contentsOf: url))) != nil }

  func load() throws -> MetricsArchive? {
    guard FileManager.default.fileExists(atPath: url.path) else {
      if FileManager.default.fileExists(atPath: backup.path) {
        return try decode(Data(contentsOf: backup))
      }
      return try loadLegacy()
    }
    do { return try decode(Data(contentsOf: url)) } catch {
      guard FileManager.default.fileExists(atPath: backup.path) else { throw error }
      return try decode(Data(contentsOf: backup))
    }
  }

  func save(_ archive: MetricsArchive) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    // Never replace the recovery copy with a corrupt primary file.
    if let previous = try? Data(contentsOf: url), (try? decode(previous)) != nil {
      try previous.write(to: backup, options: .atomic)
    }
    try JSONEncoder().encode(archive).write(to: url, options: .atomic)
  }
}

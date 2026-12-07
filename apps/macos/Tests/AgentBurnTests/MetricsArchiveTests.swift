import Foundation
import Testing

@testable import AgentBurn

private func snapshot(_ days: String) throws -> SummaryReport {
  try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(
      """
      {"totals":{"totalCost":0,"totalTokens":0},"agents":[{"agent":"cursor","totalCost":0,"totalTokens":0,"daily":[\(days)]}],"models":[]}
      """.utf8))
}

@Test func archivePreservesDeletedDaysWithoutAddingDuplicateSnapshots() throws {
  var archive = MetricsArchive()
  let full = try snapshot(
    """
    {"date":"2026-08-31","cost":20,"tokens":200},{"date":"2026-09-01","cost":10,"tokens":100}
    """)
  archive.ingest(full)
  archive.ingest(full)
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":15,"tokens":150}
      """))
  let report = archive.report(period: .all, live: nil)
  #expect(report.totals.totalCost == 35)
  #expect(report.totals.totalTokens == 350)
  #expect(report.daily?.count == 2)
}

@Test func allTimeSnapshotReplacesReportedDay() throws {
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":20,"tokens":200}
      """), policy: .replaceReportedDays)
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":5,"tokens":50}
      """), policy: .replaceReportedDays)
  #expect(archive.report(period: .all, live: nil).totals.totalCost == 5)
  #expect(archive.report(period: .all, live: nil).totals.totalTokens == 50)
}

@Test func filteredSnapshotDoesNotInflateExistingDay() throws {
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":10,"tokens":100}
      """), policy: .replaceReportedDays)
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":20,"tokens":100}
      """), policy: .fillMissingDays)
  #expect(archive.report(period: .all, live: nil).totals.totalCost == 10)
  #expect(archive.report(period: .all, live: nil).totals.totalTokens == 100)
}

@Test func filteredSnapshotFillsMissingDayOnly() throws {
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":10,"tokens":100}
      """), policy: .replaceReportedDays)
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-08-31","cost":8,"tokens":80}
      """), policy: .fillMissingDays)
  #expect(archive.report(period: .all, live: nil).totals.totalCost == 18)
}

@Test func archivePreservesCursorModelDailySpend() throws {
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":10,"tokens":100,"cursorModelsCost":3,"cursorModelsTokens":30}
      """))
  let day = archive.report(period: .all, live: nil).daily?.first
  #expect(day?.cursorModelsCost == 3)
  #expect(day?.cursorModelsTokens == 30)
}

@Test func laterAllTimeSnapshotKeepsDaysItNoLongerReports() throws {
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-08-31","cost":20,"tokens":200},{"date":"2026-09-01","cost":10,"tokens":100}
      """), policy: .replaceReportedDays)
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":9,"tokens":90}
      """), policy: .replaceReportedDays)
  let report = archive.report(period: .all, live: nil)
  #expect(report.totals.totalCost == 29)
  #expect(report.daily?.map(\.date) == ["2026-08-31", "2026-09-01"])
}

@Test func metricsIngestPolicyTreatsOnlyAllAsReplace() {
  #expect(metricsIngestPolicy(for: "all") == .replaceReportedDays)
  #expect(metricsIngestPolicy(for: "all:codex") == .replaceReportedDays)
  #expect(metricsIngestPolicy(for: "today") == .fillMissingDays)
  #expect(metricsIngestPolicy(for: "today:codex") == .fillMissingDays)
  #expect(metricsIngestPolicy(for: "month") == .fillMissingDays)
}

@Test func metricsIngestOrderAppliesNewestAllLast() {
  let items = [
    ("all:cursor", Date(timeIntervalSince1970: 1)),
    ("all", Date(timeIntervalSince1970: 3)),
    ("today:codex", Date(timeIntervalSince1970: 4)),
    ("all:codex", Date(timeIntervalSince1970: 2)),
  ]
  #expect(
    items.sorted(by: metricsIngestOrder).map(\.0)
      == ["all:cursor", "all:codex", "all", "today:codex"])
}

@Test func newestAllSnapshotWinsOverStaleAgentAll() throws {
  var archive = MetricsArchive()
  let stale = try snapshot(
    """
    {"date":"2026-09-09","cost":100,"tokens":100}
    """)
  let latest = try snapshot(
    """
    {"date":"2026-09-09","cost":531,"tokens":500}
    """)
  let items: [(String, Date, SummaryReport)] = [
    ("all:cursor", Date(timeIntervalSince1970: 1), stale),
    ("all", Date(timeIntervalSince1970: 3), latest),
    ("today:codex", Date(timeIntervalSince1970: 4), stale),
  ]
  for (key, _, report) in items.sorted(by: { metricsIngestOrder(($0.0, $0.1), ($1.0, $1.1)) }) {
    archive.ingest(report, policy: metricsIngestPolicy(for: key))
  }
  #expect(archive.report(period: .all, live: nil).totals.totalCost == 531)
}

@Test func archiveFiltersCalendarMonthAndSurvivesDiskRoundTrip() throws {
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-08-31","cost":20,"tokens":200},{"date":"2026-09-01","cost":10,"tokens":100}
      """))
  let restored = try JSONDecoder().decode(MetricsArchive.self, from: JSONEncoder().encode(archive))
  let now = try Date("2026-09-05T12:00:00Z", strategy: .iso8601)
  #expect(restored.report(period: .mtd, live: nil, now: now).totals.totalCost == 10)
  #expect(restored.report(period: .all, live: nil, now: now).totals.totalCost == 30)
}

@Test func archiveFiltersResetToDateFromLastReset() throws {
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-08-31","cost":20,"tokens":200},{"date":"2026-09-01","cost":10,"tokens":100}
      """))
  let now = try Date("2026-09-05T12:00:00Z", strategy: .iso8601)
  let reset = try Date("2026-09-01T00:00:00Z", strategy: .iso8601)
  #expect(
    archive.report(period: .rtd, live: nil, now: now, resetStart: reset).totals.totalCost == 10)
}

@Test func archiveRecoversPreviousFileWhenPrimaryIsCorrupted() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let file = MetricsArchiveFile(url: folder.appendingPathComponent("metrics.json"))
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-01","cost":20,"tokens":200}
      """))
  try file.save(archive)
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-09-02","cost":5,"tokens":50}
      """))
  try file.save(archive)
  try Data("broken".utf8).write(to: file.url)
  let restored = try file.load()
  #expect(restored?.report(period: .all, live: nil).totals.totalCost == 20)
}

@Test @MainActor func storeShowsArchivedMetricsWithoutAnySourceReports() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  var archive = MetricsArchive()
  archive.ingest(
    try snapshot(
      """
      {"date":"2026-08-31","cost":20,"tokens":200}
      """))
  try MetricsArchiveFile(url: folder.appendingPathComponent("metrics-history.json")).save(archive)
  let suite = "AgentBurn.archive.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let store = UsageStore(defaults: defaults, period: .all, storageDirectory: folder)
  #expect(store.summary?.totals.totalCost == 20)
  #expect(store.summary?.totals.totalTokens == 200)
  #expect(store.knownAgents == ["cursor"])
}

@Test @MainActor func resetToDateFollowsTheFirstQuotaReading() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let day = DateFormatter()
  day.locale = Locale(identifier: "en_US_POSIX")
  day.dateFormat = "yyyy-MM-dd"
  let old = day.string(from: .now.addingTimeInterval(-10 * 86_400))
  let between = day.string(from: .now.addingTimeInterval(-4 * 86_400))
  let today = day.string(from: .now)
  var archive = MetricsArchive()
  archive.agents["codex"] = [
    old: DailyUsage(date: old, cost: 20, tokens: 200),
    today: DailyUsage(date: today, cost: 10, tokens: 100),
  ]
  try MetricsArchiveFile(url: folder.appendingPathComponent("metrics-history.json")).save(archive)
  let suite = "AgentBurn.rtd.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  defaults.set(true, forKey: "offline")
  let store = UsageStore(defaults: defaults, period: .rtd, storageDirectory: folder)
  store.selection = "codex"
  // No quota read yet: Reset to date shows all time.
  #expect(store.effectivePeriod == .all)
  #expect(store.summary?.totals.totalCost == 30)
  // The first reading puts the reset three days ago: the totals follow at once.
  let reading = QuotaReading(
    agent: "codex", observedAt: Date.now.timeIntervalSince1970 * 1000,
    window: QuotaWindow(
      windowMinutes: 10_080, usedPercent: 20, elapsedPercent: 3.0 / 7 * 100,
      apiEquivalentSpent: 10))
  try QuotaHistoryFile(directory: folder).commit([reading], source: "/usr/bin/false|/fixture")
  store.reloadQuotas()
  #expect(store.effectivePeriod == .rtd)
  #expect(store.summary?.totals.totalCost == 10)
}

@Test @MainActor func cursorHasNoResetToDate() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.rtd.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  defaults.set(true, forKey: "offline")
  // A stored Cursor credit window, which has a start but is not a reset cycle.
  let reading = QuotaReading(
    agent: "cursor", observedAt: Date.now.timeIntervalSince1970 * 1000,
    window: QuotaWindow(
      windowMinutes: 43_200, usedPercent: 20, elapsedPercent: 50, apiEquivalentSpent: 10))
  try QuotaHistoryFile(directory: folder).commit([reading], source: "/usr/bin/false|/fixture")
  let store = UsageStore(defaults: defaults, period: .rtd, storageDirectory: folder)
  store.selection = "cursor"
  #expect(store.forecast(for: "cursor") != nil)
  #expect(store.resetStartDate == nil)
  #expect(store.effectivePeriod == .all)
}

@Test @MainActor func resetToDateStartsWithTheCurrentWindowAfterAQuietCycle() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let day = DateFormatter()
  day.locale = Locale(identifier: "en_US_POSIX")
  day.dateFormat = "yyyy-MM-dd"
  let old = day.string(from: .now.addingTimeInterval(-10 * 86_400))
  let between = day.string(from: .now.addingTimeInterval(-4 * 86_400))
  let today = day.string(from: .now)
  var archive = MetricsArchive()
  archive.agents["codex"] = [
    old: DailyUsage(date: old, cost: 20, tokens: 200),
    today: DailyUsage(date: today, cost: 10, tokens: 100),
  ]
  try MetricsArchiveFile(url: folder.appendingPathComponent("metrics-history.json")).save(archive)
  // A reset seen 12 days ago, then a cycle that stays at 0% into the current one (started three
  // days ago): no new reset is detected.
  let reading = { (daysAgo: Double, used: Double, elapsedDays: Double) in
    QuotaReading(
      agent: "codex", observedAt: (Date.now.timeIntervalSince1970 - daysAgo * 86_400) * 1000,
      window: QuotaWindow(
        windowMinutes: 10_080, usedPercent: used, elapsedPercent: elapsedDays / 7 * 100,
        apiEquivalentSpent: 0))
  }
  try QuotaHistoryFile(directory: folder).commit(
    [reading(15, 50, 5), reading(12, 0, 1), reading(5, 0, 6), reading(0, 0, 3)],
    source: "/usr/bin/false|/fixture")
  let suite = "AgentBurn.rtd.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  defaults.set(true, forKey: "offline")
  let store = UsageStore(defaults: defaults, period: .rtd, storageDirectory: folder)
  store.selection = "codex"
  #expect(!store.resets(for: "codex").isEmpty)
  #expect(store.summary?.totals.totalCost == 10)
}

/// As on Windows, Reset to date reads its own report from the reset day: the page has its models.
@Test func resetToDateReadsFromTheResetDay() {
  let query = SummaryQuery(period: .rtd, agent: "codex", since: "20261206")
  #expect(query.arguments == ["summary", "--since", "20261206", "--value", "--agents", "codex"])
  #expect(query.cacheKey == "rtd@20261206:codex")
}

@Test @MainActor func resetToDateShowsTheModelsOfItsPeriod() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.rtd.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  defaults.set(true, forKey: "offline")
  // The week started three days ago: its report is read from that day.
  let compact = DateFormatter()
  compact.locale = Locale(identifier: "en_US_POSIX")
  compact.dateFormat = "yyyyMMdd"
  let since = compact.string(from: .now.addingTimeInterval(-3 * 86_400))
  let day = DateFormatter()
  day.locale = Locale(identifier: "en_US_POSIX")
  day.dateFormat = "yyyy-MM-dd"
  let today = day.string(from: .now)
  let report = SummaryReport(
    totals: Totals(totalCost: 4, totalTokens: 40),
    agents: [
      AgentUsage(
        agent: "codex", totalCost: 4, totalTokens: 40,
        models: [ModelUsage(model: "gpt-test", totalCost: 4, totalTokens: 40)],
        daily: [DailyUsage(date: today, cost: 4, tokens: 40)], tokenBreakdown: nil)
    ], models: [], daily: nil, subscription: nil)
  try ReportCacheFile(directory: folder).save(
    ReportCache(
      source: "/usr/bin/false|/fixture|true",
      summaries: ["rtd@\(since):codex": CachedReport(report: report, date: .now)],
      harnesses: [:]))
  try QuotaHistoryFile(directory: folder).commit(
    [
      QuotaReading(
        agent: "codex", observedAt: Date.now.timeIntervalSince1970 * 1000,
        window: QuotaWindow(
          windowMinutes: 10_080, usedPercent: 20, elapsedPercent: 3.0 / 7 * 100,
          apiEquivalentSpent: 10))
    ], source: "/usr/bin/false|/fixture")
  let store = UsageStore(defaults: defaults, period: .rtd, storageDirectory: folder)
  // The overview shows all time, without the report of a reset day.
  #expect(!store.hasPeriodDetails)
  store.selection = "codex"
  #expect(store.effectivePeriod == .rtd)
  #expect(store.hasPeriodDetails)
  #expect(
    store.summary?.agents.first { $0.agent == "codex" }?.models?.map(\.model) == ["gpt-test"])
}

/// The side bar's quota pills take the Windows colours: red under 20% left, orange under 50%,
/// green above, grey when the reading is not live.
@Test func quotaPillsFollowTheWindowsThresholds() {
  #expect(quotaPillTone(remaining: 19, stale: false) == .bad)
  #expect(quotaPillTone(remaining: 20, stale: false) == .mid)
  #expect(quotaPillTone(remaining: 49, stale: false) == .mid)
  #expect(quotaPillTone(remaining: 50, stale: false) == .ok)
  #expect(quotaPillTone(remaining: 93, stale: true) == .stale)
}

/// The quota line of the side bar, as `QuotaPills` on Windows: the session while one runs, grey
/// on its own once its reading is old; none beside a monthly quota; grey once the reading is old.
@Test func theSideBarQuotaLineFollowsWindows() {
  let now = Date.now
  func reading(minutes: Double, used: Double, elapsed: Double, age: TimeInterval) -> Forecast {
    Forecast(
      window: QuotaWindow(
        windowMinutes: minutes, usedPercent: used, elapsedPercent: elapsed, apiEquivalentSpent: 0),
      observedAt: now.addingTimeInterval(-age), isLive: true)
  }
  let weekly = reading(minutes: 10_080, used: 30, elapsed: 40, age: 10)
  let session = reading(minutes: 300, used: 60, elapsed: 50, age: 10)
  #expect(
    quotaPillsState(weekly: weekly, session: session, now: now)
      == QuotaPillsState(
        session: 40, sessionStale: false, weekly: 70, stale: false, label: "5h · Quota · 7d"))
  let oldSession = reading(minutes: 300, used: 60, elapsed: 50, age: 600)
  #expect(quotaPillsState(weekly: weekly, session: oldSession, now: now).sessionStale)
  #expect(!quotaPillsState(weekly: weekly, session: oldSession, now: now).stale)
  let ended = reading(minutes: 300, used: 60, elapsed: 99, age: 600)
  #expect(
    quotaPillsState(weekly: weekly, session: ended, now: now)
      == QuotaPillsState(
        session: nil, sessionStale: false, weekly: 70, stale: false, label: "7d quota"))
  let monthly = reading(minutes: 43_200, used: 10, elapsed: 20, age: 10)
  #expect(
    quotaPillsState(weekly: monthly, session: session, now: now)
      == QuotaPillsState(
        session: nil, sessionStale: false, weekly: 90, stale: false, label: "30d quota"))
  let oldWeekly = reading(minutes: 10_080, used: 30, elapsed: 40, age: 600)
  let both = quotaPillsState(weekly: oldWeekly, session: session, now: now)
  #expect(both.stale && both.sessionStale)
}

/// Under Reset to date the side bar counts each subscription from its own reset day and the other
/// pages over all time, as on Windows, whatever page is open. Other periods give the period's
/// spend: 0 for a harness used before, as Windows' `filterReport` keeps it, nothing for one never
/// used.
@Test @MainActor func theSideBarCountsEachSubscriptionFromItsReset() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let day = DateFormatter()
  day.locale = Locale(identifier: "en_US_POSIX")
  day.dateFormat = "yyyy-MM-dd"
  let old = day.string(from: .now.addingTimeInterval(-10 * 86_400))
  let between = day.string(from: .now.addingTimeInterval(-4 * 86_400))
  let today = day.string(from: .now)
  var archive = MetricsArchive()
  for agent in ["codex", "hermes"] {
    archive.agents[agent] = [
      old: DailyUsage(date: old, cost: 20, tokens: 200),
      today: DailyUsage(date: today, cost: 10, tokens: 100),
    ]
  }
  // Between Claude's reset (5 days ago) and Codex's (3 days ago).
  archive.agents["codex"]?[between] = DailyUsage(date: between, cost: 3, tokens: 30)
  archive.agents["claude"] = [
    old: DailyUsage(date: old, cost: 5, tokens: 50),
    between: DailyUsage(date: between, cost: 7, tokens: 70),
  ]
  try MetricsArchiveFile(url: folder.appendingPathComponent("metrics-history.json")).save(archive)
  let suite = "AgentBurn.sidebar.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  defaults.set(true, forKey: "offline")
  let observed = Date.now.timeIntervalSince1970 * 1000
  try QuotaHistoryFile(directory: folder).commit(
    [
      QuotaReading(
        agent: "codex", observedAt: observed,
        window: QuotaWindow(
          windowMinutes: 10_080, usedPercent: 20, elapsedPercent: 3.0 / 7 * 100,
          apiEquivalentSpent: 10)),
      QuotaReading(
        agent: "claude", observedAt: observed,
        window: QuotaWindow(
          windowMinutes: 10_080, usedPercent: 10, elapsedPercent: 5.0 / 7 * 100,
          apiEquivalentSpent: 0)),
    ], source: "/usr/bin/false|/fixture")
  let store = UsageStore(defaults: defaults, period: .rtd, storageDirectory: folder)
  for page in ["summary", "claude"] {
    store.selection = page
    #expect(store.sidebarSpend(for: "codex") == 10)
    #expect(store.sidebarSpend(for: "claude") == 7)
    #expect(store.sidebarSpend(for: "hermes") == 30)
    #expect(store.sidebarSpend(for: nil) == 75)
  }
  let allTime = UsageStore(defaults: defaults, period: .all, storageDirectory: folder)
  #expect(allTime.sidebarSpend(for: "codex") == 33)
  #expect(allTime.sidebarSpend(for: "claude") == 12)
  #expect(allTime.sidebarSpend(for: nil) == 75)
  let todayOnly = UsageStore(defaults: defaults, period: .today, storageDirectory: folder)
  #expect(todayOnly.sidebarSpend(for: "codex") == 10)
  #expect(todayOnly.sidebarSpend(for: "claude") == 0)
  #expect(todayOnly.sidebarSpend(for: "cursor") == nil)
  #expect(todayOnly.sidebarSpend(for: nil) == 20)
}

import Foundation
import Testing

@testable import AgentBurn

private func reading(_ percent: Double = 14, date: Date = .now) -> QuotaReading {
  QuotaReading(
    agent: "codex", observedAt: date.timeIntervalSince1970 * 1000,
    window: QuotaWindow(
      windowMinutes: 10080, usedPercent: percent, elapsedPercent: 20, apiEquivalentSpent: 0))
}

private func reading(
  _ percent: Double, elapsed: Double, date: Date, agent: String = "codex"
) -> QuotaReading {
  QuotaReading(
    agent: agent, observedAt: date.timeIntervalSince1970 * 1000,
    window: QuotaWindow(
      windowMinutes: 10080, usedPercent: percent, elapsedPercent: elapsed, apiEquivalentSpent: 0))
}

@Test func quotaHistoryCountsScheduledAndPossibleResets() {
  var history = QuotaHistory()
  let start = Date(timeIntervalSince1970: 1_000_000)
  history.record(reading(90, elapsed: 95, date: start), source: "test")
  history.record(reading(4, elapsed: 2, date: start.addingTimeInterval(60)), source: "test")
  history.record(reading(50, elapsed: 40, date: start.addingTimeInterval(120)), source: "test")
  history.record(reading(8, elapsed: 41, date: start.addingTimeInterval(180)), source: "test")
  let resets = history.resets(agent: "codex", source: "test")
  #expect(resets.map(\.scheduled) == [true, false])
  #expect(resets.count == 2)
}

@Test func quotaHistoryDropsOverCountsContradictedWithinTheSameWindow() {
  var history = QuotaHistory()
  let start = Date(timeIntervalSince1970: 1_000_000)
  let week = 10080.0 * 60
  // Same window: elapsed advances with the clock, so every reading shares one start.
  for (index, used) in [40.0, 42, 85, 87, 43, 88, 44].enumerated() {
    let offset = Double(index) * 600
    history.record(
      reading(used, elapsed: 50 + offset / week * 100, date: start.addingTimeInterval(offset)),
      source: "test")
  }
  // A genuine reset starts a new window and is still kept and counted.
  history.record(reading(1, elapsed: 0.5, date: start.addingTimeInterval(4_800)), source: "test")

  let remaining = history.samples(agent: "codex", source: "test").map(\.remaining)
  #expect(remaining == [60, 58, 57, 56, 99])
  #expect(history.resets(agent: "codex", source: "test").count == 1)
}

@Test func quotaHistoryHoldsAnUnconfirmedWeeklySpikeBack() {
  var history = QuotaHistory()
  let start = Date(timeIntervalSince1970: 1_000_000)
  let week = 10080.0 * 60
  func record(_ used: Double, after offset: TimeInterval) {
    history.record(
      reading(used, elapsed: 50 + offset / week * 100, date: start.addingTimeInterval(offset)),
      source: "test")
  }
  for (index, used) in [50.0, 100, 50, 100].enumerated() { record(used, after: Double(index) * 60) }
  #expect(history.current(agent: "codex", source: "test")?.window.usedPercent == 50)
  #expect(history.samples(agent: "codex", source: "test").map(\.remaining) == [50, 50])
  #expect(history.resets(agent: "codex", source: "test").isEmpty)

  // Half an hour without a lower reading confirms the new level.
  record(100, after: 2_400)
  #expect(history.current(agent: "codex", source: "test")?.window.usedPercent == 100)
  #expect(history.samples(agent: "codex", source: "test").map(\.remaining) == [50, 50, 0, 0])
}

@Test func aClosedCycleDoesNotEndOnAnOverCount() {
  var history = QuotaHistory()
  let start = Date(timeIntervalSince1970: 1_000_000)
  let week = 10080.0 * 60
  for (offset, used) in [(0.0, 49.0), (600, 99)] {
    history.record(
      reading(used, elapsed: 50 + offset / week * 100, date: start.addingTimeInterval(offset)),
      source: "test")
  }
  // The next cycle starts before any lower reading confirmed or contradicted the 99%.
  history.record(reading(1, elapsed: 0.5, date: start.addingTimeInterval(4_800)), source: "test")
  #expect(history.samples(agent: "codex", source: "test").map(\.remaining) == [51, 99])
}

@Test func theMeterAndTheHistoryWeighTheSameRecentReadings() {
  var history = QuotaHistory()
  let start = Date(timeIntervalSince1970: 1_000_000)
  let week = 10080.0 * 60
  func record(_ used: Double, after offset: TimeInterval) {
    history.record(
      reading(used, elapsed: 50 + offset / week * 100, date: start.addingTimeInterval(offset)),
      source: "test")
  }
  // The end of the previous cycle, then a replay of it between two readings of the current one.
  history.record(reading(60, elapsed: 98, date: start.addingTimeInterval(-600)), source: "test")
  record(8, after: 0)
  history.record(
    reading(70, elapsed: 98 + 900 / week * 100, date: start.addingTimeInterval(300)),
    source: "test")
  record(10, after: 600)
  record(24, after: 900)
  #expect(history.current(agent: "codex", source: "test")?.window.usedPercent == 10)
  #expect(history.samples(agent: "codex", source: "test").last?.remaining == 90)
}

@Test func aWeeklyRiseNearZeroIsNotHeldBack() {
  var history = QuotaHistory()
  let start = Date(timeIntervalSince1970: 1_000_000)
  let week = 10080.0 * 60
  for (index, used) in [1.0, 7].enumerated() {
    let offset = Double(index) * 600
    history.record(
      reading(used, elapsed: 10 + offset / week * 100, date: start.addingTimeInterval(offset)),
      source: "test")
  }
  #expect(history.current(agent: "codex", source: "test")?.window.usedPercent == 7)
}

@Test func quotaHistoryShowsFastSessionGrowthAsIs() {
  var history = QuotaHistory()
  let start = Date(timeIntervalSince1970: 1_000_000)
  for (index, used) in [10.0, 30].enumerated() {
    history.record(
      QuotaReading(
        agent: "claude-session",
        observedAt: (start.timeIntervalSince1970 + Double(index) * 60) * 1000,
        window: QuotaWindow(
          windowMinutes: 300, usedPercent: used, elapsedPercent: 20 + Double(index) / 3,
          apiEquivalentSpent: 0)),
      source: "test")
  }
  #expect(history.current(agent: "claude-session", source: "test")?.window.usedPercent == 30)
}

@Test func quotaHistorySurvivesCollectorFailureAndCorruptPrimary() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = QuotaHistoryFile(directory: directory)
  var history = QuotaHistory()
  history.record(reading(), source: "test")
  try file.save(history)
  history.fail(agent: "codex", source: "test", message: "Network unavailable")
  try file.save(history)
  #expect(try file.load()?.latest(agent: "codex", source: "test")?.window.usedPercent == 14)
  try Data("broken".utf8).write(to: file.url)
  #expect(try file.load()?.latest(agent: "codex", source: "test")?.window.usedPercent == 14)
}

@Test func quotaCommitsMergeConcurrentWritersAndJournalEveryReading() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = QuotaHistoryFile(directory: directory)
  let source = "|/a,/b"
  let start = Date(timeIntervalSince1970: 1_800_000_000)
  var existing = QuotaHistory()
  existing.record(reading(10, elapsed: 5, date: start, agent: "claude"), source: source)
  try file.save(existing)
  // A stale in-memory copy from another writer must not erase the collector's row.
  try file.commit(
    [reading(20, elapsed: 6, date: start.addingTimeInterval(60), agent: "claude")], source: source)
  try file.commit(
    [reading(30, elapsed: 7, date: start.addingTimeInterval(60), agent: "claude-session")],
    source: source)
  let merged = try #require(try file.load())
  #expect(merged.samples(agent: "claude", source: source).map(\.remaining) == [90, 80])
  #expect(merged.latest(agent: "claude-session", source: source)?.window.usedPercent == 30)

  let csv = try String(contentsOf: file.journal.url, encoding: .utf8)
  #expect(csv.split(separator: "\n").count == 4)
  #expect(csv.hasPrefix(QuotaJournal.header.joined(separator: ",")))
  #expect(csv.contains("\"|/a,/b\",claude,10080,20,80,6"))

  try FileManager.default.removeItem(at: file.url)
  try Data("broken".utf8).write(to: file.url.appendingPathExtension("bak"))
  let rebuilt = try #require(try file.load())
  #expect(rebuilt.samples(agent: "claude", source: source).map(\.remaining) == [90, 80])
  #expect(
    rebuilt.latest(agent: "claude-session", source: source)?.date == start.addingTimeInterval(60))
}

@Test func claudeSessionReadingUsesProviderObservationTime() throws {
  let observed = Date(timeIntervalSince1970: 1_800_000_000)
  let account = ClaudeAccount(
    sessionUsedPercent: 40,
    sessionResetsAtMs: observed.addingTimeInterval(3 * 3600)
      .timeIntervalSince1970 * 1000,
    observedAtMs: observed.timeIntervalSince1970 * 1000)
  let session = try #require(
    claudeSessionReading(account, now: observed.addingTimeInterval(600)))
  #expect(session.date == observed)
  #expect(abs(session.window.elapsedPercent - 40) < 0.001)
}

@Test func quotaHistoryRejectsInvalidAndDuplicateMeasurements() {
  var history = QuotaHistory()
  let sample = reading()
  history.record(sample, source: "test")
  history.record(sample, source: "test")
  history.record(reading(-1), source: "test")
  #expect(history.samples(agent: "codex", source: "test").count == 1)
  #expect(history.latest(agent: "codex", source: "other") == nil)
}

@Test @MainActor func quotaGraphLoadsWithoutCLIOrReportCache() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let suite = "quota-test-\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suite)!
  defer {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: directory)
  }
  defaults.set("/missing/cli", forKey: "cliPath")
  defaults.set("/test/codex", forKey: "codexHomes")
  var history = QuotaHistory()
  history.record(reading(), source: "/missing/cli|/test/codex")
  try QuotaHistoryFile(directory: directory).save(history)
  let store = UsageStore(defaults: defaults, storageDirectory: directory)
  #expect(store.forecast(for: "codex")?.remaining == 86)
  #expect(store.samples(for: "codex").map(\.remaining) == [100, 86])
}

@Test func headlessCollectorPersistsSuccessWhileAnotherProviderFails() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  let executable = directory.appendingPathComponent("quota fixture")
  let json = String(decoding: try JSONEncoder().encode(reading()), as: UTF8.self)
  try Data(
    """
    #!/bin/sh
    [ "$AI_USAGE_RADAR_QUOTA_ONLY" = 1 ] || exit 3
    [ "$2" = codex ] || exit 4
    printf '%s' '\(json)'
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  let config = QuotaCollectorConfig(customPath: executable.path, codexHomes: "/test")
  try config.save(directory: directory)
  try await QuotaCollector.collect(directory: directory)
  let saved = try #require(try QuotaHistoryFile(directory: directory).load())
  #expect(saved.latest(agent: "codex", source: config.source)?.window.usedPercent == 14)
  #expect(saved.failures[config.source]?["claude"] != nil)
  #expect(saved.samples(agent: "claude", source: config.source).isEmpty)
}

/// A disabled harness's quota is not read by the background collector; a config written before
/// the setting existed reads everything.
@Test func theCollectorSkipsDisabledHarnesses() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  let executable = directory.appendingPathComponent("quota fixture")
  let json = String(decoding: try JSONEncoder().encode(reading()), as: UTF8.self)
  try Data(
    """
    #!/bin/sh
    [ "$2" = codex ] || exit 4
    printf '%s' '\(json)'
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  let config = QuotaCollectorConfig(
    customPath: executable.path, codexHomes: "/test", disabled: ["claude", "cursor"])
  try config.save(directory: directory)
  try await QuotaCollector.collect(directory: directory)
  let saved = try #require(try QuotaHistoryFile(directory: directory).load())
  #expect(saved.latest(agent: "codex", source: config.source) != nil)
  #expect(saved.failures[config.source]?.keys.contains("claude") != true)
  #expect(saved.failures[config.source]?.keys.contains("cursor") != true)
  let old = try JSONDecoder().decode(
    QuotaCollectorConfig.self, from: Data(#"{"customPath":"","codexHomes":"/x"}"#.utf8))
  #expect(old.disabled == nil)
}

/// What the collector stores from one `harness codex` reading that carries the given session.
private func collectedSession(used: Double, elapsed: Double) async throws -> (
  history: QuotaHistory, source: String
) {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  var payload = try #require(
    try JSONSerialization.jsonObject(with: JSONEncoder().encode(reading())) as? [String: Any])
  payload["sessionWindow"] = [
    "windowMinutes": 300, "usedPercent": used, "elapsedPercent": elapsed,
    "apiEquivalentSpent": 0,
  ]
  let json = String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
  let executable = directory.appendingPathComponent("quota fixture")
  try Data(
    """
    #!/bin/sh
    [ "$2" = codex ] || exit 4
    printf '%s' '\(json)'
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  let config = QuotaCollectorConfig(customPath: executable.path, codexHomes: "/test")
  try config.save(directory: directory)
  try await QuotaCollector.collect(directory: directory)
  return (try #require(try QuotaHistoryFile(directory: directory).load()), config.source)
}

@Test func collectorStoresAUsedCodexSessionBesideTheWeek() async throws {
  let active = try await collectedSession(used: 20, elapsed: 30)
  #expect(
    active.history.latest(agent: "codex-session", source: active.source)?.window.usedPercent == 20)
  #expect(active.history.latest(agent: "codex", source: active.source)?.window.usedPercent == 14)
  // An untouched session resets a full window from now at every reading: nothing to store.
  let idle = try await collectedSession(used: 0, elapsed: 0.5)
  #expect(idle.history.latest(agent: "codex-session", source: idle.source) == nil)
  #expect(idle.history.latest(agent: "codex", source: idle.source) != nil)
}

@Test @MainActor func enabledButStalledCollectorRefreshesDisplayedQuota() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let suite = "quota-recovery-\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: directory)
  }
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  let executable = directory.appendingPathComponent("quota fixture")
  let payload = directory.appendingPathComponent("reading.json")
  try Data(
    """
    #!/bin/sh
    [ "$AI_USAGE_RADAR_QUOTA_ONLY" = 1 ] || exit 3
    [ "$2" = codex ] || exit 4
    cat '\(payload.path)'
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  defaults.set(executable.path, forKey: "cliPath")
  defaults.set("/test", forKey: "codexHomes")
  try JSONEncoder().encode(reading(58)).write(to: payload)
  let store = UsageStore(defaults: defaults, storageDirectory: directory)
  await store.collectQuotasNow()
  #expect(store.remainingPercent == 42)
  let next = Date.now.addingTimeInterval(61)
  try JSONEncoder().encode(reading(60)).write(to: payload)
  await store.refreshQuotasIfNeeded(backgroundAvailable: true, now: next)
  #expect(store.remainingPercent == 40)
  #expect(!store.quotaIsStale(at: .now))
  // A failing second provider must not trigger a retry on every five-second tick.
  try JSONEncoder().encode(reading(70)).write(to: payload)
  await store.refreshQuotasIfNeeded(backgroundAvailable: true)
  #expect(store.remainingPercent == 40)
}

// The reset cases of `quotaFilter.test.ts` in the Windows app: Claude's weekly limit can be reset
// before its fixed day, and its cycle goes on.
private let hour: TimeInterval = 3600

/// One weekly cycle read at these offsets (seconds) from `start` and usages: every reading shares
/// one window start, 10 % of the week (16.8 h) before `start`.
private func filtered(
  _ series: [(TimeInterval, Double)], from start: Date = Date(timeIntervalSince1970: 1_000_000)
) -> (kept: [QuotaReading], history: QuotaHistory) {
  var history = QuotaHistory()
  let week = 10080.0 * 60
  for (offset, used) in series {
    history.record(
      reading(used, elapsed: 10 + offset / week * 100, date: start.addingTimeInterval(offset)),
      source: "test")
  }
  return (history.cycleConsistentReadings(agent: "codex", source: "test"), history)
}

@Test func aResetInsideTheCycleKeepsTheReadingsBeforeItTheFirstOneAfterItMarked() {
  let (kept, history) = filtered([
    (0, 1), (20 * hour, 41), (48 * hour, 93), (49 * hour, 0), (50 * hour, 2), (60 * hour, 7),
  ])
  #expect(kept.map(\.window.usedPercent) == [1, 41, 93, 0, 2, 7])
  #expect(kept.map(\.reset) == [false, false, false, true, false, false])
  #expect(history.current(agent: "codex", source: "test")?.window.usedPercent == 7)
  // The chart rises back at the reset, a reset that was not the scheduled one.
  #expect(history.samples(agent: "codex", source: "test").map(\.remaining) == [99, 59, 7, 100, 98, 93])
  #expect(history.resets(agent: "codex", source: "test").map(\.scheduled) == [false])
}

@Test func aResetWhileTheAppWasClosedIsFoundAgainstTheLastReadingBeforeIt() {
  let (kept, _) = filtered([(0, 60), (2 * hour, 70), (14 * hour, 5), (15 * hour, 6)])
  #expect(kept.map(\.window.usedPercent) == [60, 70, 5, 6])
  #expect(kept.map(\.reset) == [false, false, true, false])
}

@Test func anOverCountThatFallsBackIsNoResetEvenAfterTheAppWasClosed() {
  let (kept, _) = filtered([
    (0, 45), (11 * hour, 99), (11 * hour + 600, 99), (11 * hour + 2400, 49), (12 * hour, 50),
  ])
  #expect(kept.map(\.window.usedPercent) == [45, 49, 50])
  #expect(kept.allSatisfy { !$0.reset })
}

@Test func oneLowReadingTheNextOneContradictsIsNoReset() {
  let (kept, _) = filtered([(0, 90), (600, 92), (1200, 0), (1800, 93)])
  #expect(kept.allSatisfy { !$0.reset })
}

@Test func anOverCountReadJustBeforeClosingIsNoResetWhenUsageResumesLower() {
  // The lower readings came over six hours before the fall, but within six hours of the spike.
  let (kept, _) = filtered([
    (0, 45), (hour, 47), (8 * hour, 99), (8 * hour + 600, 99), (16 * hour, 49),
    (16 * hour + 600, 50),
  ])
  #expect(kept.map(\.window.usedPercent) == [45, 47, 49, 50])
  #expect(kept.allSatisfy { !$0.reset })
}

@Test func aResetIsConfirmedByANextReadingAPointAboveIt() {
  let (kept, _) = filtered([(0, 80), (600, 79), (1200, 59), (1800, 60)])
  #expect(kept.map(\.reset) == [false, false, true, false])
}

@Test func aResetWhileTheAppWasClosedLongIsMeasuredAgainstTheLevelHeldBeforeClosing() {
  let (kept, _) = filtered([
    (hour, 50), (2 * hour, 60), (3 * hour, 70), (4 * hour, 80), (5 * hour, 85), (6 * hour, 85),
    (18 * hour, 35), (19 * hour, 36),
  ])
  #expect(kept.map(\.window.usedPercent) == [50, 60, 70, 80, 85, 85, 35, 36])
  #expect(kept[6].reset)
}

@Test func aLowReadingIsNoResetWhenTheNextOneIsFarAboveIt() {
  let (kept, _) = filtered([(0, 80), (600, 79), (1200, 42), (1800, 60), (2400, 61)])
  #expect(kept.allSatisfy { !$0.reset })
}

@Test func theResetMarkIsNeverStored() throws {
  var marked = reading(30)
  marked.reset = true
  let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(marked)) as? [String: Any]
  #expect(json?["reset"] == nil)
  #expect(json?["observedAt"] != nil)
}

@Test func theCycleChartKeepsTheReadingsBeforeAResetInsideTheCycle() {
  let (kept, history) = filtered([
    (0, 1), (20 * hour, 41), (48 * hour, 93), (49 * hour, 0), (50 * hour, 2), (60 * hour, 7),
  ])
  let last = kept.last!
  let forecast = Forecast(window: last.window, observedAt: last.date)
  let samples = history.samples(agent: "codex", source: "test")
  // Until reset and Reset to today: the cycle's start at 100 %, then every reading.
  for range in [QuotaChartRange.rte, .rtd] {
    #expect(
      quotaChartSamples(samples, range: range, forecast: forecast, now: last.date).map(\.remaining)
        == [100, 99, 59, 7, 100, 98, 93])
  }
  // A rise the archive did not mark still starts the chart again, after the cycle's start.
  let unmarked = samples.map { QuotaSample(date: $0.date, remaining: $0.remaining) }
  #expect(
    quotaChartSamples(unmarked, range: .rte, forecast: forecast, now: last.date).map(\.remaining)
      == [100, 100, 98, 93])
}

@Test func theMarkFallsOnTheFirstReadingKeptAndTheDayCountsIt() {
  // 10 is the drop, but 5 after it shows it was an over-count: the part starts at 5. Read from
  // 10:00 local time, the cycle having started the day before: 90 is the starting point.
  let morning = Calendar.current.date(
    from: DateComponents(year: 2026, month: 11, day: 4, hour: 10))!
  let (kept, _) = filtered(
    [(0, 90), (600, 92), (1200, 10), (1800, 5), (2400, 8)], from: morning)
  #expect(kept.map(\.window.usedPercent) == [90, 92, 5, 8])
  #expect(kept.map(\.reset) == [false, false, true, false])
  let day = limitDays(limitCycles(kept), now: kept.last!.date).last
  // 2 before the reset, then 5 and 3 after it.
  #expect(day?.measured == 10)
  #expect(day?.approx == 0)
}

@Test func twoResetsInsideOneCycleAreBothFound() {
  let (kept, _) = filtered([
    (0, 40), (hour, 80), (2 * hour, 5), (3 * hour, 6), (9 * hour, 40), (10 * hour, 50),
    (16 * hour, 70), (17 * hour, 2), (18 * hour, 3),
  ])
  #expect(kept.map(\.window.usedPercent) == [40, 80, 5, 6, 40, 50, 70, 2, 3])
  #expect(kept.map(\.reset) == [false, false, true, false, false, false, false, true, false])
}

@Test func aResetWithinSixHoursOfTheReadingBeforeIsMeasuredAgainstThoseHours() {
  // Six hours after the reading before: the whole six hours count, 45 among them, so 60 is no
  // reset. A second later the app counts as closed, only the last half hour counts, and it is.
  let before: [(TimeInterval, Double)] = [
    (0, 45), (hour, 48), (3 * hour, 80), (4 * hour, 85),
  ]
  let (held, _) = filtered(before + [(10 * hour, 60), (10 * hour + 600, 61)])
  #expect(held.map(\.window.usedPercent) == [45, 48, 60, 61])
  #expect(held.allSatisfy { !$0.reset })
  let (closed, _) = filtered(before + [(10 * hour + 1, 60), (10 * hour + 601, 61)])
  #expect(closed.map(\.window.usedPercent) == [45, 48, 80, 85, 60, 61])
  #expect(closed.map(\.reset) == [false, false, false, false, true, false])
}

@Test func aSavedChartPointHasNoResetMark() throws {
  let saved = Data(#"{"date":10,"remaining":40}"#.utf8)
  let point = try JSONDecoder().decode(QuotaSample.self, from: saved)
  #expect(point == QuotaSample(date: Date(timeIntervalSinceReferenceDate: 10), remaining: 40))
  #expect(!point.reset)
  let marked = QuotaSample(date: point.date, remaining: 40, reset: true)
  let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(marked)) as? [String: Any]
  #expect(json?["reset"] == nil)
  #expect(json?["remaining"] as? Double == 40)
}

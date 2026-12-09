import Foundation
import Testing

@testable import AgentBurn

private func object(_ url: URL) throws -> [String: Any] {
  try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
}

/// The days kept are written as Windows writes them (`daily-metrics.json`, `DailyStore`): one
/// source, `mac`, then harness, then day, with its tokens and cost.
@Test func dailyMetricsUseTheWindowsFormat() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  var archive = MetricsArchive()
  archive.agents["codex"] = ["2026-09-01": DailyUsage(date: "2026-09-01", cost: 2.5)]
  archive.agents["cursor"] = [
    "2026-09-02": DailyUsage(
      date: "2026-09-02", cost: 4, tokens: 40, cursorModelsCost: 1, cursorModelsTokens: 10)
  ]
  let file = MetricsArchiveFile(url: folder.appendingPathComponent("daily-metrics.json"))
  try file.save(archive)
  let saved = try object(file.url)
  #expect(saved["version"] as? Int == 1)
  #expect(Set(saved.keys) == ["version", "sources"])
  let mac = try #require((saved["sources"] as? [String: Any])?["mac"] as? [String: Any])
  let codex = try #require((mac["codex"] as? [String: Any])?["2026-09-01"] as? [String: Any])
  // Windows needs the tokens of every day; the date is the key, not repeated.
  #expect(codex["tokens"] as? Int == 0 && codex["cost"] as? Double == 2.5 && codex["date"] == nil)
  let restored = try #require(try file.load())
  #expect(restored.agents["codex"]?["2026-09-01"]?.cost == 2.5)
  #expect(restored.agents["cursor"]?["2026-09-02"]?.cursorModelsCost == 1)
}

/// The file kept before, `metrics-history.json`, is read while the new one does not exist yet,
/// and left as it is.
@Test func theOldMetricsFileIsReadOnce() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let legacy = folder.appendingPathComponent("metrics-history.json")
  try Data(
    """
    {"version":1,"savedAt":1,"agents":{"claude":{"2026-09-01":{"date":"2026-09-01","cost":3,"tokens":30}}}}
    """.utf8
  ).write(to: legacy)
  let file = MetricsArchiveFile(
    url: folder.appendingPathComponent("daily-metrics.json"), legacy: legacy)
  #expect(try file.load()?.agents["claude"]?["2026-09-01"]?.cost == 3)
  try file.save(MetricsArchive())
  #expect(try file.load()?.agents.isEmpty == true)
  #expect(FileManager.default.fileExists(atPath: legacy.path))
}

/// As Windows' `withArchive`: a period shows the days of its report, and the archived days the
/// report does not contain, inside the period.
@Test func aPeriodShowsItsReportAndTheArchivedDaysItLacks() throws {
  var archive = MetricsArchive()
  archive.agents["codex"] = [
    "2026-09-04": DailyUsage(date: "2026-09-04", cost: 4, tokens: 40),
    "2026-09-05": DailyUsage(date: "2026-09-05", cost: 1, tokens: 10),
  ]
  archive.agents["hermes"] = ["2026-08-01": DailyUsage(date: "2026-08-01", cost: 9, tokens: 90)]
  let live = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(
      """
      {"totals":{"totalCost":8,"totalTokens":80},"agents":[{"agent":"codex","totalCost":8,"totalTokens":80,"daily":[{"date":"2026-09-01","cost":2,"tokens":20},{"date":"2026-09-05","cost":6,"tokens":60}],"models":[{"model":"m","totalCost":8,"totalTokens":80}]}],"models":[]}
      """.utf8))
  let now = try Date("2026-09-05T12:00:00Z", strategy: .iso8601)
  // The report's day wins over the archived one; the archived day it lacks is added.
  let week = archive.report(period: .week, live: live, now: now)
  #expect(week.totals.totalCost == 12 && week.totals.totalTokens == 120)
  #expect(week.agents.map(\.agent) == ["codex"])
  #expect(week.agents.first?.models?.first?.model == "m")
  #expect(week.daily?.map(\.date) == ["2026-09-01", "2026-09-04", "2026-09-05"])
  // A report of a wider period gives only its days inside this one.
  #expect(archive.report(period: .today, live: live, now: now).totals.totalCost == 6)
  // Without a report, the archive alone.
  #expect(archive.report(period: .all, live: nil, now: now).totals.totalCost == 14)
}

@MainActor private func store(output: String, folder: URL, suite: String) throws -> UsageStore {
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let executable = folder.appendingPathComponent("fixture")
  try Data(
    """
    #!/bin/sh
    cd "$(dirname "$0")" || exit 1
    printf '%s\n' "$*" >> calls
    [ "$1" = summary ] || exit 2
    cat output.json
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  try Data(output.utf8).write(to: folder.appendingPathComponent("output.json"))
  let defaults = try #require(UserDefaults(suiteName: suite))
  defaults.set(executable.path, forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  defaults.set(false, forKey: "quotas")
  return UsageStore(defaults: defaults, period: .all, storageDirectory: folder)
}

private func scan(cost: Int, day: String) -> String {
  """
  {"totals":{"totalCost":\(cost),"totalTokens":30},"agents":[{"agent":"codex","totalCost":\(cost),"totalTokens":30,"daily":[{"date":"\(day)","cost":\(cost),"tokens":30}],"models":[{"model":"m","percentage":100,"totalCost":\(cost),"totalTokens":30}],"tokenBreakdown":{"input":10,"output":20,"cacheRead":0,"cacheWrite":0}}],"daily":[{"date":"\(day)","cost":\(cost),"tokens":30}],"models":[{"model":"m","percentage":100,"totalCost":\(cost),"totalTokens":30}],"pricing":{}}
  """
}

/// A full scan goes to `report-cache.json` as Windows writes it (the CLI's report as it came,
/// without its rates, dated in milliseconds), and its days to the archive only when read online.
/// The reports of the periods this app shows are kept apart, in `period-cache.json`.
@Test @MainActor func aFullScanIsSharedAsWindowsDoes() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.shared.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  let store = try store(output: scan(cost: 3, day: today), folder: folder, suite: suite)
  let before = Date.now.timeIntervalSince1970 * 1000
  await store.refresh()
  let shared = try object(folder.appendingPathComponent("report-cache.json"))
  #expect(shared["version"] as? Int == 1)
  let mac = try #require((shared["sources"] as? [String: Any])?["mac"] as? [String: Any])
  let loadedAt = try #require(mac["loadedAt"] as? Double)
  #expect(loadedAt >= before.rounded(.down) && loadedAt <= Date.now.timeIntervalSince1970 * 1000)
  let report = try #require(mac["report"] as? [String: Any])
  #expect(report["pricing"] == nil)
  #expect(((report["models"] as? [[String: Any]])?.first?["percentage"] as? Int) == 100)
  let days = try object(folder.appendingPathComponent("daily-metrics.json"))
  let codex = (days["sources"] as? [String: Any])?["mac"] as? [String: Any]
  #expect(((codex?["codex"] as? [String: Any])?[today] as? [String: Any])?["cost"] as? Int == 3)
  #expect(
    FileManager.default.fileExists(atPath: folder.appendingPathComponent("period-cache.json").path))
  // Offline, the scan is still the last one, but its days are not kept.
  try Data(scan(cost: 99, day: today).utf8).write(to: folder.appendingPathComponent("output.json"))
  store.offline = true
  await store.refresh()
  let offline = try object(folder.appendingPathComponent("report-cache.json"))
  let offlineReport = ((offline["sources"] as? [String: Any])?["mac"] as? [String: Any])?["report"]
  #expect(
    ((offlineReport as? [String: Any])?["totals"] as? [String: Any])?["totalCost"] as? Int == 99)
  let kept = try object(folder.appendingPathComponent("daily-metrics.json"))
  let keptCodex = (kept["sources"] as? [String: Any])?["mac"] as? [String: Any]
  #expect(((keptCodex?["codex"] as? [String: Any])?[today] as? [String: Any])?["cost"] as? Int == 3)
}

/// A period scan shows its own days but does not go to the archive, as on Windows.
@Test @MainActor func aPeriodScanIsNotKept() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.shared.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  let store = try store(output: scan(cost: 5, day: today), folder: folder, suite: suite)
  store.period = .today
  for _ in 0..<500 where store.summary == nil || store.isLoading {
    try await Task.sleep(for: .milliseconds(10))
  }
  #expect(store.summary?.totals.totalCost == 5)
  #expect(
    !FileManager.default.fileExists(
      atPath: folder.appendingPathComponent("daily-metrics.json").path))
  #expect(
    !FileManager.default.fileExists(atPath: folder.appendingPathComponent("report-cache.json").path)
  )
}

/// The old file's recovery copy is read too when the old file is missing or damaged.
@Test func theOldMetricsBackupIsReadToo() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let legacy = folder.appendingPathComponent("metrics-history.json")
  try Data(
    """
    {"version":1,"agents":{"claude":{"2026-09-01":{"date":"2026-09-01","cost":3,"tokens":30}}}}
    """.utf8
  ).write(to: legacy.appendingPathExtension("bak"))
  let file = MetricsArchiveFile(
    url: folder.appendingPathComponent("daily-metrics.json"), legacy: legacy)
  #expect(try file.load()?.agents["claude"]?["2026-09-01"]?.cost == 3)
  try Data("{".utf8).write(to: legacy)
  #expect(try file.load()?.agents["claude"]?["2026-09-01"]?.cost == 3)
}

/// A harness reported without its days keeps its total: its archived days are not added to it.
@Test func aReportWithoutDaysIsNotCountedTwice() throws {
  var archive = MetricsArchive()
  archive.agents["codex"] = ["2026-09-05": DailyUsage(date: "2026-09-05", cost: 10, tokens: 100)]
  let live = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(
      """
      {"totals":{"totalCost":10,"totalTokens":100},"agents":[{"agent":"codex","totalCost":10,"totalTokens":100}],"models":[]}
      """.utf8))
  let now = try Date("2026-09-05T12:00:00Z", strategy: .iso8601)
  let report = archive.report(period: .all, live: live, now: now)
  #expect(report.totals.totalCost == 10)
  // Its archived days still draw its chart.
  #expect(report.agents.first?.daily?.map(\.date) == ["2026-09-05"])
}

/// The journal keeps only full scans of the overview: a period's report restored as `all` would
/// replace the days kept.
@Test func theJournalKeepsOnlyFullScans() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let report = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(#"{"totals":{"totalCost":1,"totalTokens":1},"agents":[],"models":[]}"#.utf8))
  let journal = UsageJournal(directory: folder)
  try journal.record(
    ReportCache(
      source: "s", summaries: ["today": CachedReport(report: report, date: .now)], harnesses: [:]))
  #expect(try journal.latest(source: "s") == nil)
  try journal.record(
    ReportCache(
      source: "s", summaries: ["all~amp": CachedReport(report: report, date: .now)],
      harnesses: [:]))
  #expect(try journal.latest(source: "s")?.summaries["all"] != nil)
  // A line written before, which could hold a period's report, is never restored.
  let older = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: older) }
  try FileManager.default.createDirectory(at: older, withIntermediateDirectories: true)
  var line = try JSONEncoder().encode(
    UsageSnapshot(date: .now, source: "s", payload: try JSONEncoder().encode(report)))
  line.append(UInt8(ascii: "\n"))
  try line.write(to: older.appendingPathComponent("usage-journal.jsonl"))
  #expect(try UsageJournal(directory: older).latest(source: "s") == nil)
}

/// This app's old `report-cache.json` becomes `period-cache.json` and is set aside, so a copy of
/// the folder holds only Windows' file under that name.
@Test func theOldReportCacheIsSetAside() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let report = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(#"{"totals":{"totalCost":4,"totalTokens":4},"agents":[],"models":[]}"#.utf8))
  try JSONEncoder().encode(
    ReportCache(
      source: "s", summaries: ["today": CachedReport(report: report, date: .now)], harnesses: [:])
  ).write(to: folder.appendingPathComponent("report-cache.json"))
  let cache = try ReportCacheFile(directory: folder).load(source: "s")
  #expect(cache?.summaries["today"]?.report.totals.totalCost == 4)
  let manager = FileManager.default
  #expect(!manager.fileExists(atPath: folder.appendingPathComponent("report-cache.json").path))
  #expect(manager.fileExists(atPath: folder.appendingPathComponent("period-cache.json").path))
  #expect(
    manager.fileExists(atPath: folder.appendingPathComponent("report-cache.mac-old.json").path))
  #expect(try ReportCacheFile(directory: folder).load(source: "s")?.summaries["today"] != nil)
}

/// The shared report has every list and figure Windows checks, even when the CLI left one out.
@Test func theSharedReportHasWhatWindowsChecks() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let file = SharedReportFile(directory: folder)
  try file.save(
    output: Data(
      #"{"totals":{"totalCost":2,"totalTokens":2},"agents":[{"agent":"codex","totalCost":2,"totalTokens":2,"tokenBreakdown":{"input":2}}],"models":[],"daily":[{"date":"2026-09-01","cost":2}]}"#
        .utf8), loadedAt: .now)
  let saved = try object(file.url)
  let report = try #require(
    ((saved["sources"] as? [String: Any])?["mac"] as? [String: Any])?["report"] as? [String: Any])
  let agent = try #require((report["agents"] as? [[String: Any]])?.first)
  #expect(
    (agent["daily"] as? [Any])?.isEmpty == true && (agent["models"] as? [Any])?.isEmpty == true)
  #expect(
    agent["tokenBreakdown"] as? [String: Int] == [
      "input": 2, "output": 0, "cacheRead": 0, "cacheWrite": 0,
    ])
  #expect((report["daily"] as? [[String: Any]])?.first?["tokens"] as? Int == 0)
}

/// From a harness page too, a refresh is a full scan of every harness, shared with other devices;
/// a launch that changes nothing leaves the days file as it was.
@Test @MainActor func aRefreshFromAHarnessPageSharesTheFullScan() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.shared.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  let first = try store(output: scan(cost: 3, day: today), folder: folder, suite: suite)
  first.selection = "codex"
  first.period = .today
  await first.refresh()
  let shared = folder.appendingPathComponent("report-cache.json")
  #expect(FileManager.default.fileExists(atPath: shared.path))
  let days = folder.appendingPathComponent("daily-metrics.json")
  let written = try days.resourceValues(forKeys: [.contentModificationDateKey])
    .contentModificationDate
  try await Task.sleep(for: .milliseconds(1100))
  _ = try store(output: scan(cost: 3, day: today), folder: folder, suite: suite)
  #expect(
    try days.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
      == written)
}

/// A damaged old `report-cache.json` is taken from its recovery copy, and set aside too.
@Test func aDamagedOldReportCacheIsTakenFromItsBackup() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let report = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(#"{"totals":{"totalCost":4,"totalTokens":4},"agents":[],"models":[]}"#.utf8))
  let legacy = folder.appendingPathComponent("report-cache.json")
  try JSONEncoder().encode(
    ReportCache(
      source: "s", summaries: ["today": CachedReport(report: report, date: .now)], harnesses: [:])
  ).write(to: legacy.appendingPathExtension("bak"))
  try Data("{".utf8).write(to: legacy)
  #expect(try ReportCacheFile(directory: folder).load(source: "s")?.summaries["today"] != nil)
  #expect(!FileManager.default.fileExists(atPath: legacy.path))
  #expect(
    FileManager.default.fileExists(atPath: folder.appendingPathComponent("period-cache.json").path))
}

/// A damaged `daily-metrics.json`, read from its recovery copy, is written again at launch.
@Test @MainActor func aDamagedDaysFileIsWrittenAgain() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.shared.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let file = MetricsArchiveFile(url: folder.appendingPathComponent("daily-metrics.json"))
  var archive = MetricsArchive()
  archive.agents["codex"] = ["2026-09-01": DailyUsage(date: "2026-09-01", cost: 2, tokens: 2)]
  try file.save(archive)
  try file.save(archive)
  try Data("{".utf8).write(to: file.url)
  #expect(!file.primaryIsReadable)
  let store = try store(output: scan(cost: 3, day: "2026-09-01"), folder: folder, suite: suite)
  #expect(file.primaryIsReadable && store.errors["archive"] == nil)
}

/// Null values from the CLI become what Windows checks: a zero or an empty list.
@Test func nullValuesAreSharedAsWindowsChecksThem() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let file = SharedReportFile(directory: folder)
  try file.save(
    output: Data(
      #"{"totals":{"totalCost":2,"totalTokens":2},"agents":[{"agent":"codex","totalCost":2,"totalTokens":2,"models":null,"tokenBreakdown":{"input":null},"daily":[{"date":"2026-09-01","cost":2,"tokens":null}]}],"models":null,"daily":null}"#
        .utf8), loadedAt: .now)
  let report = try #require(
    ((try object(file.url)["sources"] as? [String: Any])?["mac"] as? [String: Any])?["report"]
      as? [String: Any])
  let agent = try #require((report["agents"] as? [[String: Any]])?.first)
  #expect((agent["models"] as? [Any])?.isEmpty == true)
  #expect((agent["tokenBreakdown"] as? [String: Int])?["input"] == 0)
  #expect((agent["daily"] as? [[String: Any]])?.first?["tokens"] as? Int == 0)
  #expect(
    (report["models"] as? [Any])?.isEmpty == true && (report["daily"] as? [Any])?.isEmpty == true)
}

private func calls(_ folder: URL) -> [String] {
  ((try? String(contentsOf: folder.appendingPathComponent("calls"), encoding: .utf8)) ?? "")
    .split(separator: "\n").map(String.init)
}

/// Starts ⟳ once the store is idle and returns when its reads are queued (the store busy), so a
/// picker change made after it comes second.
@MainActor private func startRefresh(_ store: UsageStore) async throws -> Task<Void, Never> {
  for _ in 0..<500 where store.isLoading { try await Task.sleep(for: .milliseconds(10)) }
  let refresh = Task { await store.refresh() }
  for _ in 0..<1000 where !store.isLoading { await Task.yield() }
  #expect(store.isLoading)
  return refresh
}

/// ⟳ on the overview over all time, then another period before the read starts: the full scan
/// still runs. ⟳ on a period, then the overview over all time: the full scan runs once.
@Test @MainActor func aRefreshKeepsOneFullScan() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.shared.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  let store = try store(output: scan(cost: 3, day: today), folder: folder, suite: suite)
  let full = "summary --json --no-color"
  let first = try await startRefresh(store)
  store.period = .today
  await first.value
  for _ in 0..<500 where store.isLoading { try await Task.sleep(for: .milliseconds(10)) }
  #expect(calls(folder).filter { $0 == full }.count == 1)
  try FileManager.default.removeItem(at: folder.appendingPathComponent("calls"))
  let second = try await startRefresh(store)
  store.period = .all
  await second.value
  for _ in 0..<500 where store.isLoading { try await Task.sleep(for: .milliseconds(10)) }
  #expect(calls(folder).filter { $0 == full }.count == 1)
}

/// ⟳ on the overview over all time with a fresh report, then Reset to date (the same read with
/// quotas off) before the read starts: the forced read still runs.
@Test @MainActor func aForcedReadAskedAgainStaysForced() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.shared.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  let store = try store(output: scan(cost: 3, day: today), folder: folder, suite: suite)
  await store.refresh()
  try FileManager.default.removeItem(at: folder.appendingPathComponent("calls"))
  let refresh = try await startRefresh(store)
  store.period = .rtd
  await refresh.value
  for _ in 0..<500 where store.isLoading { try await Task.sleep(for: .milliseconds(10)) }
  #expect(calls(folder).filter { $0 == "summary --json --no-color" }.count == 1)
}

/// A damaged shared `report-cache.json` is set aside without replacing the old cache set aside
/// before.
@Test func theOldCacheSetAsideStays() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let aside = folder.appendingPathComponent("report-cache.mac-old.json")
  try Data("old".utf8).write(to: aside)
  try Data("{".utf8).write(to: folder.appendingPathComponent("report-cache.json"))
  _ = try ReportCacheFile(directory: folder).load(source: "s")
  #expect(try String(contentsOf: aside, encoding: .utf8) == "old")
  let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
  #expect(names.contains { $0.hasPrefix("report-cache.mac-old-") })
  #expect(!names.contains("report-cache.json"))
}

/// A damaged `daily-metrics.json` whose recovery copy holds no harness yet is written again too.
@Test @MainActor func aDamagedEmptyDaysFileIsWrittenAgain() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.shared.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let file = MetricsArchiveFile(url: folder.appendingPathComponent("daily-metrics.json"))
  try file.save(MetricsArchive())
  try file.save(MetricsArchive())
  try Data("{".utf8).write(to: file.url)
  let store = try store(output: scan(cost: 3, day: "2026-09-01"), folder: folder, suite: suite)
  #expect(file.primaryIsReadable && store.errors["archive"] == nil)
}

/// A scan whose `pricing` holds these models' input rates (the other rates fixed).
private func scan(day: String, rates: [String: Double], builtIn: Bool = false) -> String {
  let pricing = rates.sorted { $0.key < $1.key }.map {
    #""\#($0.key)":{"input":\#($0.value),"output":15,"cacheWrite":3.75,"cacheRead":0.3}"#
  }
  return scan(cost: 3, day: day).replacingOccurrences(
    of: #""pricing":{}"#,
    with: #""pricing":{"# + pricing.joined(separator: ",") + "}"
      + (builtIn ? #","pricingFallback":true"# : ""))
}

/// As on Windows (`cachedPricing`): only rates an online scan downloaded are kept for the next
/// launch, in their own table, the newest for each model; offline or built-in ones are shown for
/// the session only.
@Test @MainActor func onlyDownloadedRatesAreKeptForTheNextLaunch() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.rates.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  let output = folder.appendingPathComponent("output.json")
  func savedRates() -> [String: Double]? {
    ModelRatesFile(directory: folder).load()?.mapValues(\.input)
  }
  func launch() throws -> UsageStore {
    try store(output: String(contentsOf: output, encoding: .utf8), folder: folder, suite: suite)
  }
  let app = try store(
    output: scan(day: today, rates: ["m": 3, "n": 1]), folder: folder, suite: suite)
  await app.refresh()
  #expect(app.summary?.pricing?.mapValues(\.input) == ["m": 3, "n": 1])
  #expect(!app.usesBuiltInPrices)
  #expect(savedRates() == ["m": 3, "n": 1])
  // The period reports keep no rates.
  let periods = try String(
    contentsOf: folder.appendingPathComponent("period-cache.json"), encoding: .utf8)
  #expect(!periods.contains("pricing"))

  // A failed download: the built-in rate is shown, never saved.
  try Data(scan(day: today, rates: ["m": 9], builtIn: true).utf8).write(to: output)
  await app.refresh()
  #expect(app.summary?.pricing?.mapValues(\.input) == ["m": 9, "n": 1])
  #expect(app.usesBuiltInPrices)
  #expect(savedRates() == ["m": 3, "n": 1])
  #expect(try launch().summary?.pricing?.mapValues(\.input) == ["m": 3, "n": 1])

  // Offline: the CLI's own rates, unflagged, shown and not saved; the saved ones stay for a
  // launch offline.
  try Data(scan(day: today, rates: ["m": 7]).utf8).write(to: output)
  app.offline = true
  await app.refresh()
  #expect(app.summary?.pricing?["m"]?.input == 7)
  #expect(!app.usesBuiltInPrices)
  #expect(savedRates() == ["m": 3, "n": 1])
  #expect(try launch().summary?.pricing?.mapValues(\.input) == ["m": 3, "n": 1])
  app.offline = false

  // A download wins again, model by model: a scan without `n` leaves its rate.
  try Data(scan(day: today, rates: ["m": 5]).utf8).write(to: output)
  await app.refresh()
  #expect(app.summary?.pricing?.mapValues(\.input) == ["m": 5, "n": 1])
  #expect(!app.usesBuiltInPrices)
  #expect(savedRates() == ["m": 5, "n": 1])
}

/// A damaged saved rate is skipped alone; the table is first filled from the period reports that
/// kept their scan's rates before it existed.
@Test @MainActor func savedRatesSkipADamagedEntryAndStartFromOldReports() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.rates.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  // An old cache: two periods' reports, each with its scan's rates.
  func report(_ rates: [String: Double]) throws -> SummaryReport {
    try JSONDecoder().decode(
      SummaryReport.self, from: Data(scan(day: today, rates: rates).utf8))
  }
  let executable = folder.appendingPathComponent("fixture").path
  let old = ReportCache(
    source: executable + "|/fixture|false",
    summaries: [
      "all": CachedReport(report: try report(["m": 2, "n": 1]), date: .now.addingTimeInterval(-60)),
      "today": CachedReport(report: try report(["m": 4]), date: .now),
    ],
    harnesses: [:])
  try ReportCacheFile(directory: folder).save(old)
  let first = try store(output: scan(day: today, rates: [:]), folder: folder, suite: suite)
  #expect(first.summary?.pricing?.mapValues(\.input) == ["m": 4, "n": 1])
  #expect(ModelRatesFile(directory: folder).load()?.mapValues(\.input) == ["m": 4, "n": 1])

  try Data(
    #"""
    {"m":{"input":6,"output":15,"cacheWrite":3.75,"cacheRead":0.3},
     "bad":{"input":"6","output":15,"cacheWrite":3.75,"cacheRead":0.3},
     "short":{"input":6,"output":15,"cacheWrite":3.75}}
    """#.utf8
  ).write(to: ModelRatesFile(directory: folder).url)
  let next = try store(output: scan(day: today, rates: [:]), folder: folder, suite: suite)
  #expect(next.summary?.pricing?.mapValues(\.input) == ["m": 6])
}

/// The tag follows the report the page shows, as Windows' `detailFallback`, besides the full scan.
@Test @MainActor func theBuiltInPricesTagFollowsTheReportShown() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.rates.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let today = UsagePeriod.today.dateBounds(now: .now).1
  let app = try store(output: scan(day: today, rates: ["m": 3]), folder: folder, suite: suite)
  // Today's read falls back to the built-in prices, the full scan does not.
  try Data(scan(day: today, rates: ["m": 9], builtIn: true).utf8)
    .write(to: folder.appendingPathComponent("today.json"))
  try Data(
    """
    #!/bin/sh
    cd "$(dirname "$0")" || exit 1
    [ "$1" = summary ] || exit 2
    if [ "$2" = today ]; then cat today.json; else cat output.json; fi
    """.utf8
  ).write(to: folder.appendingPathComponent("fixture"))
  app.period = .today
  await app.refresh()
  #expect(app.usesBuiltInPrices)
  app.period = .all
  #expect(!app.usesBuiltInPrices)
  app.period = .today
  #expect(app.usesBuiltInPrices)
  // A full scan that falls back shows it on every page; an offline round trip forgets it with the
  // reports read before (the app reads again when the mode changes).
  try Data(scan(day: today, rates: ["m": 9], builtIn: true).utf8)
    .write(to: folder.appendingPathComponent("output.json"))
  app.period = .all
  await app.refresh()
  #expect(app.usesBuiltInPrices)
  app.offline = true
  await app.refresh()
  #expect(!app.usesBuiltInPrices)
  app.offline = false
  #expect(!app.usesBuiltInPrices)
}

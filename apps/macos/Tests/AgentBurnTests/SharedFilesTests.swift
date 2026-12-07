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
    [ "$1" = summary ] || exit 2
    cat "$(dirname "$0")/output.json"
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

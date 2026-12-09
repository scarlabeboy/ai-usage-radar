import Foundation
import Testing

@testable import AgentBurn

/// The groups of the settings follow `groupHarnesses` on Windows.
@Test func harnessGroupsFollowWindows() {
  let groups = harnessGroups(seen: ["claude", "codex", "opencode"], disabled: ["opencode"])
  #expect(groups.active == ["claude", "codex"])
  #expect(groups.disabled == ["opencode"])
  #expect(!groups.undetected.contains("claude") && !groups.undetected.contains("opencode"))
  #expect(groups.undetected.contains("amp") && groups.undetected.count == 13)
}

/// With nothing disabled every harness is read; otherwise every known one but the disabled ones,
/// as `scanAgents` on Windows.
@Test func theScanLeavesDisabledHarnessesOut() {
  #expect(scanAgents(disabled: [], seen: ["codex"]) == nil)
  let scan = scanAgents(disabled: ["codex"], seen: ["claude", "newone", "Bad-Name"])
  #expect(scan?.contains("codex") == false)
  #expect(scan?.contains("newone") == true && scan?.contains("Bad-Name") == false)
  #expect(scan?.contains("amp") == true)
  let query = SummaryQuery(period: .all, agent: nil, agents: ["amp", "claude"])
  #expect(query.arguments == ["summary", "--value", "--agents", "amp,claude"])
  // Kept apart from the full report, and still all time for the archive.
  #expect(query.cacheKey == "all~amp,claude")
  #expect(SummaryQuery(period: .all, agent: nil).cacheKey == "all")
  #expect(metricsRecordsDays(for: query.cacheKey))
  #expect(!metricsRecordsDays(for: "mtd~amp,claude"))
}

/// A disabled harness leaves the totals, days, models, subscription and meters, as
/// `withoutHarnesses` on Windows.
@Test func aDisabledHarnessLeavesTheReport() throws {
  let report = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(
      """
      {"totals":{"totalCost":30,"totalTokens":300},
       "agents":[
        {"agent":"codex","totalCost":10,"totalTokens":100,
         "models":[{"model":"gpt","totalCost":10,"totalTokens":100}],
         "daily":[{"date":"2026-12-06","cost":10,"tokens":100}]},
        {"agent":"claude","totalCost":20,"totalTokens":200,
         "models":[{"model":"opus","totalCost":20,"totalTokens":200}],
         "daily":[{"date":"2026-12-06","cost":5,"tokens":50},{"date":"2026-12-07","cost":15,"tokens":150}]}],
       "models":[{"model":"opus","totalCost":20,"totalTokens":200},{"model":"gpt","totalCost":10,"totalTokens":100}],
       "daily":[{"date":"2026-12-06","cost":15,"tokens":150},{"date":"2026-12-07","cost":15,"tokens":150}],
       "subscription":{"agents":[
        {"agent":"claude","plan":"Max","pricePerMonth":100,"periodUsage":20,"liveLimits":true},
        {"agent":"codex","plan":"Plus","pricePerMonth":20,"periodUsage":10,"liveLimits":true}]},
       "claudeAccount":{"weeklyUsedPercent":40}}
      """.utf8))
  #expect(withoutHarnesses(report, []).totals.totalCost == 30)
  let kept = withoutHarnesses(report, ["claude"])
  #expect(kept.agents.map(\.agent) == ["codex"])
  #expect(kept.totals.totalCost == 10 && kept.totals.totalTokens == 100)
  #expect(kept.models.map(\.model) == ["gpt"])
  #expect(kept.daily?.map(\.date) == ["2026-12-06"] && kept.daily?.first?.cost == 10)
  #expect(kept.subscription?.agents.map(\.agent) == ["codex"])
  #expect(kept.claudeAccount == nil)
}

/// Turning a harness off takes it out of the side bar, the totals and the quotas at once, sends
/// its open page back to the overview, and the menu bar falls back to a quota still read.
@Test @MainActor func turningAHarnessOffHidesItEverywhere() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let today = Date.now.formatted(.iso8601.year().month().day())
  var archive = MetricsArchive()
  archive.agents["codex"] = [today: DailyUsage(date: today, cost: 10, tokens: 100)]
  archive.agents["hermes"] = [today: DailyUsage(date: today, cost: 5, tokens: 50)]
  try MetricsArchiveFile(url: folder.appendingPathComponent("daily-metrics.json")).save(archive)
  let suite = "AgentBurn.harnesses.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  try QuotaHistoryFile(directory: folder).commit(
    [
      QuotaReading(
        agent: "codex", observedAt: Date.now.timeIntervalSince1970 * 1000,
        window: QuotaWindow(
          windowMinutes: 10_080, usedPercent: 20, elapsedPercent: 40, apiEquivalentSpent: 0))
    ], source: "/usr/bin/false|/fixture")
  let store = UsageStore(defaults: defaults, period: .today, storageDirectory: folder)
  #expect(store.shownSubscriptions == ["codex"])
  #expect(store.knownAgents == ["codex", "hermes"])
  #expect(store.summary?.totals.totalCost == 15)
  store.menuBarIcon = .all
  #expect(store.menuBarFigure == MenuBarFigure(value: 80, stale: false))
  store.selection = "codex"
  store.disabledHarnesses = ["codex"]
  #expect(store.selection == "summary")
  #expect(store.shownSubscriptions.isEmpty)
  #expect(store.knownAgents == ["hermes"])
  #expect(store.summary?.totals.totalCost == 5)
  #expect(store.sidebarSpend(for: nil) == 5)
  #expect(store.forecast(for: "codex") == nil && store.quotaPills(for: "codex") == nil)
  #expect(store.shownQuotaSource == .claude)
  #expect(store.menuBarFigure == nil)
  #expect(store.harnessGroups.disabled == ["codex"])
  #expect(defaults.stringArray(forKey: "disabledHarnesses") == ["codex"])
  store.disabledHarnesses = []
  #expect(store.summary?.totals.totalCost == 15)
  #expect(store.shownQuotaSource == .codex)
  // With no quota harness left on, the menu bar has none.
  store.disabledHarnesses = ["claude", "codex", "cursor"]
  #expect(store.shownQuotaSource == nil && store.remainingPercent == nil)
}

/// A store reading the quotas given, in a folder of its own.
@MainActor private func quotaStore(
  _ readings: [QuotaReading], failures: [String: String?] = [:], folder: URL, suite: String
) throws -> UsageStore {
  let defaults = try #require(UserDefaults(suiteName: suite))
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  try QuotaHistoryFile(directory: folder).commit(
    readings, source: "/usr/bin/false|/fixture", failures: failures)
  return UsageStore(defaults: defaults, period: .today, storageDirectory: folder)
}

private func quotaReading(
  _ agent: String, minutes: Double, used: Double, ago: TimeInterval = 0
) -> QuotaReading {
  QuotaReading(
    agent: agent, observedAt: (Date.now.timeIntervalSince1970 - ago) * 1000,
    window: QuotaWindow(
      windowMinutes: minutes, usedPercent: used, elapsedPercent: 50, apiEquivalentSpent: 0))
}

/// The menu bar leaves out a session beside a monthly quota, as the quota pills, and a reading
/// whose read has failed for five minutes, as Windows drops it.
@Test @MainActor func theMenuBarLeavesOutOldSessionsAndFailedReads() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.menubar.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let store = try quotaStore(
    [
      quotaReading("codex", minutes: 43_200, used: 30),
      quotaReading("codex-session", minutes: 300, used: 88),
      quotaReading("claude", minutes: 10_080, used: 95, ago: 600),
    ], failures: ["claude": "Sign in again"], folder: folder, suite: suite)
  #expect(store.menuBarIcon == .all)
  #expect(store.menuBarFigure == MenuBarFigure(value: 70, stale: false))
  store.menuBarWindow = .session
  #expect(store.menuBarFigure == nil)
  store.menuBarIcon = .claude
  #expect(store.menuBarFigure == nil)
}

/// A session goes with the quota reading it came with: dimmed when that reading is old, gone once
/// the read has failed for five minutes or the quota is read without it (Codex Free), as on
/// Windows.
@Test @MainActor func theMenuBarSessionGoesWithItsQuotaReading() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.menubar.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  let store = try quotaStore(
    [
      quotaReading("claude", minutes: 10_080, used: 20, ago: 200),
      quotaReading("claude-session", minutes: 300, used: 70, ago: 200),
    ], folder: folder, suite: suite)
  #expect(store.menuBarFigure == MenuBarFigure(value: 30, stale: true))
  let freeFolder = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: freeFolder) }
  let freeSuite = "AgentBurn.menubar.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: freeSuite)?.removePersistentDomain(forName: freeSuite) }
  let free = try quotaStore(
    [
      quotaReading("codex-session", minutes: 300, used: 8, ago: 3_600),
      quotaReading("codex", minutes: 43_200, used: 0),
    ], folder: freeFolder, suite: freeSuite)
  #expect(free.sessionForecast(for: "codex") == nil)
  #expect(free.forecast(for: "codex") != nil)
  let failedFolder = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: failedFolder) }
  let failedSuite = "AgentBurn.menubar.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: failedSuite)?.removePersistentDomain(forName: failedSuite) }
  let failed = try quotaStore(
    [
      quotaReading("claude", minutes: 10_080, used: 20, ago: 60),
      quotaReading("claude-session", minutes: 300, used: 70, ago: 400),
    ], failures: ["claude": "Sign in again"], folder: failedFolder, suite: failedSuite)
  #expect(failed.menuBarFigure == MenuBarFigure(value: 80, stale: true))
}

/// Without a harness chosen, the popover header takes the first one with a quota read.
@Test @MainActor func thePopoverHeaderTakesAHarnessWithAQuota() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.menubar.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  // Codex's read has failed for ten minutes: the menu bar leaves it out, and so does the header.
  let store = try quotaStore(
    [
      quotaReading("codex", minutes: 10_080, used: 10, ago: 600),
      quotaReading("claude", minutes: 10_080, used: 40),
    ], failures: ["codex": "Sign in again"], folder: folder, suite: suite)
  #expect(store.menuBarFigure == MenuBarFigure(value: 60, stale: false))
  #expect(store.shownQuotaSource == .claude && store.remainingPercent == 60)
  store.menuBarIcon = .logo
  #expect(store.shownQuotaSource == .claude)
  store.menuBarIcon = .codex
  #expect(store.shownQuotaSource == .codex)
}

/// Quota reading off, or offline mode, as on Windows: no quota is read or shown, the pages say
/// why, the summary leaves out its online block, and the background collector reads nothing.
@Test @MainActor func turningQuotaReadingOffHidesAndStopsQuotas() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.menubar.\(UUID().uuidString)"
  defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
  // A reset seen an hour ago, which Reset to date would start from.
  let store = try quotaStore(
    [
      quotaReading("claude", minutes: 10_080, used: 80, ago: 3600),
      quotaReading("claude", minutes: 10_080, used: 40),
    ], folder: folder, suite: suite)
  #expect(store.quotasOn && store.quotaOffReason == nil && !store.resets(for: "claude").isEmpty)
  #expect(store.menuBarFigure == MenuBarFigure(value: 60, stale: false))
  #expect(store.readingLimitDays(for: "claude") != nil && store.resetStart(for: "claude") != nil)
  store.quotas = false
  #expect(!store.quotasOn && store.forecast(for: "claude") == nil)
  #expect(store.readingLimitDays(for: "claude") == nil && store.resetStart(for: "claude") == nil)
  #expect(store.menuBarFigure == nil && store.signInAlert(for: "claude") == nil)
  #expect(store.quotaOffReason == "Quota not read: quota reading is off (Settings › Accounts).")
  #expect(UserDefaults(suiteName: suite)?.object(forKey: "quotas") as? Bool == false)
  // The collector reads nothing: with a CLI that fails, no failure is recorded.
  let config = try JSONDecoder().decode(
    QuotaCollectorConfig.self,
    from: Data(contentsOf: folder.appendingPathComponent("quota-collector.json")))
  #expect(config.paused == true)
  try await QuotaCollector.collect(directory: folder)
  #expect(
    try QuotaHistoryFile(directory: folder).load()?.failures.values.allSatisfy(\.isEmpty) != false)
  store.quotas = true
  #expect(store.menuBarFigure == MenuBarFigure(value: 60, stale: false))
  // Offline mode stops them too, and says so.
  store.offline = true
  #expect(!store.quotasOn && store.forecast(for: "claude") == nil)
  #expect(store.quotaOffReason == "Quota not read: offline mode is on (Settings › Sources).")
  // Without quotas, the summary leaves out its online block and keeps its key.
  let query = SummaryQuery(period: .today, agent: nil, value: false)
  #expect(!query.arguments.contains("--value"))
  #expect(query.cacheKey == SummaryQuery(period: .today, agent: nil).cacheKey)
}

/// The app's settings pause the collector whatever its file says: one from before the pause
/// existed, or one the app could not update, reads nothing while the quotas are off.
@Test func theCollectorFollowsTheSettingsWhateverItsFileSays() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let suite = "AgentBurn.collector.\(UUID().uuidString)"
  let settings = try #require(UserDefaults(suiteName: suite))
  defer { settings.removePersistentDomain(forName: suite) }
  // A CLI that cannot be found: every reading tried is recorded as failed.
  try QuotaCollectorConfig(
    customPath: folder.appendingPathComponent("none").path, codexHomes: "/test"
  )
  .save(directory: folder)
  settings.set(true, forKey: "offline")
  try await QuotaCollector.collect(directory: folder, settings: settings)
  #expect(try QuotaHistoryFile(directory: folder).load() == nil)
  settings.set(false, forKey: "offline")
  settings.set(false, forKey: "quotas")
  try await QuotaCollector.collect(directory: folder, settings: settings)
  #expect(try QuotaHistoryFile(directory: folder).load() == nil)
  // A file left saying it is not paused.
  try QuotaCollectorConfig(
    customPath: folder.appendingPathComponent("none").path, codexHomes: "/test", paused: false
  ).save(directory: folder)
  try await QuotaCollector.collect(directory: folder, settings: settings)
  #expect(try QuotaHistoryFile(directory: folder).load() == nil)
  settings.set(true, forKey: "quotas")
  try await QuotaCollector.collect(directory: folder, settings: settings)
  #expect(try QuotaHistoryFile(directory: folder).load()?.failures.isEmpty == false)
}

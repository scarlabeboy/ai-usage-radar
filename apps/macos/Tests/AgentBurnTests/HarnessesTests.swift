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
  #expect(metricsIngestPolicy(for: query.cacheKey) == .replaceReportedDays)
  #expect(metricsIngestPolicy(for: "mtd~amp,claude") == .fillMissingDays)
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
  try MetricsArchiveFile(url: folder.appendingPathComponent("metrics-history.json")).save(archive)
  let suite = "AgentBurn.harnesses.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/usr/bin/false", forKey: "cliPath")
  defaults.set("/fixture", forKey: "codexHomes")
  defaults.set(true, forKey: "offline")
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

import Foundation

/// Every harness the CLI can read (`--agents`), as `SUPPORTED_HARNESSES` in the Windows app.
let supportedHarnesses = [
  "amp", "claude", "codebuff", "codex", "copilot", "cursor", "droid", "gemini", "goose", "hermes",
  "kilo", "kimi", "openclaw", "opencode", "pi", "qwen",
]

/// Harnesses sold as a subscription, listed apart in the side bar.
let subscriptionHarnesses = ["codex", "claude", "cursor"]

/// The harnesses of the settings, as `groupHarnesses` on Windows: the ones seen (with data at
/// least once) and on, the ones turned off, and the ones never seen.
struct HarnessGroups: Equatable {
  let active: [String]
  let disabled: [String]
  let undetected: [String]
}

func harnessGroups(seen: [String], disabled: [String]) -> HarnessGroups {
  let off = Set(disabled)
  let known = Set(seen)
  return HarnessGroups(
    active: known.subtracting(off).sorted(), disabled: off.sorted(),
    undetected: supportedHarnesses.filter { !known.contains($0) && !off.contains($0) })
}

/// The harnesses to scan, or nil to scan them all, as `scanAgents` on Windows: every known
/// harness but the disabled ones, so one never seen is still picked up.
func scanAgents(disabled: [String], seen: [String]) -> [String]? {
  guard !disabled.isEmpty else { return nil }
  return Set(supportedHarnesses + seen).filter { id in
    !id.isEmpty && id.allSatisfy { $0.isASCII && $0.isLowercase } && !disabled.contains(id)
  }.sorted()
}

/// Every harness's days added up, by date.
func combinedDays(_ agents: [AgentUsage]) -> [DailyUsage] {
  let grouped = Dictionary(grouping: agents.flatMap { $0.daily ?? [] }, by: \.date)
  return grouped.keys.sorted().map { date in
    let bucket = grouped[date]!
    let cursorCosts = bucket.compactMap(\.cursorModelsCost)
    let cursorTokens = bucket.compactMap(\.cursorModelsTokens)
    return DailyUsage(
      date: date, cost: bucket.reduce(0) { $0 + $1.cost },
      tokens: bucket.reduce(0) { $0 + ($1.tokens ?? 0) },
      cursorModelsCost: cursorCosts.isEmpty ? nil : cursorCosts.reduce(0, +),
      cursorModelsTokens: cursorTokens.isEmpty ? nil : cursorTokens.reduce(0, +))
  }
}

/// A report without the disabled harnesses, as `withoutHarnesses` on Windows: totals, days and
/// models are those of the harnesses kept, and the disabled ones' subscription and meters go.
func withoutHarnesses(_ report: SummaryReport, _ disabled: [String]) -> SummaryReport {
  guard !disabled.isEmpty else { return report }
  let kept = report.agents.filter { !disabled.contains($0.agent) }
  var models: [String: (cost: Double, tokens: UInt64)] = [:]
  for model in kept.flatMap({ $0.models ?? [] }) {
    let total = models[model.model] ?? (0, 0)
    models[model.model] = (total.cost + model.totalCost, total.tokens + model.totalTokens)
  }
  let trimmed = kept.count != report.agents.count
  var result = SummaryReport(
    totals: trimmed
      ? Totals(
        totalCost: kept.reduce(0) { $0 + $1.totalCost },
        totalTokens: kept.reduce(0) { $0 + $1.totalTokens })
      : report.totals,
    agents: kept,
    models: trimmed
      ? models.map { ModelUsage(model: $0.key, totalCost: $0.value.cost, totalTokens: $0.value.tokens) }
        .sorted { $0.totalCost > $1.totalCost }
      : report.models,
    daily: trimmed && report.daily != nil ? combinedDays(kept) : report.daily,
    subscription: report.subscription.map {
      SubscriptionReport(agents: $0.agents.filter { !disabled.contains($0.agent) })
    })
  result.cursorAccount = disabled.contains("cursor") ? nil : report.cursorAccount
  result.claudeAccount = disabled.contains("claude") ? nil : report.claudeAccount
  result.claudeAccountStatus = disabled.contains("claude") ? nil : report.claudeAccountStatus
  result.pricing = report.pricing
  return result
}

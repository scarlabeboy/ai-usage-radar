import Foundation

struct SummaryQuery: Equatable {
  let period: UsagePeriod
  let agent: String?
  /// The first day read (`yyyyMMdd`), for Reset to date: the CLI reads from the reset day, as the
  /// Windows app does (`rangeFor("rtd")`).
  var since: String? = nil
  /// The harnesses read by an all-harness report when some are disabled, as `scanAgents` on
  /// Windows; nil reads them all.
  var agents: [String]? = nil
  /// With the online block (`--value`: plan, value, account meters), read only while quotas are,
  /// as `wants_value` on Windows; the report keeps its key.
  var value = true
  /// The report's key without the harness: an all-harness report can serve a focused request.
  /// A report read without some harnesses is kept apart, so it never passes for a full one once
  /// they are back on (Windows keys its reports by their scan options).
  var periodKey: String { fullPeriodKey + (agents.map { "~" + $0.joined(separator: ",") } ?? "") }
  /// The key of the same period read with every harness.
  var fullPeriodKey: String { since.map { "rtd@" + $0 } ?? period.rawValue }
  var cacheKey: String { periodKey + (agent.map { ":" + $0 } ?? "") }
  var arguments: [String] {
    (since.map { ["summary", "--since", $0, "--value"] } ?? period.arguments)
      .filter { value || $0 != "--value" }
      + (agent.map { ["--agents", $0] } ?? agents.map { ["--agents", $0.joined(separator: ",")] }
        ?? [])
  }
}

enum SourcePaths {
  static func codexHomes(home: String, inherited: String?) -> String {
    let candidates = [home + "/.codex"] + (inherited ?? "").split(separator: ",").map(String.init)
    var paths: [String] = []
    for candidate in candidates {
      let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      let path = URL(fileURLWithPath: NSString(string: trimmed).expandingTildeInPath)
        .standardizedFileURL.resolvingSymlinksInPath().path
      if !paths.contains(path) { paths.append(path) }
    }
    return paths.joined(separator: ",")
  }
}

struct CachedReport<Report: Codable>: Codable {
  let report: Report
  let date: Date
}

struct ReportCache: Codable {
  let source: String
  var summaries: [String: CachedReport<SummaryReport>]
  var harnesses: [String: CachedReport<HarnessReport>]
  var agentNames: [String] {
    Set(summaries.values.flatMap { $0.report.agents.map(\.agent) }).sorted()
  }
}

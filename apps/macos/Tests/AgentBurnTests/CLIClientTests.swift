import Foundation
import Testing

@testable import AgentBurn

@Test func readsNativeJSONFromExecutableWithSpaces() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let executable = directory.appendingPathComponent("agent burn fixture")
  try Data(
    """
    #!/bin/sh
    [ "$1" = "summary" ] && [ "$2" = "week" ] && [ "$3" = "--json" ] && [ "$5" = "--offline" ] || exit 3
    printf '%s' '{"totals":{"totalCost":12.5,"totalTokens":500},"agents":[],"models":[]}'
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  let result = try await CLIClient.read(
    SummaryReport.self, executable: executable, arguments: ["summary", "week"], offline: true)
  #expect(result.totals.totalCost == 12.5)
  #expect(result.totals.totalTokens == 500)
}

@Test func failedCLIReportsAnErrorInsteadOfEmptyUsage() async {
  await #expect(throws: CLIError.self) {
    try await CLIClient.read(
      SummaryReport.self, executable: URL(fileURLWithPath: "/usr/bin/false"), arguments: [],
      offline: false)
  }
}

@Test func passesSelectedLogHomesToTheChildProcess() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let executable = directory.appendingPathComponent("fixture")
  try Data(
    """
    #!/bin/sh
    [ "$CODEX_HOME" = "/normal/.codex,/extra profile" ] || exit 7
    printf '%s' '{"totals":{"totalCost":99,"totalTokens":100},"agents":[],"models":[]}'
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  let report = try await CLIClient.read(
    SummaryReport.self, executable: executable, arguments: [], offline: true,
    environment: ["CODEX_HOME": "/normal/.codex,/extra profile"])
  #expect(report.totals.totalCost == 99)
}

@Test func neverRenewsTheClaudeSignInByDefault() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let executable = directory.appendingPathComponent("fixture")
  try Data(
    """
    #!/bin/sh
    [ "$AI_USAGE_RADAR_NO_RENEW" = 1 ] || exit 7
    printf '%s' '{"totals":{"totalCost":1,"totalTokens":1},"agents":[],"models":[]}'
    """.utf8
  ).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  let report = try await CLIClient.read(
    SummaryReport.self, executable: executable, arguments: [], offline: true)
  #expect(report.totals.totalCost == 1)
  // The quota collector passes its own environment: the default must survive it.
  let collected = try await CLIClient.read(
    SummaryReport.self, executable: executable, arguments: [], offline: false,
    environment: ["AI_USAGE_RADAR_QUOTA_ONLY": "1"])
  #expect(collected.totals.totalCost == 1)
}

@Test func renewsTheClaudeSignInOnlyWhenTurnedOn() {
  #expect(CLIClient.childEnvironment([:], renew: false)["AI_USAGE_RADAR_NO_RENEW"] == "1")
  #expect(CLIClient.childEnvironment([:], renew: true)["AI_USAGE_RADAR_NO_RENEW"] == "0")
  // The quota collector's own variables keep the setting.
  let collector = CLIClient.childEnvironment(["AI_USAGE_RADAR_QUOTA_ONLY": "1"], renew: true)
  #expect(collector["AI_USAGE_RADAR_NO_RENEW"] == "0")
  #expect(collector["AI_USAGE_RADAR_QUOTA_ONLY"] == "1")
}

@Test func theTestBuildKeepsItsOwnCLICache() {
  let given = ProcessInfo.processInfo.environment["AI_USAGE_RADAR_CACHE_DIR"]
  let test = CLIClient.childEnvironment([:], renew: false, test: true)["AI_USAGE_RADAR_CACHE_DIR"]
  // A folder already given wins, the test build's own otherwise.
  #expect(given.map { test == $0 } ?? test?.hasSuffix("/Library/Caches/ai-usage-radar-test") == true)
  let installed = CLIClient.childEnvironment([:], renew: false, test: false)
  #expect(installed["AI_USAGE_RADAR_CACHE_DIR"] == given)
  // A caller's value still wins.
  let caller = CLIClient.childEnvironment(["AI_USAGE_RADAR_CACHE_DIR": "/x"], renew: false, test: true)
  #expect(caller["AI_USAGE_RADAR_CACHE_DIR"] == "/x")
}

@Test func invalidJSONReportsAnErrorInsteadOfEmptyUsage() async {
  await #expect(throws: CLIError.self) {
    try await CLIClient.read(
      SummaryReport.self, executable: URL(fileURLWithPath: "/usr/bin/printf"),
      arguments: ["invalid"], offline: false)
  }
}

@Test func explicitMissingExecutableDoesNotSilentlyUseAnotherCLI() {
  #expect(throws: CLIError.self) {
    try CLIClient.executable(customPath: "/nonexistent/agent-burn")
  }
}

@Test func exhaustedQuotaPredictsNoDailyAllowance() {
  let forecast = Forecast(
    window: QuotaWindow(
      windowMinutes: 10080, usedPercent: 100, elapsedPercent: 80, apiEquivalentSpent: 400),
    observedAt: .now)
  #expect(forecast.remaining == 0)
  #expect(forecast.dailyAllowance == 0)
  #expect(forecast.projectedEnd <= forecast.observedAt)
}

@Test func invalidProviderWindowIsNotEligibleForForecasting() {
  #expect(
    !QuotaWindow(windowMinutes: 0, usedPercent: 50, elapsedPercent: 40, apiEquivalentSpent: 0)
      .isValid)
  #expect(
    !QuotaWindow(windowMinutes: 10080, usedPercent: -1, elapsedPercent: 40, apiEquivalentSpent: 0)
      .isValid)
}

@Test func errorMessagesAreShownInTheChosenLanguage() {
  for message in AppMessage.allCases {
    #expect(errorText(message.rawValue, .en) == message.rawValue)
    #expect(errorText(message.rawValue, .fr) == message.french)
  }
  let exited = CLIError.failed(3).localizedDescription
  #expect(errorText(exited, .en) == exited)
  #expect(errorText(exited, .fr).hasPrefix("AI Usage Radar s'est arrêté avec le code 3."))
  #expect(errorText("The file couldn’t be opened.", .fr) == "The file couldn’t be opened.")
}

@Test func onlyTheAppsOwnExitMessageIsRewritten() {
  let unknown = "AI Usage Radar exited with status unavailable. See the CLI log."
  #expect(errorText(unknown, .fr) == unknown)
}

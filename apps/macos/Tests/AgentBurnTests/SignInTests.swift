import Foundation
import Testing

@testable import AgentBurn

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private func end(in seconds: TimeInterval, ended: Bool = false) -> SignInEnd {
  SignInEnd(endsAt: now.addingTimeInterval(seconds).timeIntervalSince1970 * 1000, ended: ended)
}

@Test func signInWarnsWithTheWindowsAppsDelays() {
  // Claude Code: 3 days before the sign-in stops being renewable; Codex: 2 days.
  #expect(signInAlert(agent: "claude", end: end(in: 4 * 86_400), now: now) == nil)
  #expect(signInAlert(agent: "claude", end: end(in: 2.5 * 86_400), now: now)?.state == .soon)
  #expect(signInAlert(agent: "codex", end: end(in: 2.5 * 86_400), now: now) == nil)
  #expect(signInAlert(agent: "codex", end: end(in: 86_400), now: now)?.state == .soon)
  #expect(signInAlert(agent: "claude", end: nil, now: now) == nil)
}

@Test func signInPastItsEndIsOverOrEnded() {
  // Past its end Claude Code still reads the quota for a few hours; Codex says so at its next read.
  #expect(signInAlert(agent: "claude", end: end(in: -60), now: now)?.state == .over)
  #expect(signInAlert(agent: "codex", end: end(in: -60), now: now) == nil)
  // Refused for an ended sign-in: ended, whatever the date.
  #expect(signInAlert(agent: "claude", end: end(in: -60, ended: true), now: now)?.state == .ended)
  #expect(signInAlert(agent: "codex", end: end(in: -60, ended: true), now: now)?.state == .ended)
}

@Test func signInVerdictSaysWhatToRun() {
  let claude = signInVerdict(
    SignInAlert(agent: "claude", endsAt: now, state: .ended), now: now)
  #expect(claude.headline == "Claude Code sign-in expired.")
  #expect(claude.detail.contains("/login"))
  let codex = signInVerdict(
    SignInAlert(agent: "codex", endsAt: now.addingTimeInterval(3_600), state: .soon), now: now)
  #expect(codex.headline == "Codex sign-in expiring soon.")
  #expect(codex.detail.hasPrefix("It expires in 1h 00m"))
}

@Test func quotaArchiveKeepsAndForgetsSignInDates() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = QuotaHistoryFile(directory: directory)
  try file.commit([], source: "s", signIns: ["claude": end(in: 60), "codex": end(in: 0, ended: true)])
  #expect(try file.load()?.signIn(agent: "claude", source: "s") == end(in: 60))
  #expect(try file.load()?.signIn(agent: "codex", source: "s")?.ended == true)
  // A run that did not reach Codex leaves its date; a reading without a date forgets Claude's.
  try file.commit([], source: "s", signIns: ["claude": nil])
  #expect(try file.load()?.signIn(agent: "claude", source: "s") == nil)
  #expect(try file.load()?.signIn(agent: "codex", source: "s") != nil)
}

@Test func quotaArchiveWithoutSignInDatesStillLoads() throws {
  let history = try JSONDecoder().decode(
    QuotaHistory.self, from: Data(#"{"version":1,"readings":{},"failures":{}}"#.utf8))
  #expect(history.signIn(agent: "claude", source: "s") == nil)
}

@Test func signInWarnsInYellowUntilTheQuotaIsLost() {
  // As Windows: yellow (warning) before, red once the quota read is refused.
  for (agent, state) in [("claude", SignInState.soon), ("claude", .over), ("codex", .soon)] {
    let alert = SignInAlert(agent: agent, endsAt: now.addingTimeInterval(3_600), state: state)
    #expect(signInVerdict(alert, now: now).warning)
  }
  for agent in ["claude", "codex"] {
    let alert = SignInAlert(agent: agent, endsAt: now, state: .ended)
    #expect(!signInVerdict(alert, now: now).warning)
  }
}

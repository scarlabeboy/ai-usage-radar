import Darwin
import Foundation

struct QuotaCollectorConfig: Codable, Sendable {
  let customPath: String
  let codexHomes: String
  /// Harnesses turned off in the settings, whose quota is not read; missing in older files.
  var disabled: [String]? = nil
  /// Quotas not read (offline mode, or the quota switch off): nothing is collected; missing in
  /// older files.
  var paused: Bool? = nil
  var source: String { customPath + "|" + codexHomes }
  /// The app's data folder, apart from Agent Burn's; the test build gets its own.
  static var directory: URL {
    let test = Bundle.main.bundleIdentifier?.hasSuffix(".test") == true
    return FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support")
      .appendingPathComponent(test ? "AI Usage Radar Test" : "AI Usage Radar")
  }

  func save(directory: URL) throws {
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(self).write(
      to: directory.appendingPathComponent("quota-collector.json"), options: .atomic)
  }
}

private struct CollectedQuota: Codable, Sendable {
  let agent: String
  let observedAt: Double
  let window: QuotaWindow?
}

private struct CollectedHarnessQuota: Codable, Sendable {
  let agent: String
  let observedAt: Double
  /// Missing when the sign-in has ended: `signInEndedAt` then says since when.
  let window: QuotaWindow?
  var sessionWindow: QuotaWindow? = nil
  var signInEndsAt: Double? = nil
  var signInEndedAt: Double? = nil
}

/// What brings the quota back, as the Windows app words it (`signInEnded` in its i18n).
func signInEndedFailure(_ agent: String) -> String {
  agent == "codex"
    ? "Codex sign-in expired, run codex" : "Claude Code sign-in expired, run /login again"
}

/// The 5-hour session meter of Claude and Codex is stored as its own series beside the weekly one.
let claudeSessionQuotaAgent = "claude-session"
func sessionQuotaAgent(_ agent: String) -> String { agent + "-session" }

/// Whether a session reading belongs to the newest reading of its quota: both are recorded
/// together, at the same time. A quota read without a session (Codex Free) ends it; with no
/// quota reading at all, the session stands.
func sessionIsCurrent(sessionRead: Date?, quotaRead: Date?) -> Bool {
  guard let quotaRead else { return true }
  guard let sessionRead else { return false }
  return sessionRead >= quotaRead.addingTimeInterval(-1)
}

/// Whether the app's settings leave the quotas unread (offline mode, or the quota switch off).
func quotasPausedInSettings(_ settings: UserDefaults) -> Bool {
  settings.bool(forKey: "offline") || (settings.object(forKey: "quotas") as? Bool) == false
}

enum QuotaCollector {
  /// launchd owns scheduling; this process performs one bounded collection and exits.
  /// `force` is a hard refresh: it waits for a running collection instead of
  /// skipping, and has the CLI bypass shared readings and retry every fallback.
  static func collect(
    directory: URL = QuotaCollectorConfig.directory, force: Bool = false,
    settings: UserDefaults = .standard
  ) async throws {
    // Also protect manual invocations and app upgrades from overlapping writes.
    let descriptor = open(
      directory.appendingPathComponent("quota-collector.lock").path,
      O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
    defer { close(descriptor) }
    let deadline = Date.now.addingTimeInterval(force ? 60 : 0)
    while flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
      guard Date.now < deadline else { return }
      try? await Task.sleep(for: .milliseconds(500))
    }
    defer { flock(descriptor, LOCK_UN) }
    // Read once the lock is held: a forced collection may wait for it, and the quotas may have been
    // paused meanwhile.
    let config = try JSONDecoder().decode(
      QuotaCollectorConfig.self,
      from: Data(contentsOf: directory.appendingPathComponent("quota-collector.json")))
    // Paused when the file or the app's settings say so: a file from before the pause existed, or
    // one the app could not update, cannot keep it reading quotas that are off.
    guard config.paused != true, !quotasPausedInSettings(settings) else { return }
    let file = QuotaHistoryFile(directory: directory)
    let environment = ["CODEX_HOME": config.codexHomes, "AI_USAGE_RADAR_QUOTA_ONLY": "1"].merging(
      force ? ["AI_USAGE_RADAR_FORCE_REFRESH": "1"] : [:]
    ) { $1 }
    var collected: [QuotaReading] = []
    var failures: [String: String?] = [:]
    var signIns: [String: SignInEnd?] = [:]
    await withTaskGroup(of: (String, [QuotaReading], String?, [String: SignInEnd?]).self) {
      group in
      let disabled = config.disabled ?? []
      for agent in ["codex", "claude"] where !disabled.contains(agent) {
        group.addTask {
          do {
            let executable = try CLIClient.executable(customPath: config.customPath)
            let collected = try await CLIClient.read(
              CollectedHarnessQuota.self,
              executable: executable, arguments: ["harness", agent], offline: false,
              environment: environment, timeout: 45)
            guard collected.agent == agent else { throw CLIError.invalidOutput }
            if collected.window == nil, let ended = collected.signInEndedAt, ended.isFinite {
              return (
                agent, [], signInEndedFailure(agent), [agent: SignInEnd(endsAt: ended, ended: true)]
              )
            }
            guard let window = collected.window else { throw CLIError.invalidOutput }
            let reading = QuotaReading(
              agent: agent, observedAt: collected.observedAt, window: window)
            guard reading.observedAt.isFinite, reading.window.isValid,
              abs(reading.date.timeIntervalSinceNow) <= 90
            else { throw CLIError.invalidOutput }
            var readings = [reading]
            // An untouched Codex session resets a full window from now at every reading: there is
            // nothing to record until it is used, as in the Windows app (`recordReading`).
            if let session = collected.sessionWindow, session.isValid,
              session.usedPercent > 0 || session.elapsedPercent >= 1
            {
              readings.append(
                QuotaReading(
                  agent: sessionQuotaAgent(agent), observedAt: collected.observedAt,
                  window: session))
            }
            let end = collected.signInEndsAt.flatMap { $0.isFinite ? SignInEnd(endsAt: $0) : nil }
            return (agent, readings, nil, [agent: end])
          } catch {
            return (
              agent, [], AppMessage.liveQuota.rawValue, [:]
            )
          }
        }
      }
      if !disabled.contains("cursor") {
        group.addTask {
          do {
            let executable = try CLIClient.executable(customPath: config.customPath)
            let collected = try await CLIClient.read(
              CollectedQuota.self,
              executable: executable, arguments: ["summary", "--value"], offline: false,
              environment: environment, timeout: 45)
            guard collected.agent == "cursor", collected.observedAt.isFinite,
              abs(Date(timeIntervalSince1970: collected.observedAt / 1000).timeIntervalSinceNow)
                <= 90
            else { throw CLIError.invalidOutput }
            guard let window = collected.window, window.isValid else {
              return ("cursor", [], nil, [:])
            }
            return (
              "cursor",
              [QuotaReading(agent: "cursor", observedAt: collected.observedAt, window: window)],
              nil, [:]
            )
          } catch {
            return (
              "cursor", [],
              AppMessage.liveCursor.rawValue, [:]
            )
          }
        }
      }
      for await (agent, readings, error, signIn) in group {
        collected.append(contentsOf: readings)
        if error != nil || readings.isEmpty { failures.updateValue(error, forKey: agent) }
        for (agent, end) in signIn { signIns.updateValue(end, forKey: agent) }
      }
    }
    // One merge per run: each commit decodes and re-encodes the whole archive.
    // Every provider is bounded by its CLI timeout, so waiting for all of them is safe.
    try file.commit(
      collected, source: config.source, failures: failures, signIns: signIns, strict: true)
  }
}

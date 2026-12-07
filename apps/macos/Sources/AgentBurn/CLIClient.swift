import Foundation

enum CLIError: LocalizedError {
  case missing
  case failed(Int32)
  case timedOut, invalidOutput
  var errorDescription: String? {
    switch self {
    case .missing: "AI Usage Radar CLI not found. Choose the native ai-usage-radar-cli executable in Settings."
    case .failed(let code):
      "AI Usage Radar exited with status \(code). Check your CLI configuration and harness sign-in, then retry."
    case .timedOut:
      "Usage could not be updated in time. Please try again shortly."
    case .invalidOutput:
      "The CLI returned an unsupported report. Rebuild the app with the current AI Usage Radar CLI."
    }
  }
}

enum CLIClient {
  static func executable(customPath: String) throws -> URL {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    let bundledCLI: String
    if executable.deletingLastPathComponent().lastPathComponent == "Resources" {
      bundledCLI = executable.deletingLastPathComponent().appendingPathComponent("ai-usage-radar-cli").path
    } else {
      bundledCLI =
        executable.deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources/ai-usage-radar-cli").path
    }
    let candidates =
      customPath.isEmpty
      ? [
        bundledCLI, Bundle.main.resourceURL?.appendingPathComponent("ai-usage-radar-cli").path ?? "",
        "/opt/homebrew/bin/ai-usage-radar-cli", "/usr/local/bin/ai-usage-radar-cli",
        "\(home)/.local/bin/ai-usage-radar-cli", "\(home)/.cargo/bin/ai-usage-radar-cli",
      ] : [NSString(string: customPath).expandingTildeInPath]
    guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) })
    else {
      throw CLIError.missing
    }
    return URL(fileURLWithPath: path)
  }

  static func read<T: Decodable & Sendable>(
    _ type: T.Type, executable: URL, arguments: [String], offline: Bool,
    environment: [String: String] = [:], timeout: TimeInterval = 120
  ) async throws -> T {
    try await readWithOutput(
      type, executable: executable, arguments: arguments, offline: offline,
      environment: environment, timeout: timeout
    ).value
  }

  /// The report and the CLI's output as it came, for a file another app reads as it would its own.
  static func readWithOutput<T: Decodable & Sendable>(
    _ type: T.Type, executable: URL, arguments: [String], offline: Bool,
    environment: [String: String] = [:], timeout: TimeInterval = 120
  ) async throws -> (value: T, output: Data) {
    try await Task.detached(priority: .utility) {
      let data = try run(
        executable: executable,
        arguments: arguments + ["--json", "--no-color"] + (offline ? ["--offline"] : []),
        environment: environment, timeout: timeout)
      do { return (try JSONDecoder().decode(type, from: data), data) } catch {
        throw CLIError.invalidOutput
      }
    }.value
  }

  /// Settings → Data → "Renew the Claude Code sign-in", off by default as in the Windows app.
  /// The app and its background quota agent share these defaults, so both follow it.
  static var renewsClaudeSignIn: Bool { UserDefaults.standard.bool(forKey: "claudeRenew") }

  /// The CLI's environment. A renewal can sign out a running `claude` command, so the CLI only
  /// renews the Claude Code sign-in when the user turned it on; a caller's value still wins.
  static func childEnvironment(_ environment: [String: String], renew: Bool = renewsClaudeSignIn)
    -> [String: String]
  {
    ProcessInfo.processInfo.environment
      .merging(["AI_USAGE_RADAR_NO_RENEW": renew ? "0" : "1"]) { _, override in override }
      .merging(environment) { _, override in override }
  }

  private static func run(
    executable: URL, arguments: [String], environment: [String: String], timeout: TimeInterval
  )
    throws -> Data
  {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: directory) }
    let output = directory.appendingPathComponent("output.json")
    FileManager.default.createFile(
      atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600])
    let handle = try FileHandle(forWritingTo: output)
    defer { try? handle.close() }
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    process.environment = childEnvironment(environment)
    process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
    process.standardOutput = handle
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    // Report scans read every agent log (gigabytes) with several cores. Background QoS keeps
    // them on efficiency cores with throttled disk I/O so they can never freeze the Mac.
    process.qualityOfService = .background
    try process.run()
    let deadline = Date().addingTimeInterval(timeout)
    while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
    if process.isRunning {
      process.terminate()
      Thread.sleep(forTimeInterval: 0.2)
      if process.isRunning { kill(process.processIdentifier, SIGKILL) }
      process.waitUntilExit()
      throw CLIError.timedOut
    }
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw CLIError.failed(process.terminationStatus) }
    let size = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard size <= 16_000_000 else { throw CLIError.invalidOutput }
    return try Data(contentsOf: output)
  }
}

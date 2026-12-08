import Foundation
import Testing

@testable import AgentBurn

/// More folders, as the Windows app's Data folders: only a folder holding the harness's data is
/// kept, and a run gets the folders of the harnesses it reads.
@Test func extraFoldersFollowWindows() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let claude = root.appendingPathComponent("claude").path
  let codex = root.appendingPathComponent("codex").path
  let empty = root.appendingPathComponent("empty").path
  try FileManager.default.createDirectory(
    atPath: claude + "/projects", withIntermediateDirectories: true)
  try FileManager.default.createDirectory(
    atPath: codex + "/archived_sessions", withIntermediateDirectories: true)
  try FileManager.default.createDirectory(atPath: empty, withIntermediateDirectories: true)
  #expect(folderHoldsData(harness: "claude", path: claude))
  #expect(!folderHoldsData(harness: "codex", path: claude))
  #expect(folderHoldsData(harness: "codex", path: codex))
  #expect(!folderHoldsData(harness: "claude", path: empty))
  #expect(!folderHoldsData(harness: "claude", path: "relative/projects"))
  // The CLI trims each folder of its list: one whose name ends with a space would be another.
  let spaced = root.appendingPathComponent("spaced ").path
  try FileManager.default.createDirectory(
    atPath: spaced + "/projects", withIntermediateDirectories: true)
  #expect(!folderHoldsData(harness: "claude", path: spaced))
  let folders = ["claude": [claude, empty], "codex": [codex]]
  #expect(
    extraFolderEnvironment(folders, agents: nil) == [
      "AI_USAGE_RADAR_EXTRA_CLAUDE_DIRS": claude, "AI_USAGE_RADAR_EXTRA_CODEX_DIRS": codex,
    ])
  #expect(
    extraFolderEnvironment(folders, agents: ["codex", "hermes"]) == [
      "AI_USAGE_RADAR_EXTRA_CODEX_DIRS": codex
    ])
  #expect(extraFolderEnvironment(folders, agents: ["hermes"]).isEmpty)
}

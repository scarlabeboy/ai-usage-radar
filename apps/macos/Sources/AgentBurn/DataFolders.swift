import Foundation

/// The harnesses whose usage can also come from other folders, as `folder_kind` on Windows: the
/// CLI variable that lists them, and the subfolders that tell a folder of that harness apart.
/// These folders only add usage, never a sign-in, plan or quota.
let extraFolderKinds: [(harness: String, variable: String, marks: [String])] = [
  ("claude", "AI_USAGE_RADAR_EXTRA_CLAUDE_DIRS", ["projects"]),
  ("codex", "AI_USAGE_RADAR_EXTRA_CODEX_DIRS", ["sessions", "archived_sessions"]),
]

/// Whether `path` holds data of `harness`, as `holds_data` on Windows. A path with a comma, or
/// that starts or ends with a space, is refused: the CLI splits its list of folders on commas and
/// trims each one, so it would look for another folder.
func folderHoldsData(harness: String, path: String) -> Bool {
  guard let kind = extraFolderKinds.first(where: { $0.harness == harness }),
    path.hasPrefix("/"), !path.contains(","),
    path == path.trimmingCharacters(in: .whitespacesAndNewlines)
  else { return false }
  return kind.marks.contains { mark in
    var directory: ObjCBool = false
    return FileManager.default.fileExists(
      atPath: (path as NSString).appendingPathComponent(mark), isDirectory: &directory)
      && directory.boolValue
  }
}

/// The CLI variables for the folders chosen, for the harnesses a run reads (nil: all of them), as
/// `add_extra_folders` on Windows: a folder that hangs never holds back a scan that does not need
/// it.
func extraFolderEnvironment(_ folders: [String: [String]], agents: [String]?) -> [String: String] {
  var environment: [String: String] = [:]
  for kind in extraFolderKinds where agents?.contains(kind.harness) ?? true {
    let kept = (folders[kind.harness] ?? []).filter {
      folderHoldsData(harness: kind.harness, path: $0)
    }
    if !kept.isEmpty { environment[kind.variable] = kept.joined(separator: ",") }
  }
  return environment
}

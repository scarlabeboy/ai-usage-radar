import Foundation
import Testing

@testable import AgentBurn

private func temporaryFolder() throws -> URL {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return folder
}

/// A PC's files as its AI Usage Radar writes them: Windows and one WSL distribution, and another
/// device of its own, which is never read again here.
private let pcDays = """
  {"version":1,"sources":{
    "windows":{"codex":{"2026-09-01":{"tokens":100,"cost":2},"2026-09-03":{"tokens":10,"cost":1}}},
    "wsl:Ubuntu":{"claude":{"2026-09-02":{"tokens":50,"cost":4}}},
    "device:abcdefgh:windows":{"codex":{"2026-09-01":{"tokens":999,"cost":99}}}}}
  """

private let pcReports = """
  {"version":1,"sources":{"windows":{"loadedAt":1788000000000,"report":{
    "totals":{"totalCost":3,"totalTokens":110},
    "agents":[{"agent":"codex","totalCost":3,"totalTokens":110,
      "daily":[{"date":"2026-09-01","tokens":100,"cost":2},{"date":"2026-09-03","tokens":10,"cost":1}],
      "models":[{"model":"gpt","percentage":100,"totalCost":3,"totalTokens":110}],
      "tokenBreakdown":{"input":60,"output":50,"cacheRead":0,"cacheWrite":0}}],
    "daily":[{"date":"2026-09-01","tokens":100,"cost":2},{"date":"2026-09-03","tokens":10,"cost":1}],
    "models":[{"model":"gpt","percentage":100,"totalCost":3,"totalTokens":110}],
    "subscription":{"agents":[]}}}}}
  """

private func pcFolder(days: String = pcDays, reports: String? = pcReports) throws -> URL {
  let folder = try temporaryFolder()
  try Data(days.utf8).write(to: folder.appendingPathComponent("daily-metrics.json"))
  if let reports {
    try Data(reports.utf8).write(to: folder.appendingPathComponent("report-cache.json"))
  }
  return folder
}

/// A damaged entry, or a repeated id, name or folder, is dropped from the stored devices.
@Test func storedDevicesAreCheckedOneByOne() throws {
  let stored = """
    [{"id":"abcdefgh","kind":"windows","name":"  Office   PC ","folder":"/a"},
     {"id":"abcdefgh","kind":"windows","name":"Other","folder":"/b"},
     {"id":"bcdefghi","kind":"windows","name":"office pc","folder":"/c"},
     {"id":"cdefghij","kind":"windows","name":"Laptop","folder":"/A/"},
     {"id":"BAD","kind":"windows","name":"Bad","folder":"/d"},
     {"id":"defghijk","kind":"linux","name":"Kind","folder":"/e"},
     {"id":"efghijkl","kind":"windows","name":"Home","folder":"/f"}]
    """
  let devices = readDevices(Data(stored.utf8))
  #expect(devices.map(\.name) == ["Office PC", "Home"])
  #expect(readDevices(Data("{".utf8)).isEmpty)
}

/// Every name of the side bar differs, this Mac's included, whatever its case or spaces.
@Test func deviceNamesFollowTheWindowsRules() {
  let devices = [Device(id: "abcdefgh", kind: .windows, name: "Office PC", folder: "/a")]
  #expect(deviceNameProblem("  ", devices: devices, thisName: "This Mac") == .empty)
  #expect(
    deviceNameProblem(String(repeating: "x", count: 31), devices: devices, thisName: "") == .long)
  #expect(deviceNameProblem("office  pc", devices: devices, thisName: "") == .taken)
  #expect(deviceNameProblem("this mac", devices: devices, thisName: "This Mac") == .taken)
  #expect(
    deviceNameProblem("Office PC", devices: devices, thisName: "", except: "abcdefgh") == nil)
  #expect(deviceFolderTaken("/A/", devices: devices))
  #expect(!deviceFolderTaken("/a", devices: devices, except: "abcdefgh"))
  #expect(newDeviceId(devices).count == 8)
}

/// A folder is refused for what it is, as `check_folder` on Windows.
@Test func aDeviceFolderIsRefusedForWhatItIs() throws {
  let own = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: own) }
  let other = try pcFolder()
  defer { try? FileManager.default.removeItem(at: other) }
  func refusal(_ folder: String) -> DeviceError? {
    do {
      try checkDeviceFolder(kind: .windows, folder: folder, own: own)
      return nil
    } catch { return error }
  }
  #expect(refusal("relative/folder") == .notAbsolute)
  #expect(refusal("/tmp/a,b") == .comma)
  #expect(refusal(other.path) == nil)
  try FileManager.default.removeItem(at: other.appendingPathComponent("daily-metrics.json"))
  #expect(refusal(other.path) == .notFound)
  // This app's own folder, written any way, and any folder inside it.
  let inside = own.appendingPathComponent("archive")
  try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
  try Data("{}".utf8).write(to: inside.appendingPathComponent("daily-metrics.json"))
  try Data("{}".utf8).write(to: own.appendingPathComponent("daily-metrics.json"))
  #expect(refusal(inside.path) == .ownData)
  #expect(refusal(own.path.uppercased() + "/") == .ownData)
  // A sibling whose name only starts like it is another folder.
  let sibling = URL(fileURLWithPath: own.path + "-copy")
  try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: sibling) }
  try Data("{}".utf8).write(to: sibling.appendingPathComponent("daily-metrics.json"))
  #expect(refusal(sibling.path) == nil)
  // A folder whose file links to this app's own: this Mac would count twice.
  let linked = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: linked) }
  try FileManager.default.createSymbolicLink(
    at: linked.appendingPathComponent("daily-metrics.json"),
    withDestinationURL: own.appendingPathComponent("daily-metrics.json"))
  #expect(refusal(linked.path) == .ownData)
  // Its report file as well, beside a copy of its own.
  let report = try pcFolder(reports: nil)
  defer { try? FileManager.default.removeItem(at: report) }
  try Data("{}".utf8).write(to: own.appendingPathComponent("report-cache.json"))
  try FileManager.default.createSymbolicLink(
    at: report.appendingPathComponent("report-cache.json"),
    withDestinationURL: own.appendingPathComponent("report-cache.json"))
  #expect(refusal(report.path) == .ownData)
  #expect(throws: DeviceError.ownData) { try readDeviceFiles(folder: linked.path, own: own) }
}

/// A PC's files give one source per source of that PC, Windows first; the other devices it
/// reads are left out, so two computers that add each other do not count twice.
@Test func aPCsFilesGiveItsOwnSources() throws {
  let folder = try pcFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let files = try readDeviceFiles(folder: folder.path)
  #expect(files.modifiedAt != nil)
  let sources = try readDeviceSources(deviceId: "bcdefghi", kind: .windows, files: files)
  #expect(sources.map(\.id) == ["device:bcdefghi:windows", "device:bcdefghi:wsl:Ubuntu"])
  #expect(sources[0].report?.totals.totalCost == 3)
  #expect(sources[0].report?.subscription == nil)
  #expect(sources[0].loadedAt == Date(timeIntervalSince1970: 1_788_000_000))
  #expect(sources[1].report == nil)
  #expect(sources[1].days["claude"]?["2026-09-02"]?.cost == 4)
  // A Mac's files are read the same way, as a Mac.
  let macFiles = DeviceFiles(
    daily: try JSONSerialization.jsonObject(
      with: Data(#"{"version":1,"sources":{"mac":{"codex":{}}}}"#.utf8)),
    reports: nil, modifiedAt: nil)
  let mac = try readDeviceSources(deviceId: "bcdefghi", kind: .mac, files: macFiles)
  #expect(mac.map(\.own) == ["mac"])
  #expect(mac.map(\.id) == ["device:bcdefghi:mac"])
  // Each kind keeps its own sources only: a copy added under the wrong kind shows nothing.
  #expect(try readDeviceSources(deviceId: "bcdefghi", kind: .windows, files: macFiles).isEmpty)
  #expect(try readDeviceSources(deviceId: "bcdefghi", kind: .mac, files: files).isEmpty)
}

/// A copy that is missing, too large, not JSON, or of an unknown format is refused, never read
/// as an empty one.
@Test func aDamagedCopyIsRefused() throws {
  let folder = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  func problem(days: String?, reports: String? = nil) -> DeviceError? {
    let daily = folder.appendingPathComponent("daily-metrics.json")
    let cache = folder.appendingPathComponent("report-cache.json")
    try? FileManager.default.removeItem(at: daily)
    try? FileManager.default.removeItem(at: cache)
    if let days { try? Data(days.utf8).write(to: daily) }
    if let reports { try? Data(reports.utf8).write(to: cache) }
    do {
      _ = try readDeviceSources(
        deviceId: "bcdefghi", kind: .windows, files: try readDeviceFiles(folder: folder.path))
      return nil
    } catch { return error }
  }
  #expect(problem(days: nil) == .notFound)
  #expect(problem(days: "not json") == .unreadable)
  #expect(problem(days: pcDays, reports: "not json") == .unreadable)
  #expect(problem(days: #"{"version":true,"sources":{}}"#) == .unknownFormat)
  #expect(problem(days: #"{"version":2,"sources":{}}"#) == .unknownFormat)
  #expect(problem(days: #"{"version":1.5,"sources":{}}"#) == .unknownFormat)
  // Token counts that would overflow once added up: one too large, or days too many.
  #expect(
    problem(days: #"{"version":1,"sources":{"windows":{"codex":{"2026-02-01":{"tokens":1e19,"cost":1}}}}}"#)
      == .unknownFormat)
  #expect(
    problem(
      days: #"{"version":1,"sources":{"windows":{"codex":{"2026-02-01":{"tokens":5000000000000000,"cost":1},"2026-02-02":{"tokens":5000000000000000,"cost":1}}}}}"#
    ) == .unknownFormat)
  #expect(
    problem(days: #"{"version":1,"sources":{"windows":{"codex":{"2026-02-30":{"tokens":1,"cost":1}}}}}"#)
      == .unknownFormat)
  #expect(
    problem(days: #"{"version":1,"sources":{"windows":{"codex":{"2026-02-01":{"tokens":1}}}}}"#)
      == .unknownFormat)
  // A damaged report of another device of that PC is not read, so it does not matter.
  #expect(
    problem(
      days: pcDays,
      reports: #"{"version":1,"sources":{"device:abcdefgh:windows":{"loadedAt":1,"report":{}}}}"#)
      == nil)
  // A report row without its token split.
  let broken = pcReports.replacingOccurrences(
    of: #""tokenBreakdown":{"input":60,"output":50,"cacheRead":0,"cacheWrite":0}"#,
    with: #""other":1"#)
  #expect(problem(days: pcDays, reports: broken) == .unknownFormat)
  // A token count anywhere in a report is checked: in an extra row of its split, or once all
  // its rows are added up.
  let huge = pcReports.replacingOccurrences(
    of: #""cacheWrite":0}"#, with: #""cacheWrite":0,"reasoning":1e19}"#)
  #expect(problem(days: pcDays, reports: huge) == .unknownFormat)
  let many = pcReports.replacingOccurrences(
    of: #""totalTokens":110"#, with: #""totalTokens":5000000000000000"#)
  #expect(problem(days: pcDays, reports: many) == .unknownFormat)
  #expect(problem(days: pcDays, reports: nil) == nil)
  // A file linked from elsewhere is read where it is.
  let linked = try pcFolder()
  defer { try? FileManager.default.removeItem(at: linked) }
  try? FileManager.default.removeItem(at: folder.appendingPathComponent("daily-metrics.json"))
  try FileManager.default.createSymbolicLink(
    at: folder.appendingPathComponent("daily-metrics.json"),
    withDestinationURL: linked.appendingPathComponent("daily-metrics.json"))
  #expect(try readDeviceSources(deviceId: "bcdefghi", kind: .windows, files: readDeviceFiles(folder: folder.path)).count == 2)
  let large = try FileHandle(forWritingTo: folder.appendingPathComponent("daily-metrics.json"))
  try large.truncate(atOffset: UInt64(maxDeviceFileBytes) + 1)
  try large.close()
  #expect((try? readDeviceFiles(folder: folder.path)) == nil)
  do {
    _ = try readDeviceFiles(folder: folder.path)
  } catch {
    #expect(error == .tooLarge)
  }
}

/// A period of another device comes from its days: totals and chart, but no per-model detail,
/// which its copy only holds for its last full scan.
@Test func aDevicePeriodComesFromItsDays() throws {
  let folder = try pcFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let sources = try readDeviceSources(
    deviceId: "bcdefghi", kind: .windows, files: try readDeviceFiles(folder: folder.path))
  let now = try Date("2026-09-03T12:00:00Z", strategy: .iso8601)
  let all = try #require(deviceReport(sources[0], period: .all, disabled: [], now: now))
  #expect(all.totals.totalCost == 3)
  #expect(all.models.map(\.model) == ["gpt"])
  let today = try #require(deviceReport(sources[0], period: .today, disabled: [], now: now))
  #expect(today.totals.totalCost == 1)
  #expect(today.models.isEmpty)
  #expect(today.agents.first?.models?.isEmpty == true)
  // A harness turned off stays out.
  #expect(deviceReport(sources[0], period: .all, disabled: ["codex"], now: now)?.agents.isEmpty == true)
  // The WSL source has only days.
  #expect(deviceReport(sources[1], period: .all, disabled: [], now: now)?.totals.totalCost == 4)
}

/// As `sourceReport` on Windows: all time keeps the scan's totals, a harness without days
/// included, and a day dated ahead counts in a period that has no end.
@Test func aDevicePeriodIsCountedAsOnWindows() throws {
  let days = """
    {"version":1,"sources":{"windows":{"codex":{"2026-09-04":{"tokens":5,"cost":5}}}}}
    """
  let reports = """
    {"version":1,"sources":{"windows":{"loadedAt":1788000000000,"report":{
      "totals":{"totalCost":9,"totalTokens":90},
      "agents":[{"agent":"claude","totalCost":9,"totalTokens":90,"daily":[],"models":[],
        "tokenBreakdown":{"input":90,"output":0,"cacheRead":0,"cacheWrite":0}}],
      "daily":[],"models":[]}}}}
    """
  let folder = try pcFolder(days: days, reports: reports)
  defer { try? FileManager.default.removeItem(at: folder) }
  let source = try #require(
    readDeviceSources(deviceId: "bcdefghi", kind: .windows, files: readDeviceFiles(folder: folder.path)).first)
  let now = try Date("2026-09-03T12:00:00Z", strategy: .iso8601)
  let all = try #require(deviceReport(source, period: .all, disabled: [], now: now))
  #expect(all.totals.totalCost == 14)
  #expect(all.agents.map(\.agent) == ["claude", "codex"])
  #expect(deviceReport(source, period: .week, disabled: [], now: now)?.totals.totalCost == 5)
  #expect(deviceReport(source, period: .today, disabled: [], now: now)?.totals.totalCost == 0)
}

/// Sources are added up by harness, model and day.
@Test func reportsAreAddedUp() throws {
  let decode = { (text: String) in
    try JSONDecoder().decode(SummaryReport.self, from: Data(text.utf8))
  }
  let one = try decode(
    #"{"totals":{"totalCost":2,"totalTokens":20},"agents":[{"agent":"codex","totalCost":2,"totalTokens":20,"models":[{"model":"gpt","totalCost":2,"totalTokens":20}],"daily":[{"date":"2026-09-01","cost":2,"tokens":20}],"tokenBreakdown":{"input":20}}],"models":[{"model":"gpt","totalCost":2,"totalTokens":20}],"daily":[{"date":"2026-09-01","cost":2,"tokens":20}]}"#
  )
  let two = try decode(
    #"{"totals":{"totalCost":5,"totalTokens":50},"agents":[{"agent":"codex","totalCost":3,"totalTokens":30,"models":[{"model":"gpt","totalCost":3,"totalTokens":30}],"daily":[{"date":"2026-09-01","cost":3,"tokens":30}],"tokenBreakdown":{"input":30}},{"agent":"claude","totalCost":2,"totalTokens":20,"daily":[{"date":"2026-09-02","cost":2,"tokens":20}]}],"models":[{"model":"gpt","totalCost":3,"totalTokens":30}],"daily":[{"date":"2026-09-01","cost":3,"tokens":30},{"date":"2026-09-02","cost":2,"tokens":20}]}"#
  )
  let merged = mergeReports([one, two])
  #expect(merged.totals.totalCost == 7 && merged.totals.totalTokens == 70)
  #expect(merged.agents.map(\.agent) == ["codex", "claude"])
  #expect(merged.agents[0].tokenBreakdown?["input"] == 50)
  #expect(merged.models.first?.totalCost == 5)
  #expect(merged.daily?.map(\.cost) == [5, 2])
}

/// A choice that no longer applies falls back, as `choiceOf` on Windows.
@Test func theDeviceChoiceFallsBack() {
  let device = Device(id: "abcdefgh", kind: .windows, name: "PC", folder: "/a")
  #expect(DeviceChoice(stored: "device:abcdefgh:wsl") == .device("abcdefgh", part: .wsl))
  #expect(DeviceChoice(stored: "device:ABC") == nil)
  #expect(resolvedDeviceChoice(.all, devices: [], sources: [:]) == .this)
  #expect(resolvedDeviceChoice(.device("bcdefghi", part: nil), devices: [device], sources: [:]) == .this)
  // A part the device no longer has gives the whole device; one not read yet is kept.
  #expect(
    resolvedDeviceChoice(.device("abcdefgh", part: .wsl), devices: [device], sources: [:])
      == .device("abcdefgh", part: .wsl))
  let windowsOnly = DeviceSource(
    id: "device:abcdefgh:windows", own: "windows", report: nil, loadedAt: nil, days: [:])
  #expect(
    resolvedDeviceChoice(
      .device("abcdefgh", part: .wsl), devices: [device], sources: ["abcdefgh": [windowsOnly]])
      == .device("abcdefgh", part: nil))
}

/// A copy older than two days is late; a failed read is said before.
@Test func aLateCopyIsFlagged() {
  let now = Date(timeIntervalSince1970: 1_000_000)
  #expect(copyIssue(DeviceCopy(copiedAt: now.addingTimeInterval(-3600)), now: now) == nil)
  let old = now.addingTimeInterval(-3 * 24 * 3600)
  #expect(copyIssue(DeviceCopy(copiedAt: old), now: now) == .late(old))
  #expect(
    copyIssue(DeviceCopy(copiedAt: old, problem: .notFound), now: now) == .problem(.notFound))
  #expect(copyIssue(DeviceCopy(copiedAt: nil), now: now) == nil)
}

/// The store reads a device's copy, adds it up for every device, and shows it alone without this
/// Mac's quotas or harness reports.
@Test @MainActor func theStoreShowsAnotherDevice() async throws {
  let own = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: own) }
  let pc = try pcFolder()
  defer { try? FileManager.default.removeItem(at: pc) }
  let suite = "AgentBurn.devices.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(false, forKey: "quotas")
  defaults.set("/nonexistent/cli", forKey: "cliPath")
  let store = UsageStore(defaults: defaults, period: .all, storageDirectory: own)
  var archive = MetricsArchive()
  archive.agents["codex"] = ["2026-09-02": DailyUsage(date: "2026-09-02", cost: 10, tokens: 100)]
  try MetricsArchiveFile(url: store.archiveURL).save(archive)
  let reloaded = UsageStore(defaults: defaults, period: .all, storageDirectory: own)
  reloaded.devices = [Device(id: "bcdefghi", kind: .windows, name: "PC", folder: pc.path)]
  for _ in 0..<500 where reloaded.deviceSources["bcdefghi"] == nil {
    try await Task.sleep(for: .milliseconds(10))
  }
  #expect(reloaded.deviceCopies["bcdefghi"]?.problem == nil)
  #expect(reloaded.summary?.totals.totalCost == 10)
  reloaded.storedDeviceChoice = .all
  #expect(reloaded.summary?.totals.totalCost == 17)
  #expect(reloaded.shownParts.map(\.label) == ["This Mac", "PC · Windows", "PC · WSL · Ubuntu"])
  reloaded.storedDeviceChoice = .others
  #expect(reloaded.summary?.totals.totalCost == 7)
  #expect(reloaded.pageAgents == ["claude", "codex"])
  // The menu bar's panel shows this Mac whatever device is chosen.
  #expect(reloaded.ownSummary?.totals.totalCost == 10)
  reloaded.storedDeviceChoice = .device("bcdefghi", part: .wsl)
  #expect(reloaded.summary?.totals.totalCost == 4)
  #expect(reloaded.periodSubtitle.hasPrefix("PC · WSL · All time"))
  // A device removed takes its figures with it; the choice falls back to this Mac.
  reloaded.storedDeviceChoice = .others
  reloaded.devices = []
  #expect(reloaded.deviceChoice == .this)
  #expect(reloaded.deviceSources.isEmpty)
  #expect(reloaded.summary?.totals.totalCost == 10)
}

/// A Hermes folder needs its `state.db`, and a copy that is not a database is refused, as
/// `check_folder` and `hermes_copied_at` on Windows.
@Test func aHermesCopyIsCheckedAsOnWindows() throws {
  let own = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: own) }
  let folder = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  func refusal() -> DeviceError? {
    do {
      try checkDeviceFolder(kind: .hermes, folder: folder.path, own: own)
      return nil
    } catch { return error }
  }
  func copied() -> DeviceError? {
    do {
      _ = try hermesCopiedAt(folder: folder.path, own: own)
      return nil
    } catch { return error }
  }
  #expect(refusal() == .notFound)
  #expect(copied() == .notFound)
  // A PC's files are not a Hermes copy.
  try Data(pcDays.utf8).write(to: folder.appendingPathComponent("daily-metrics.json"))
  #expect(refusal() == .notFound)
  let database = folder.appendingPathComponent("state.db")
  try Data().write(to: database)
  #expect(refusal() == nil)
  #expect(copied() == .unreadable)
  try Data("SQLite form".utf8).write(to: database)
  #expect(copied() == .unreadable)
  try Data("SQLite format 3\u{0}rest of the database".utf8).write(to: database)
  #expect(copied() == nil)
  #expect(DeviceError.notFound.refusal(.hermes).contains("state.db"))
  #expect(DeviceError.notFound.refusal(.windows).contains("daily-metrics.json"))
}

/// A Hermes device's days are kept in this Mac's archive as Windows keeps them, `device:<id>`
/// beside `mac`; a PC's sources never are.
@Test func hermesDaysAreKeptInTheArchive() throws {
  #expect(isHermesDeviceSource("device:abcdefgh"))
  #expect(!isHermesDeviceSource("device:abcdefgh:windows"))
  #expect(!isHermesDeviceSource("mac"))
  let stored = """
    {"version":1,"sources":{
      "mac":{"codex":{"2026-09-01":{"tokens":1,"cost":1}}},
      "device:abcdefgh":{"hermes":{"2026-09-01":{"tokens":5,"cost":0}}},
      "device:abcdefgh:windows":{"codex":{"2026-09-01":{"tokens":9,"cost":9}}}}}
    """
  var archive = try JSONDecoder().decode(MetricsArchive.self, from: Data(stored.utf8))
  #expect(archive.agents.keys.sorted() == ["codex"])
  #expect(archive.devices.keys.sorted() == ["device:abcdefgh"])
  let scan = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(
      #"{"totals":{"totalCost":0,"totalTokens":7},"agents":[{"agent":"hermes","totalCost":0,"totalTokens":7,"daily":[{"date":"2026-09-02","cost":0,"tokens":7}]}],"models":[]}"#
        .utf8))
  archive.ingest(scan, device: "device:abcdefgh")
  // The day its server purged stays; the new one joins it.
  #expect(archive.devices["device:abcdefgh"]?["hermes"]?.keys.sorted() == ["2026-09-01", "2026-09-02"])
  let reread = try JSONDecoder().decode(MetricsArchive.self, from: JSONEncoder().encode(archive))
  #expect(reread.devices["device:abcdefgh"]?["hermes"]?.count == 2)
  #expect(reread.agents["codex"]?.count == 1)
  // A stored Hermes device is read back.
  let devices = readDevices(
    Data(#"[{"id":"abcdefgh","kind":"hermes","name":"Hermes VM","folder":"/a"}]"#.utf8))
  #expect(devices.first?.kind == .hermes)
}

/// A Hermes read replaced while its copy was made (offline turned on, folder changed) does not run
/// the CLI, which could fetch prices online.
@Test func aHermesReadNoLongerWantedDoesNotRunTheCLI() async throws {
  let own = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: own) }
  let folder = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  try Data("SQLite format 3\u{0}rest of the database".utf8)
    .write(to: folder.appendingPathComponent("state.db"))
  let marker = folder.appendingPathComponent("ran")
  let cli = folder.appendingPathComponent("cli")
  try Data("#!/bin/sh\ntouch '\(marker.path)'\nexit 1\n".utf8).write(to: cli)
  try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cli.path)
  func scan(wanted: Bool) async -> DeviceError? {
    do {
      _ = try await scanHermesCopy(
        folder: folder.path, own: own, executable: cli, offline: false,
        stillWanted: { wanted })
      return nil
    } catch { return error }
  }
  #expect(await scan(wanted: false) == .unreadable)
  #expect(!FileManager.default.fileExists(atPath: marker.path))
  #expect(await scan(wanted: true) == .unreadable)
  #expect(FileManager.default.fileExists(atPath: marker.path))
}

/// A device's copy notice shows on the Overview and on the pages of the harnesses it has: a Hermes
/// VM's late copy is not said on the Codex page; a copy never read is said everywhere.
@Test func aDeviceNoticeShowsOnThePagesOfItsHarnesses() {
  // A Hermes server, read or not: the Overview and the Hermes page, as on Windows.
  let hermes = deviceHarnesses(kind: .hermes, sources: nil)
  #expect(deviceIssueShown(on: nil, harnesses: hermes))
  #expect(deviceIssueShown(on: "hermes", harnesses: hermes))
  #expect(!deviceIssueShown(on: "codex", harnesses: hermes))
  let day = DailyUsage(date: "2026-09-01", cost: 1, tokens: 1)
  let pc = deviceHarnesses(
    kind: .windows,
    sources: [
      DeviceSource(
        id: "device:abcdefgh:windows", own: "windows", report: nil, loadedAt: nil,
        days: ["claude": ["2026-09-01": day], "codex": [:]])
    ])
  // A harness without any day is not one the device has.
  #expect(pc == ["claude"])
  // Its reports count too, and every source of the device.
  let report = SummaryReport(
    totals: Totals(totalCost: 1, totalTokens: 1),
    agents: [
      AgentUsage(
        agent: "codex", totalCost: 1, totalTokens: 1, models: nil, daily: [], tokenBreakdown: nil)
    ],
    models: [], daily: [], subscription: nil)
  let both = deviceHarnesses(
    kind: .windows,
    sources: [
      DeviceSource(
        id: "device:abcdefgh:windows", own: "windows", report: nil, loadedAt: nil,
        days: ["claude": ["2026-09-01": day]]),
      DeviceSource(
        id: "device:abcdefgh:wsl:Ubuntu", own: "wsl:Ubuntu", report: report, loadedAt: nil,
        days: [:]),
    ])
  #expect(both == ["claude", "codex"])
  #expect(deviceIssueShown(on: "claude", harnesses: pc))
  #expect(!deviceIssueShown(on: "codex", harnesses: pc))
  // A copy read without any usage: its notice on the Overview only.
  let empty = deviceHarnesses(kind: .windows, sources: [])
  #expect(empty == [])
  #expect(deviceIssueShown(on: nil, harnesses: empty))
  #expect(!deviceIssueShown(on: "codex", harnesses: empty))
  let unread = deviceHarnesses(kind: .windows, sources: nil)
  #expect(unread == nil)
  #expect(deviceIssueShown(on: "codex", harnesses: unread))
}

/// This Mac's name is saved at each key: a refused name keeps the one from before, not the part
/// typed on the way to it, and an empty one gives the default name only when no device has it.
@Test func thisMacsNameIsSavedAsTyped() {
  let devices = [Device(id: "abcdefgh", kind: .windows, name: "Office", folder: "/a")]
  #expect(ownDeviceName(" Offic ", before: "Studio", saved: "Studio", devices: devices) == ("Offic", nil))
  let taken = ownDeviceName("office", before: "Studio", saved: "Offic", devices: devices)
  #expect(taken.name == "Studio" && taken.problem == .taken)
  #expect(ownDeviceName(String(repeating: "a", count: 31), before: nil, saved: nil, devices: devices).problem == .long)
  #expect(ownDeviceName("", before: "Studio", saved: "Studio", devices: devices) == (nil, nil))
  // A device added since with the name from before: the name saved now stays.
  let since = devices + [Device(id: "bcdefghi", kind: .mac, name: "Studio", folder: "/b")]
  let kept = ownDeviceName("office", before: "Studio", saved: "Desk", devices: since)
  #expect(kept.name == "Desk" && kept.problem == .taken)
  let named = [Device(id: "abcdefgh", kind: .mac, name: defaultDeviceName, folder: "/a")]
  let empty = ownDeviceName("", before: "Studio", saved: "Studio", devices: named)
  #expect(empty.name == "Studio" && empty.problem == .taken)
}

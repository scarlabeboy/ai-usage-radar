import Foundation

/// Other devices (Settings › Devices), as `devices.ts` on Windows: a folder where the user
/// puts copies made on another computer, by the means of their choice. `windows`: the data files
/// of another AI Usage Radar, on Windows or on a Mac (the same files and format). `hermes`: a
/// copy of the `state.db` of a Hermes server or VM, which the CLI reads.
enum DeviceKind: String, Codable, CaseIterable, Identifiable {
  case windows, mac, hermes
  var id: String { rawValue }
  /// As `devicesKinds` on Windows.
  var label: String {
    switch self {
    case .windows: "Windows (AI Usage Radar)"
    case .mac: "Mac (AI Usage Radar)"
    case .hermes: tr("Hermes (server or VM)", "Hermes (serveur ou VM)")
    }
  }
  var short: String {
    switch self {
    case .windows: "Windows"
    case .mac: "Mac"
    case .hermes: "Hermes"
    }
  }
  var placeholder: String {
    switch self {
    case .windows: tr("Office PC", "PC bureau")
    case .mac: "MacBook"
    case .hermes: tr("Hermes VM", "VM Hermes")
    }
  }
  var help: String {
    switch self {
    case .windows:
      tr(
        "Copy daily-metrics.json and report-cache.json into it; on the other PC they are in %LOCALAPPDATA%\\dev.scarlabeboy.aiusageradar\\archive.",
        "Copiez-y daily-metrics.json et report-cache.json, qui sont sur l'autre PC dans %LOCALAPPDATA%\\dev.scarlabeboy.aiusageradar\\archive."
      )
    case .mac:
      tr(
        "Copy daily-metrics.json and report-cache.json into it; on the Mac they are in ~/Library/Application Support/AI Usage Radar.",
        "Copiez-y daily-metrics.json et report-cache.json, qui sont sur le Mac dans ~/Library/Application Support/AI Usage Radar."
      )
    case .hermes:
      tr(
        "Put in it a copy of state.db made on the server with sqlite3 ~/.hermes/state.db \".backup state.db\", not a copy of the file in use.",
        "Déposez-y une copie de state.db faite sur le serveur par sqlite3 ~/.hermes/state.db \".backup state.db\", pas une copie du fichier en cours d'usage."
      )
    }
  }
  /// Its icon, as `deviceIcon` on Windows: a screen for a PC, a laptop for a Mac.
  var glyph: String {
    switch self {
    case .windows: "monitor"
    case .mac: "laptop"
    case .hermes: "server"
    }
  }
  /// The file its folder must hold, then the others it may.
  fileprivate var files: [String] {
    self == .hermes ? hermesFiles : [deviceDailyFile, deviceReportFile]
  }
}

struct Device: Codable, Equatable, Identifiable {
  /// Drawn at creation and never changed: renaming or moving a device keeps its history.
  let id: String
  let kind: DeviceKind
  /// Shown in the side bar.
  let name: String
  let folder: String
}

let maxDevices = 10
let maxDeviceName = 30
private let maxDeviceFolder = 500
private let deviceIdLength = 8
private let deviceIdCharacters = Array("abcdefghijklmnopqrstuvwxyz0123456789")
/// A copy older than this is late: the device's figures stop at that date.
let deviceStaleInterval: TimeInterval = 2 * 24 * 3600
/// Far above what years of use write: a bigger file is not one of ours.
let maxDeviceFileBytes = 20 * 1024 * 1024

private func isDeviceId(_ id: String) -> Bool {
  id.count == deviceIdLength && id.allSatisfy { deviceIdCharacters.contains($0) }
}

/// A name as shown: trimmed, inner spaces collapsed.
func cleanDeviceName(_ name: String) -> String {
  name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

private func sameDeviceName(_ a: String, _ b: String) -> Bool {
  cleanDeviceName(a).lowercased() == cleanDeviceName(b).lowercased()
}

/// A folder written any way, to tell whether two entries are the same one.
private func deviceFolderKey(_ path: String) -> String {
  var key = path.trimmingCharacters(in: .whitespaces)
  while key.count > 1, key.hasSuffix("/") { key.removeLast() }
  return key.lowercased()
}

/// The stored devices, checked one by one: a damaged entry, or a repeated id, name or folder, is
/// dropped.
func readDevices(_ data: Data?) -> [Device] {
  guard let data,
    let entries = try? JSONSerialization.jsonObject(with: data) as? [Any]
  else { return [] }
  var result: [Device] = []
  for entry in entries {
    guard result.count < maxDevices else { break }
    guard let entry = entry as? [String: Any], let id = entry["id"] as? String,
      isDeviceId(id), let kind = (entry["kind"] as? String).flatMap(DeviceKind.init(rawValue:)),
      let name = entry["name"] as? String, let folder = entry["folder"] as? String
    else { continue }
    let shown = cleanDeviceName(name)
    guard !shown.isEmpty, shown.count <= maxDeviceName,
      !folder.trimmingCharacters(in: .whitespaces).isEmpty, folder.count <= maxDeviceFolder
    else { continue }
    let repeated = result.contains {
      $0.id == id || sameDeviceName($0.name, shown)
        || deviceFolderKey($0.folder) == deviceFolderKey(folder)
    }
    if !repeated { result.append(Device(id: id, kind: kind, name: shown, folder: folder)) }
  }
  return result
}

/// The name chosen for this computer, or nil to keep the default one.
func readThisDeviceName(_ stored: String?) -> String? {
  guard let stored else { return nil }
  let shown = cleanDeviceName(stored)
  return !shown.isEmpty && shown.count <= maxDeviceName ? shown : nil
}

enum DeviceNameProblem {
  case empty, long, taken
  var text: String {
    switch self {
    case .empty: tr("Give this device a name.", "Donnez un nom à cet appareil.")
    case .long:
      tr(
        "This name is longer than \(maxDeviceName) characters.",
        "Ce nom dépasse \(maxDeviceName) caractères.")
    case .taken:
      tr(
        "This name is already used in the side bar.",
        "Ce nom est déjà pris dans la barre latérale.")
    }
  }
}

/// Why `name` cannot name a device, or nil if it can. Every name in the side bar differs, this
/// computer's included; `except` is the device being renamed.
func deviceNameProblem(
  _ name: String, devices: [Device], thisName: String, except: String? = nil
) -> DeviceNameProblem? {
  let shown = cleanDeviceName(name)
  if shown.isEmpty { return .empty }
  if shown.count > maxDeviceName { return .long }
  let others = devices.filter { $0.id != except }.map(\.name) + [thisName]
  return others.contains { sameDeviceName($0, shown) } ? .taken : nil
}

/// What this Mac's name becomes as `typed` is entered in its field, saved at each key: nil for
/// the default name, or `typed` when no other device has it. Empty gives the default name, which
/// is checked too. A refused name keeps `before`, the name when editing began, so no part of it
/// stays saved ("Offic" on the way to a taken "Office"); if a device added since has that name,
/// it keeps `saved`, the name saved now.
func ownDeviceName(
  _ typed: String, before: String?, saved: String?, devices: [Device]
) -> (name: String?, problem: DeviceNameProblem?) {
  func problem(_ name: String?) -> DeviceNameProblem? {
    deviceNameProblem(name ?? defaultDeviceName, devices: devices, thisName: "")
  }
  let shown = cleanDeviceName(typed)
  let name = shown.isEmpty ? nil : shown
  guard let refused = problem(name) else { return (name, nil) }
  return (problem(before) == nil ? before : saved, refused)
}

/// Whether `folder` is already the folder of a device other than `except`.
func deviceFolderTaken(_ folder: String, devices: [Device], except: String? = nil) -> Bool {
  devices.contains { $0.id != except && deviceFolderKey($0.folder) == deviceFolderKey(folder) }
}

/// A new id, unlike those of `devices`.
func newDeviceId(_ devices: [Device]) -> String {
  while true {
    let id = String((0..<deviceIdLength).map { _ in deviceIdCharacters.randomElement()! })
    if !devices.contains(where: { $0.id == id }) { return id }
  }
}

/// Why a folder is refused or a copy cannot be read, as the codes of `devices.rs`.
enum DeviceError: Error, Equatable, Sendable {
  case notAbsolute, comma, ownData, notFound, tooLarge, unreadable, unknownFormat

  /// Said when a folder of `kind` is refused in the settings.
  func refusal(_ kind: DeviceKind) -> String {
    switch self {
    case .ownData:
      tr(
        "This is this app's own data folder: its days would count twice.",
        "C'est le dossier de données de cette application : ses jours compteraient deux fois.")
    case .notFound:
      tr(
        "This folder holds no \(kind.files[0]): make a first copy before adding the device.",
        "Ce dossier ne contient pas \(kind.files[0]) : faites une première copie avant d'ajouter l'appareil."
      )
    case .comma:
      tr(
        "This folder's path has a comma, which the reading cannot pass on.",
        "Le chemin de ce dossier contient une virgule, que la lecture ne permet pas.")
    case .notAbsolute:
      tr("Choose a full folder path.", "Choisissez un dossier avec son chemin complet.")
    default: tr(problem, "Ce dossier n'a pas pu être vérifié.")
    }
  }

  /// Said on the device when its copy cannot be read.
  var problem: String {
    switch self {
    case .notFound: tr("no copy found in its folder.", "copie introuvable dans son dossier.")
    case .unknownFormat:
      tr(
        "copy of an unknown format; update both apps.",
        "copie d'un format inconnu ; mettez à jour les deux applications.")
    case .tooLarge: tr("a file of the copy is over 20 MB.", "un fichier de la copie dépasse 20 Mo.")
    default: tr("the copy could not be read.", "la copie n'a pas pu être lue.")
    }
  }
}

/// The archive files of another AI Usage Radar, as it names them.
private let deviceDailyFile = "daily-metrics.json"
private let deviceReportFile = "report-cache.json"
/// Hermes' database and the files SQLite keeps beside it; only the first one is required.
private let hermesFiles = ["state.db", "state.db-wal", "state.db-shm"]

/// A path as the file system sees it, to compare two folders.
private func comparablePath(_ path: String) -> String {
  var key = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
  while key.count > 1, key.hasSuffix("/") { key.removeLast() }
  return key.lowercased()
}

/// Whether `path` is this app's data folder or inside it, links followed.
private func isInside(_ path: String, own: URL) -> Bool {
  let key = comparablePath(path)
  let ownPath = comparablePath(own.path)
  return key == ownPath || key.hasPrefix(ownPath + "/")
}

/// Whether `folder` can be added as a device of `kind`, as `check_folder` on Windows. This app's
/// own data folder, one inside it, or a file linked from it, is refused: its own days would
/// count twice.
func checkDeviceFolder(kind: DeviceKind, folder: String, own: URL) throws(DeviceError) {
  guard folder.hasPrefix("/") else { throw .notAbsolute }
  guard !folder.contains(",") else { throw .comma }
  if isInside(folder, own: own) { throw .ownData }
  var directory: ObjCBool = false
  let file = (folder as NSString).appendingPathComponent(kind.files[0])
  guard FileManager.default.fileExists(atPath: file, isDirectory: &directory),
    !directory.boolValue
  else { throw .notFound }
  // Its files too, as each read checks them.
  for name in kind.files
  where isInside((folder as NSString).appendingPathComponent(name), own: own) {
    throw .ownData
  }
}

/// When the Hermes copy in `folder` was last written, as `hermes_copied_at` on Windows, or an
/// error when it is missing or is not a database: the CLI would read such a file as an empty one,
/// and its empty report would replace the last one read.
func hermesCopiedAt(folder: String, own: URL) throws(DeviceError) -> Date? {
  let url = URL(fileURLWithPath: folder).appendingPathComponent(hermesFiles[0])
    .resolvingSymlinksInPath()
  if isInside(url.path, own: own) { throw .ownData }
  guard
    let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
    values.isRegularFile == true
  else { throw .notFound }
  guard isSQLiteDatabase(url) else { throw .unreadable }
  return values.contentModificationDate
}

/// Whether `url` starts as every SQLite database does.
private func isSQLiteDatabase(_ url: URL) -> Bool {
  guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
  defer { try? handle.close() }
  return (try? handle.read(upToCount: 16)) == Data("SQLite format 3\u{0}".utf8)
}

/// The folder of the Hermes copies the CLI reads. A copy left by an app that was forced to quit
/// goes at a read a day on (a copy from a slow share may take long): it holds the user's sessions.
private func hermesCopiesFolder() -> URL {
  let manager = FileManager.default
  let folder = manager.temporaryDirectory.appendingPathComponent("ai-usage-radar-hermes")
  let old = Date.now.addingTimeInterval(-86_400)
  for copy
    in (try? manager.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
  where ((try? copy.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .now) < old {
    try? manager.removeItem(at: copy)
  }
  return folder
}

/// A scan of the Hermes copy in `folder`, as `run_device_summary` on Windows: Hermes only, no
/// quota, plan or configuration. The CLI reads a copy of the database made in a folder of its own,
/// so the user's folder is never written to (SQLite may add files beside a database it opens) and
/// a copy replaced meanwhile by their transfer tool does not matter; the copy goes afterwards.
func scanHermesCopy(
  folder: String, own: URL, executable: URL, offline: Bool,
  stillWanted: @Sendable () async -> Bool = { true }
) async throws(DeviceError) -> (report: SummaryReport, copiedAt: Date?) {
  _ = try hermesCopiedAt(folder: folder, own: own)
  let manager = FileManager.default
  let home = hermesCopiesFolder().appendingPathComponent(UUID().uuidString)
  do {
    try manager.createDirectory(
      at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  } catch { throw .unreadable }
  defer { try? manager.removeItem(at: home) }
  for name in hermesFiles {
    let source = URL(fileURLWithPath: folder).appendingPathComponent(name)
      .resolvingSymlinksInPath()
    guard manager.fileExists(atPath: source.path) else { continue }
    if isInside(source.path, own: own) { throw .ownData }
    do { try manager.copyItem(at: source, to: home.appendingPathComponent(name)) } catch {
      throw .unreadable
    }
  }
  // The copy itself is checked: the file may have been replaced since by the transfer tool, and
  // the CLI reads what is not a database as an empty one.
  let copy = home.appendingPathComponent(hermesFiles[0])
  guard isSQLiteDatabase(copy) else { throw .unreadable }
  // Dated by the copy read (it keeps the date of its source), not by the file checked before.
  let copiedAt = (try? copy.resourceValues(forKeys: [.contentModificationDateKey]))?
    .contentModificationDate
  // A read replaced meanwhile (offline turned on, folder changed) does not run the CLI: it could
  // fetch prices online.
  guard await stillWanted() else { throw .unreadable }
  // The CLI splits `HERMES_HOME` on commas.
  guard !home.path.contains(",") else { throw .unreadable }
  let output: Data
  do {
    output = try await CLIClient.readWithOutput(
      SummaryReport.self, executable: executable,
      arguments: ["summary", "--agents", "hermes", "--config", "/dev/null"], offline: offline,
      environment: ["HERMES_HOME": home.path]
    ).output
  } catch { throw .unreadable }
  // Its counts are checked as those of a copied report: the devices added up cannot overflow.
  guard var object = (try? JSONSerialization.jsonObject(with: output)) as? [String: Any]
  else { throw .unknownFormat }
  for key in ["subscription", "cursorAccount", "claudeAccount", "claudeAccountStatus", "pricing"] {
    object[key] = nil
  }
  guard reportTokens(object, limit: maxDeviceTokens) != nil,
    let data = try? JSONSerialization.data(withJSONObject: object),
    let report = try? JSONDecoder().decode(SummaryReport.self, from: data)
  else { throw .unknownFormat }
  return (report, copiedAt)
}

/// The two files of another AI Usage Radar, as they are, and the date of the latest one.
struct DeviceFiles {
  let daily: Any
  let reports: Any?
  let modifiedAt: Date?
}

/// The archive files of another AI Usage Radar, as `read_files` on Windows: `daily-metrics.json`
/// is required, `report-cache.json` only adds the detail of the last scans.
func readDeviceFiles(folder: String, own: URL? = nil) throws(DeviceError) -> DeviceFiles {
  let base = URL(fileURLWithPath: folder)
  func read(_ name: String) throws(DeviceError) -> (Any, Date?)? {
    // A file linked from elsewhere is read where it is, as the folder check found it; never one
    // of this app's own, which would count this Mac twice.
    let url = base.appendingPathComponent(name).resolvingSymlinksInPath()
    if let own, isInside(url.path, own: own) { throw .ownData }
    let values: URLResourceValues
    do {
      values = try url.resourceValues(forKeys: [
        .fileSizeKey, .contentModificationDateKey, .isRegularFileKey,
      ])
    } catch {
      if (error as? CocoaError)?.code == .fileReadNoSuchFile { return nil }
      throw .unreadable
    }
    guard values.isRegularFile == true else { throw .unreadable }
    if (values.fileSize ?? 0) > maxDeviceFileBytes { throw .tooLarge }
    guard let data = try? Data(contentsOf: url),
      let object = try? JSONSerialization.jsonObject(with: data)
    else { throw .unreadable }
    return (object, values.contentModificationDate)
  }
  guard let daily = try read(deviceDailyFile) else { throw .notFound }
  let reports = try read(deviceReportFile)
  return DeviceFiles(
    daily: daily.0, reports: reports?.0,
    modifiedAt: [daily.1, reports?.1].compactMap { $0 }.max())
}

/// One source of another device: its full scan, when saved, and the days it kept.
struct DeviceSource: Equatable, Sendable {
  /// `device:<id>:windows`, `device:<id>:wsl:<name>` or `device:<id>:mac`.
  let id: String
  /// The source as that device names it: `windows`, `wsl:<name>`, `mac`.
  let own: String
  let report: SummaryReport?
  let loadedAt: Date?
  let days: [String: [String: DailyUsage]]

  static func == (lhs: DeviceSource, rhs: DeviceSource) -> Bool {
    lhs.id == rhs.id && lhs.loadedAt == rhs.loadedAt
  }
}

/// The sources another AI Usage Radar reads on its own computer, as `isOwnSource` on Windows:
/// Windows and WSL on a PC, `mac` on a Mac, so a copy added under the wrong kind shows nothing.
/// Its other devices are left out: two computers that add each other would otherwise count each
/// other's days twice, in a loop.
func isOwnDeviceSource(_ key: String, kind: DeviceKind) -> Bool {
  kind == .mac
    ? key == macMetricsSource : key == "windows" || (key.hasPrefix("wsl:") && key.count > 4)
}

/// A number that is not a boolean: JSON `true` also reads as 1.
private func finite(_ value: Any?) -> Bool {
  guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
    return false
  }
  return number.doubleValue.isFinite
}

/// The most tokens one figure, or a source's days added up, may hold: beyond, adding the devices
/// up would overflow. Far above what a computer spends.
private let maxDeviceTokens: Double = 9_007_199_254_740_992

/// A token count: a whole number from 0 up to `maxDeviceTokens`.
private func tokenCount(_ value: Any?) -> Bool {
  guard finite(value), let number = (value as? NSNumber)?.doubleValue else { return false }
  return number >= 0 && number <= maxDeviceTokens && number.rounded() == number
}

/// Every token count of a report read from another computer added up, whatever row holds it
/// (`tokens`, `…Tokens`, the token split): nil when one is not a token count or when they add
/// up beyond `limit`, so that no sum of them can overflow once the devices are added up.
private func reportTokens(_ value: Any, limit: Double, counts: Bool = false) -> Double? {
  if counts {
    if let split = value as? [String: Any] {
      return split.values.reduce(Double?(0)) { sum, value in
        sum.flatMap { sum in reportTokens(value, limit: limit, counts: true).map { sum + $0 } }
      }.flatMap { $0 <= limit ? $0 : nil }
    }
    guard tokenCount(value), let number = (value as? NSNumber)?.doubleValue else { return nil }
    return number
  }
  let children: [(key: String?, value: Any)]
  if let object = value as? [String: Any] {
    children = object.map { ($0.key, $0.value) }
  } else if let list = value as? [Any] {
    children = list.map { (nil, $0) }
  } else {
    return 0
  }
  var sum: Double = 0
  for child in children {
    let isCount = child.key.map {
      $0 == "tokens" || $0.hasSuffix("Tokens") || $0 == "tokenBreakdown"
    }
    guard let part = reportTokens(child.value, limit: limit, counts: isCount ?? false)
    else { return nil }
    sum += part
    guard sum <= limit else { return nil }
  }
  return sum
}

/// A version 1 file, not 1.5 nor `true`.
private func versionOne(_ value: Any?) -> Bool {
  finite(value) && (value as? NSNumber)?.doubleValue == 1
}

/// A day of the calendar written "2026-12-05": the charts compute weeks from it.
func isCalendarDay(_ value: Any?) -> Bool {
  guard let text = value as? String, text.count == 10,
    text.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil
  else { return false }
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.timeZone = TimeZone(identifier: "UTC")
  formatter.dateFormat = "yyyy-MM-dd"
  formatter.isLenient = false
  return formatter.date(from: text).map(formatter.string(from:)) == text
}

private func validDays(_ rows: Any?) -> Bool {
  guard let rows = rows as? [Any] else { return false }
  var tokens: Double = 0
  return rows.allSatisfy { row in
    guard let row = row as? [String: Any], isCalendarDay(row["date"]), tokenCount(row["tokens"]),
      finite(row["cost"])
    else { return false }
    tokens += (row["tokens"] as! NSNumber).doubleValue
    return tokens <= maxDeviceTokens
  }
}

private func validModels(_ rows: Any?) -> Bool {
  guard let rows = rows as? [Any] else { return false }
  return rows.allSatisfy { row in
    guard let row = row as? [String: Any] else { return false }
    return row["model"] is String && finite(row["totalCost"]) && tokenCount(row["totalTokens"])
  }
}

/// Each row of a report read from another computer, as `validReports` and `validRows` on Windows:
/// one damaged row would break every page at each launch.
private func validDeviceReport(_ cached: Any) -> Bool {
  guard let cached = cached as? [String: Any], finite(cached["loadedAt"]),
    let report = cached["report"] as? [String: Any],
    let totals = report["totals"] as? [String: Any],
    finite(totals["totalCost"]), tokenCount(totals["totalTokens"]),
    validDays(report["daily"]), validModels(report["models"]),
    let agents = report["agents"] as? [Any]
  else { return false }
  return agents.allSatisfy { agent in
    guard let agent = agent as? [String: Any], agent["agent"] is String,
      finite(agent["totalCost"]), tokenCount(agent["totalTokens"]),
      validDays(agent["daily"]), validModels(agent["models"]),
      let breakdown = agent["tokenBreakdown"] as? [String: Any]
    else { return false }
    return ["input", "output", "cacheRead", "cacheWrite"].allSatisfy { tokenCount(breakdown[$0]) }
  }
}

/// The figures of another AI Usage Radar from its files, checked as Windows checks them
/// (`deviceData`), one source per source of that computer. Throws `unknownFormat` for a version
/// or a content it cannot read. Only the sources of `kind` are kept: a Mac's copy added as a PC
/// shows nothing, and the reverse.
func readDeviceSources(
  deviceId: String, kind: DeviceKind, files: DeviceFiles
) throws(DeviceError) -> [DeviceSource] {
  guard let daily = files.daily as? [String: Any], versionOne(daily["version"]),
    let dailySources = daily["sources"] as? [String: Any]
  else { throw .unknownFormat }
  var days: [String: [String: [String: DailyUsage]]] = [:]
  // One sum for the whole file: a copy with thousands of sources must not overflow either.
  var sum: Double = 0
  for (key, value) in dailySources where isOwnDeviceSource(key, kind: kind) {
    guard let harnesses = value as? [String: Any] else { throw .unknownFormat }
    var kept: [String: [String: DailyUsage]] = [:]
    for (harness, value) in harnesses {
      guard let dates = value as? [String: Any] else { throw .unknownFormat }
      for (date, value) in dates {
        guard isCalendarDay(date), let day = value as? [String: Any], tokenCount(day["tokens"]),
          finite(day["cost"]), let tokens = (day["tokens"] as? NSNumber)?.doubleValue
        else { throw .unknownFormat }
        sum += tokens
        guard sum <= maxDeviceTokens else { throw .unknownFormat }
        kept[harness, default: [:]][date] = DailyUsage(
          date: date, cost: (day["cost"] as! NSNumber).doubleValue, tokens: UInt64(tokens))
      }
      if kept[harness] == nil { kept[harness] = [:] }
    }
    days[key] = kept
  }

  var reports: [String: (SummaryReport, Date)] = [:]
  if let cache = files.reports, !(cache is NSNull) {
    guard let cache = cache as? [String: Any], versionOne(cache["version"]),
      let sources = cache["sources"] as? [String: Any]
    else { throw .unknownFormat }
    // Every token count of the file added up stays a token count, as its days do.
    var counted: Double = 0
    for (key, value) in sources where isOwnDeviceSource(key, kind: kind) {
      guard validDeviceReport(value), let cached = value as? [String: Any],
        var object = cached["report"] as? [String: Any],
        let loadedAt = (cached["loadedAt"] as? NSNumber)?.doubleValue
      else { throw .unknownFormat }
      // Another computer's subscriptions, accounts and rates are never shown here.
      for key in [
        "subscription", "cursorAccount", "claudeAccount", "claudeAccountStatus", "pricing",
      ] {
        object[key] = nil
      }
      guard let tokens = reportTokens(object, limit: maxDeviceTokens - counted) else {
        throw .unknownFormat
      }
      counted += tokens
      guard let data = try? JSONSerialization.data(withJSONObject: object),
        let report = try? JSONDecoder().decode(SummaryReport.self, from: data)
      else { throw .unknownFormat }
      reports[key] = (report, Date(timeIntervalSince1970: loadedAt / 1000))
    }
  }
  // Its own sources first (Windows, then each WSL distribution), as on that computer.
  let keys = Set(days.keys).union(reports.keys).sorted { lhs, rhs in
    let left = lhs.hasPrefix("wsl:")
    let right = rhs.hasPrefix("wsl:")
    return left == right ? lhs < rhs : !left
  }
  return keys.map { key in
    DeviceSource(
      id: "device:\(deviceId):\(key)", own: key, report: reports[key]?.0,
      loadedAt: reports[key]?.1, days: days[key] ?? [:])
  }
}

/// What the side bar has chosen among the devices, kept from one launch to the next: every
/// device, the other devices together, this Mac, another device or one of its two parts.
enum DeviceChoice: Equatable {
  case this, all, others
  case device(String, part: DevicePart?)

  var stored: String {
    switch self {
    case .this: "this"
    case .all: "all"
    case .others: "others"
    case .device(let id, let part): "device:\(id)" + (part.map { ":" + $0.rawValue } ?? "")
    }
  }

  init?(stored: String?) {
    guard let stored else { return nil }
    switch stored {
    case "this": self = .this
    case "all": self = .all
    case "others": self = .others
    default:
      let parts = stored.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
      guard parts.count >= 2, parts.count <= 3, parts[0] == "device", isDeviceId(parts[1]) else {
        return nil
      }
      if parts.count == 3 {
        guard let part = DevicePart(rawValue: parts[2]) else { return nil }
        self = .device(parts[1], part: part)
      } else {
        self = .device(parts[1], part: nil)
      }
    }
  }

  /// Without this Mac: none of its quotas, subscriptions or sign-ins.
  var deviceOnly: Bool {
    switch self {
    case .others, .device: true
    default: false
    }
  }
}

/// The two parts of another Windows computer.
enum DevicePart: String {
  case windows, wsl
  var label: String { self == .windows ? "Windows" : "WSL" }
  func contains(_ own: String) -> Bool {
    self == .windows ? own == "windows" : own.hasPrefix("wsl:")
  }
}

/// The choice as it applies now, as `choiceOf` on Windows: a device removed since, or every
/// device without any, falls back to this Mac; a part the device no longer has gives the whole
/// device.
func resolvedDeviceChoice(
  _ stored: DeviceChoice?, devices: [Device], sources: [String: [DeviceSource]]
) -> DeviceChoice {
  switch stored {
  case .all, .others: return devices.isEmpty ? .this : stored!
  case .device(let id, let part):
    guard devices.contains(where: { $0.id == id }) else { return .this }
    guard let part else { return .device(id, part: nil) }
    let read = sources[id]
    let has = read == nil || read!.contains { part.contains($0.own) }
    return .device(id, part: has ? part : nil)
  default: return .this
  }
}

/// The days of a period as Windows counts them (`rangeFor`): none for all time, nor for Reset to
/// date without a reset day; an end only for today and yesterday, so a day dated ahead counts.
private func deviceRange(
  _ period: UsagePeriod, resetStart: Date?, now: Date
) -> (since: String, until: String?)? {
  guard period != .all, period != .rtd || resetStart != nil else { return nil }
  let bounds = period.dateBounds(now: now, resetStart: resetStart)
  guard let since = bounds.0 else { return nil }
  return (since, period == .today || period == .yesterday ? bounds.1 : nil)
}

/// A report of another device for a period, as `sourceReport` on Windows: its last full scan
/// without the harnesses turned off, cut to the period by its days (`filterReport`), with the
/// days it kept and the scan no longer has (`withArchive`). Its copy only holds that full scan: a
/// period has no per-model or token-type detail.
func deviceReport(
  _ source: DeviceSource, period: UsagePeriod, resetStart: Date? = nil, disabled: [String],
  now: Date = .now
) -> SummaryReport? {
  guard source.report != nil || !source.days.isEmpty else { return nil }
  let range = deviceRange(period, resetStart: resetStart, now: now)
  func inRange(_ date: String) -> Bool {
    guard let range else { return true }
    return date >= range.since && range.until.map { date <= $0 } ?? true
  }
  let base = source.report.map { withoutHarnesses($0, disabled) }
  var agents = base?.agents ?? []
  var daily = base?.daily ?? []
  var models = base?.models ?? []
  var totalCost = base?.totals.totalCost ?? 0
  var totalTokens = base?.totals.totalTokens ?? 0
  if range != nil {
    agents = agents.map { agent in
      let days = (agent.daily ?? []).filter { inRange($0.date) }
      return AgentUsage(
        agent: agent.agent, totalCost: days.reduce(0) { $0 + $1.cost },
        totalTokens: days.reduce(0) { $0 + ($1.tokens ?? 0) }, models: [], daily: days,
        tokenBreakdown: nil)
    }
    daily = daily.filter { inRange($0.date) }
    models = []
    totalCost = daily.reduce(0) { $0 + $1.cost }
    totalTokens = daily.reduce(0) { $0 + ($1.tokens ?? 0) }
  }
  var overall = Dictionary(daily.map { ($0.date, $0) }) { first, _ in first }
  var added = false
  for (name, days) in source.days.sorted(by: { $0.key < $1.key }) where !disabled.contains(name) {
    let index = agents.firstIndex { $0.agent == name }
    let known = Set(index.map { agents[$0].daily ?? [] }?.map(\.date) ?? [])
    let missing = days.values.filter { !known.contains($0.date) && inRange($0.date) }
    guard !missing.isEmpty else { continue }
    added = true
    let current = index.map { agents[$0] }
    let cost = missing.reduce(0) { $0 + $1.cost }
    let tokens = missing.reduce(0) { $0 + ($1.tokens ?? 0) }
    let agent = AgentUsage(
      agent: name, totalCost: (current?.totalCost ?? 0) + cost,
      totalTokens: (current?.totalTokens ?? 0) + tokens, models: current?.models ?? [],
      daily: ((current?.daily ?? []) + missing).sorted { $0.date < $1.date },
      tokenBreakdown: current?.tokenBreakdown)
    if let index { agents[index] = agent } else { agents.append(agent) }
    for day in missing {
      let total = overall[day.date]
      overall[day.date] = DailyUsage(
        date: day.date, cost: (total?.cost ?? 0) + day.cost,
        tokens: (total?.tokens ?? 0) + (day.tokens ?? 0))
    }
    totalCost += cost
    totalTokens += tokens
  }
  if added {
    agents.sort {
      $0.totalCost != $1.totalCost ? $0.totalCost > $1.totalCost : $0.totalTokens > $1.totalTokens
    }
    daily = overall.values.sorted { $0.date < $1.date }
  }
  return SummaryReport(
    totals: Totals(totalCost: totalCost, totalTokens: totalTokens), agents: agents,
    models: models, daily: daily, subscription: nil)
}

/// Distinct sources added up, as `mergeReports` on Windows: each reads its own data, so adding
/// them does not count twice.
func mergeReports(_ reports: [SummaryReport]) -> SummaryReport {
  func mergeModels(_ lists: [[ModelUsage]]) -> [ModelUsage] {
    var byModel: [String: (cost: Double, tokens: UInt64)] = [:]
    for model in lists.joined() {
      let total = byModel[model.model] ?? (0, 0)
      byModel[model.model] = (total.cost + model.totalCost, total.tokens + model.totalTokens)
    }
    let rows = byModel.map { entry in
      ModelUsage(model: entry.key, totalCost: entry.value.cost, totalTokens: entry.value.tokens)
    }
    return rows.sorted { lhs, rhs in
      lhs.totalCost == rhs.totalCost ? lhs.model < rhs.model : lhs.totalCost > rhs.totalCost
    }
  }
  /// Days of several lists added up by date.
  func mergeDays(_ lists: [[DailyUsage]?]) -> [DailyUsage]? {
    guard lists.contains(where: { $0 != nil }) else { return nil }
    let holders = lists.map { days in
      AgentUsage(
        agent: "", totalCost: 0, totalTokens: 0, models: nil, daily: days, tokenBreakdown: nil)
    }
    return combinedDays(holders)
  }
  let grouped = Dictionary(grouping: reports.flatMap(\.agents), by: \.agent)
  var agents: [AgentUsage] = []
  for (name, parts) in grouped {
    let models = parts.compactMap(\.models)
    let cost = parts.reduce(0.0) { $0 + $1.totalCost }
    let tokens = parts.reduce(UInt64(0)) { $0 + $1.totalTokens }
    agents.append(
      AgentUsage(
        agent: name, totalCost: cost, totalTokens: tokens,
        models: models.isEmpty ? nil : mergeModels(models),
        daily: mergeDays(parts.map(\.daily)), tokenBreakdown: sumTokenBreakdowns(parts)))
  }
  agents.sort { lhs, rhs in
    lhs.totalCost == rhs.totalCost ? lhs.agent < rhs.agent : lhs.totalCost > rhs.totalCost
  }
  let cost = agents.reduce(0.0) { $0 + $1.totalCost }
  let tokens = agents.reduce(UInt64(0)) { $0 + $1.totalTokens }
  return SummaryReport(
    totals: Totals(totalCost: cost, totalTokens: tokens), agents: agents,
    models: mergeModels(reports.map(\.models)), daily: mergeDays(reports.map(\.daily)),
    subscription: nil)
}

/// The harnesses a device has, as `deviceHarnesses` on Windows: nil while nothing could be read,
/// a Hermes server included, so that its notice shows everywhere; then Hermes alone for a Hermes
/// server, those of its last copy read for another AI Usage Radar (a harness with at least one
/// day, or in its reports; none for a copy read without usage).
func deviceHarnesses(kind: DeviceKind, sources: [DeviceSource]?) -> Set<String>? {
  guard let sources else { return nil }
  if kind == .hermes { return ["hermes"] }
  return Set(
    sources.flatMap { source in
      source.days.filter { !$0.value.isEmpty }.map(\.key)
        + (source.report?.agents.map(\.agent) ?? [])
    })
}

/// A device's copy notice on the Overview, and on a harness page that device has; everywhere while
/// its harnesses are not known, not to hide a copy never read.
func deviceIssueShown(on agent: String?, harnesses: Set<String>?) -> Bool {
  guard let agent, let harnesses else { return true }
  return harnesses.contains(agent)
}

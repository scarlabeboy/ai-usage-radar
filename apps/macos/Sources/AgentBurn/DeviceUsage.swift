import Foundation

/// This Mac's name in the side bar while none is chosen.
/// This Mac's name until the user gives it one, in the chosen language.
var defaultDeviceName: String { tr("This Mac", "Ce Mac") }

/// What is known of the last copy of a device: when it was made, as far as its files tell, and
/// why the last read failed, until one works.
struct DeviceCopy: Equatable {
  let copiedAt: Date?
  var problem: DeviceError? = nil
}

/// What the page and the side bar flag about a device: its last read failed, or its copy is late.
enum CopyIssue: Equatable {
  case problem(DeviceError)
  case late(Date)
}

func copyIssue(_ copy: DeviceCopy?, now: Date) -> CopyIssue? {
  guard let copy else { return nil }
  if let problem = copy.problem { return .problem(problem) }
  guard let copiedAt = copy.copiedAt, now.timeIntervalSince(copiedAt) > deviceStaleInterval else {
    return nil
  }
  return .late(copiedAt)
}

/// A copy's date as the Windows app writes it: day, month, hours and minutes.
func copiedDateText(_ date: Date) -> String {
  date.formatted(.appDateTime.day(.twoDigits).month(.twoDigits).hour().minute())
}

/// What is wrong with a device's copy, with what to do.
func copyIssueText(name: String, issue: CopyIssue) -> String {
  switch issue {
  case .late(let date):
    tr(
      "\(name): last copied \(copiedDateText(date)), more than 2 days ago. Its figures stop there; copy its files to its folder again.",
      "\(name) : dernière copie du \(copiedDateText(date)), il y a plus de 2 jours. Ses chiffres s'arrêtent là ; refaites une copie dans son dossier."
    )
  case .problem(let problem): tr("\(name): ", "\(name) : ") + problem.problem
  }
}

/// One source shown on the page, for the "By device" card.
struct ShownPart: Identifiable {
  let id: String
  let label: String
  let report: SummaryReport
}

extension UsageStore {
  /// The other devices' sources the choice shows.
  var shownDeviceSources: [DeviceSource] {
    switch deviceChoice {
    case .this: []
    case .all, .others: devices.flatMap { deviceSources[$0.id] ?? [] }
    case .device(let id, let part):
      (deviceSources[id] ?? []).filter { source in part.map { $0.contains(source.own) } ?? true }
    }
  }

  /// The report shown, as Windows adds up the sources of the choice (`mergeReports`): this Mac's
  /// keeps its subscriptions, accounts and rates; another device's have none.
  func shownSummary(own: SummaryReport?) -> SummaryReport? {
    guard deviceChoice != .this else { return own }
    let others = shownDeviceSources.compactMap {
      deviceReport(
        $0, period: effectivePeriod, resetStart: resetStartDate, disabled: disabledHarnesses)
    }
    if deviceChoice.deviceOnly {
      guard !others.isEmpty else { return nil }
      var merged = mergeReports(others)
      merged.pricing = own?.pricing
      return merged
    }
    guard let own else { return others.isEmpty ? nil : mergeReports(others) }
    guard !others.isEmpty else { return own }
    var merged = mergeReports([own] + others)
    merged = SummaryReport(
      totals: merged.totals, agents: merged.agents, models: merged.models, daily: merged.daily,
      subscription: own.subscription)
    merged.cursorAccount = own.cursorAccount
    merged.claudeAccount = own.claudeAccount
    merged.claudeAccountStatus = own.claudeAccountStatus
    merged.pricing = own.pricing
    return merged
  }

  /// A device's spend beside its name in the side bar: the period's; all time under Reset to
  /// date, as on Windows.
  func deviceSpend(_ id: String) -> Double {
    let since = period == .rtd ? .all : effectivePeriod
    return (deviceSources[id] ?? []).compactMap {
      deviceReport($0, period: since, disabled: disabledHarnesses)
    }.reduce(0) { $0 + $1.totals.totalCost }
  }

  /// The harnesses of the side bar: this Mac's, and those of the devices shown.
  var pageAgents: [String] {
    let own = deviceChoice.deviceOnly ? [] : knownAgents
    let others = shownDeviceSources.flatMap { source in
      Array(source.days.keys) + (source.report?.agents.map(\.agent) ?? [])
    }
    return Set(own + others).filter { !disabledHarnesses.contains($0) }.sorted()
  }

  /// Whether a harness has a day kept on the devices shown: with nothing spent in the period, it
  /// shows 0 rather than nothing.
  func hasHistory(_ agent: String) -> Bool {
    (!deviceChoice.deviceOnly && hasArchivedDays(agent))
      || shownDeviceSources.contains { $0.days[agent] != nil }
  }

  /// The devices shown, as the page's subtitle names them.
  var deviceChoiceLabel: String {
    switch deviceChoice {
    case .this: thisName
    case .all: tr("All devices added up", "Tous les appareils additionnés")
    case .others: tr("Other devices added up", "Autres appareils additionnés")
    case .device(let id, let part):
      (devices.first { $0.id == id }?.name ?? id) + (part.map { " · " + $0.label } ?? "")
    }
  }

  /// When the copy of the device shown was made.
  var copiedNote: String {
    guard case .device(let id, _) = deviceChoice, let date = deviceCopies[id]?.copiedAt else {
      return ""
    }
    return tr(" · copied ", " · copie du ") + copiedDateText(date)
  }

  /// A source of another device by its name first.
  func sourceLabel(_ source: DeviceSource) -> String {
    let device = source.id.split(separator: ":")[1]
    let name = devices.first { $0.id == device }?.name ?? String(device)
    switch source.own {
    case "windows": return name + " · Windows"
    case macMetricsSource: return name + " · macOS"
    case "hermes": return name
    default: return name + " · WSL · " + source.own.dropFirst(4)
    }
  }

  /// Each source of the page with its report, for the "By device" card.
  var shownParts: [ShownPart] {
    let own =
      deviceChoice.deviceOnly
      ? []
      : [ownSummary.map { ShownPart(id: "this", label: thisName, report: $0) }].compactMap { $0 }
    return own
      + shownDeviceSources.compactMap { source in
        deviceReport(
          source, period: effectivePeriod, resetStart: resetStartDate,
          disabled: disabledHarnesses
        ).map { ShownPart(id: source.id, label: sourceLabel(source), report: $0) }
      }
  }

  /// The devices whose copy is late or could not be read, among those shown; on a harness page,
  /// only those that have that harness.
  func shownIssues(now: Date, agent: String? = nil) -> [(name: String, issue: CopyIssue)] {
    devices.filter { device in
      switch deviceChoice {
      case .this: false
      case .all, .others: true
      case .device(let id, _): id == device.id
      }
    }
    .filter { device in
      deviceIssueShown(
        on: agent, harnesses: deviceHarnesses(kind: device.kind, sources: deviceSources[device.id]))
    }
    .compactMap { device in copyIssue(deviceCopies[device.id], now: now).map { (device.name, $0) } }
  }

  /// Reads every device's copy again, off the main thread, as `useDeviceReports` on Windows. A
  /// read that ends after the device was edited or removed is dropped; a failed one keeps the
  /// figures read last, flagged by the device's notice.
  func readOtherDevices() {
    let kept = Set(devices.map(\.id))
    deviceSources = deviceSources.filter { kept.contains($0.key) }
    deviceCopies = deviceCopies.filter { kept.contains($0.key) }
    var seeded = false
    for device in devices {
      let key = device.kind.rawValue + "|" + device.folder + "|" + String(offline)
      // A Hermes device always has its one source: before its first read, or when that read
      // fails, the days kept stand for it.
      let hermes = "device:" + device.id
      if device.kind == .hermes, deviceSources[device.id] == nil, !hermesDays(hermes).isEmpty {
        deviceSources[device.id] = [
          DeviceSource(
            id: hermes, own: "hermes", report: nil, loadedAt: nil, days: hermesDays(hermes))
        ]
        seeded = true
      }
      if pendingDeviceReads[device.id]?.key == key { continue }
      deviceReadCount += 1
      let number = deviceReadCount
      pendingDeviceReads[device.id] = (key, number)
      let id = device.id
      let kind = device.kind
      let folder = device.folder
      let own = dataDirectory
      let executable = try? CLIClient.executable(customPath: customPath)
      let offline = offline
      Task {
        let read = await Task.detached(priority: .utility) {
          () -> Result<([DeviceSource], Date?), DeviceError> in
          do {
            if kind == .hermes {
              guard let executable else { return .failure(.unreadable) }
              let scan = try await scanHermesCopy(
                folder: folder, own: own, executable: executable, offline: offline,
                stillWanted: { [weak self] in await self?.isLatestRead(id, number) ?? false })
              let source = DeviceSource(
                id: "device:" + id, own: "hermes", report: scan.report, loadedAt: .now, days: [:])
              return .success(([source], scan.copiedAt))
            }
            let files = try readDeviceFiles(folder: folder, own: own)
            return .success(
              (try readDeviceSources(deviceId: id, kind: kind, files: files), files.modifiedAt))
          } catch {
            return .failure(error as? DeviceError ?? .unreadable)
          }
        }.value
        guard pendingDeviceReads[id]?.read == number else { return }
        pendingDeviceReads[id] = nil
        guard devices.contains(where: { $0.id == id }) else { return }
        switch read {
        case .success(let (sources, copiedAt)):
          deviceSources[id] = sources.map { source in
            // A Hermes scan joins its days kept, which it then adds to.
            guard kind == .hermes, let report = source.report else { return source }
            recordHermesDays(report, key: source.id, online: !offline)
            return DeviceSource(
              id: source.id, own: source.own, report: report, loadedAt: source.loadedAt,
              days: hermesDays(source.id))
          }
          deviceCopies[id] = DeviceCopy(copiedAt: copiedAt)
        case .failure(let problem):
          deviceCopies[id] = DeviceCopy(copiedAt: deviceCopies[id]?.copiedAt, problem: problem)
        }
        changePeriod()
      }
    }
    // The days kept show on the page at once, not only in the side bar.
    if seeded { changePeriod() }
  }

  /// Whether read `number` of a device is still the one wanted, the device not removed meanwhile.
  func isLatestRead(_ id: String, _ number: Int) -> Bool {
    pendingDeviceReads[id]?.read == number && devices.contains { $0.id == id }
  }
}

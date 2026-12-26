import SwiftUI

/// The automatic refresh choices of the Windows app, in minutes; 0 is never.
let refreshChoices = [0, 5, 10, 30]

enum UsagePeriod: String, CaseIterable, Identifiable {
  case today, yesterday, rtd, wtd, mtd, week, month, ytd, all
  var id: String { rawValue }
  var arguments: [String] {
    ["summary"] + (self == .all || self == .rtd ? [] : [rawValue]) + ["--value"]
  }
  var label: String {
    switch self {
    case .today: tr("Today", "Aujourd'hui")
    case .all: tr("All time", "Toute la période")
    case .yesterday: tr("Yesterday", "Hier")
    case .rtd: tr("Reset to date", "Depuis le jour du reset")
    case .wtd: tr("Week to date", "Cette semaine")
    case .ytd: tr("Year to date", "Cette année")
    case .week: tr("Last 7 days", "7 derniers jours")
    case .mtd: tr("This month", "Ce mois-ci")
    case .month: tr("Last 30 days", "30 derniers jours")
    }
  }
}

@MainActor
@Observable
final class UsageStore {
  /// The report shown: this Mac's, or the devices chosen in the side bar added up.
  var summary: SummaryReport?
  /// This Mac's own report, which its quotas and the menu bar read whatever device is shown.
  private(set) var ownSummary: SummaryReport?
  /// The latest Claude account status, independent of the period on screen.
  private var claudeStatus: (value: String?, date: Date)?
  /// This Mac's harness reports, behind its quotas: the pages of another device alone show none.
  var reports: [String: HarnessReport] = [:]
  /// Other devices (Settings › Devices), read from the folders where their copies go.
  var devices: [Device] {
    didSet {
      guard oldValue != devices else { return }
      if let data = try? JSONEncoder().encode(devices) { defaults.set(data, forKey: "devices") }
      readOtherDevices()
      changePeriod()
    }
  }
  /// This Mac's name in the side bar; nil keeps the default one.
  var thisDeviceName: String? {
    didSet {
      guard oldValue != thisDeviceName else { return }
      defaults.set(thisDeviceName, forKey: "thisDeviceName")
    }
  }
  var thisName: String { thisDeviceName ?? defaultDeviceName }
  /// The devices chosen in the side bar, as stored; `deviceChoice` is how it applies now.
  var storedDeviceChoice: DeviceChoice? {
    didSet {
      guard oldValue != storedDeviceChoice else { return }
      defaults.set(storedDeviceChoice?.stored, forKey: "deviceSelection")
      changePeriod()
    }
  }
  var deviceChoice: DeviceChoice {
    resolvedDeviceChoice(storedDeviceChoice, devices: devices, sources: deviceSources)
  }
  /// What was read last of each device, kept on screen when a later read fails.
  var deviceSources: [String: [DeviceSource]] = [:]
  var deviceCopies: [String: DeviceCopy] = [:]
  /// The read under way for each device: a folder on a share that does not answer would
  /// otherwise start one more read at each refresh while the first ones still wait. Numbered:
  /// only the latest read of a device counts, an older one of a folder chosen before ends late.
  var pendingDeviceReads: [String: (key: String, read: Int)] = [:]
  var deviceReadCount = 0
  var updated: [String: Date] = [:]
  var errors: [String: String] = [:]
  /// When the regular reading last ran (or was planned from), for the status bar's next time.
  private(set) var lastAutoRefresh: Date?
  /// When the next regular reading runs: nil with Never, as `nextScan` on Windows.
  var nextRefresh: Date? {
    guard refreshMinutes > 0, let lastAutoRefresh else { return nil }
    return lastAutoRefresh.addingTimeInterval(Double(refreshMinutes * 60))
  }
  var isLoading: Bool { isRefreshing || summaryTask != nil }
  private var isRefreshing = false
  private var summaryTask: Task<Void, Never>?
  private var pendingSummary: (query: SummaryQuery, force: Bool)?
  private var pendingHistory: (query: SummaryQuery, force: Bool)?
  private var summaryErrors: [String: String] = [:]
  private var currentQuery: SummaryQuery {
    let agent = selection == "summary" ? nil : selection
    // Reset to date on a subscription page reads from its reset day; elsewhere it is all time.
    guard effectivePeriod == .rtd,
      let since = UsagePeriod.rtd.dateBounds(now: .now, resetStart: resetStartDate).0
    else {
      return SummaryQuery(
        period: period == .rtd ? .all : period, agent: agent,
        agents: agent == nil ? scannedHarnesses : nil, value: quotasOn)
    }
    return SummaryQuery(
      period: .rtd, agent: agent, since: since.replacingOccurrences(of: "-", with: ""),
      value: quotasOn)
  }
  /// Models and token splits for the period, once its report has been read.
  /// Another device's copy only holds its last full scan: no detail for a period.
  var hasPeriodDetails: Bool {
    deviceChoice.deviceOnly
      ? effectivePeriod == .all : savedSummary(for: currentQuery) != nil
  }
  /// As on Windows, Reset to date needs a quota cycle: it applies to the pages of subscriptions
  /// whose quota is read, and the overview and the other pages show all time.
  var effectivePeriod: UsagePeriod {
    period == .rtd
      && (selection == "summary" || resetStartDate == nil || deviceChoice.deviceOnly)
      ? .all : period
  }
  /// The period shown under the page title, saying when Reset to date falls back to all time.
  var periodSubtitle: String {
    let shown =
      period == .rtd && effectivePeriod == .all
      ? tr(
        "All time (“Reset to date” applies to subscriptions whose quota is read)",
        "Toute la période (« Depuis le jour du reset » s'applique aux abonnements dont le quota est lu)"
      )
      : effectivePeriod.label
    return devices.isEmpty ? shown : deviceChoiceLabel + " · " + shown + copiedNote
  }
  var period = UsagePeriod.mtd {
    didSet {
      guard oldValue != period else { return }
      changePeriod()
    }
  }
  var selection = "summary" {
    didSet {
      guard oldValue != selection else { return }
      changePeriod()
    }
  }
  var customPath: String { didSet { defaults.set(customPath, forKey: "cliPath") } }
  var codexHomes: String { didSet { defaults.set(codexHomes, forKey: "codexHomes") } }
  /// More Claude Code and Codex folders, read besides the usual ones (Settings › Devices › Data folders).
  var extraFolders: [String: [String]] {
    didSet {
      guard oldValue != extraFolders else { return }
      defaults.set(extraFolders, forKey: "extraFolders")
      if started { queueSummary(force: true, includeHistory: true) }
    }
  }
  /// Offline mode, as on Windows: no network call; costs use the built-in prices, and quotas and
  /// updates pause.
  var offline: Bool {
    didSet {
      guard oldValue != offline else { return }
      defaults.set(offline, forKey: "offline")
      quotaReadingChanged()
      // A Hermes copy is read again in the new mode.
      readOtherDevices()
    }
  }
  /// Quota reading, the switch of the Windows app's Accounts tab.
  var quotas: Bool {
    didSet {
      guard oldValue != quotas else { return }
      defaults.set(quotas, forKey: "quotas")
      quotaReadingChanged()
    }
  }
  /// Quotas are read online: on, and not in offline mode, as `quotasActive` on Windows.
  var quotasOn: Bool { quotas && !offline }
  /// Why no quota is read, in the words of the Windows app; nil while quotas are read.
  var quotaOffReason: String? {
    offline
      ? tr(
        "Quota not read: offline mode is on (Settings › Sources).",
        "Quota non lu : mode hors ligne activé (Réglages › Sources).")
      : quotas
        ? nil
        : tr(
          "Quota not read: quota reading is off (Settings › Accounts).",
          "Quota non lu : la lecture des quotas est désactivée (Réglages › Comptes).")
  }
  var refreshMinutes: Int { didSet { defaults.set(refreshMinutes, forKey: "refreshMinutes") } }
  /// What the menu bar shows beside the logo, as the notification-area icon on Windows.
  var menuBarIcon: MenuBarIcon {
    didSet { defaults.set(menuBarIcon.rawValue, forKey: "menuBarIcon") }
  }
  var menuBarWindow: MenuBarWindow {
    didSet { defaults.set(menuBarWindow.rawValue, forKey: "menuBarWindow") }
  }
  /// Harnesses turned off in the settings: not read, and out of the totals and quotas, as in the
  /// Windows app (`harnessStates`).
  var disabledHarnesses: [String] {
    didSet {
      guard oldValue != disabledHarnesses else { return }
      defaults.set(disabledHarnesses, forKey: "disabledHarnesses")
      if disabledHarnesses.contains(selection) { selection = "summary" }
      configureQuotaCollector()
      publishSummary()
      // The reports read without a harness turned back on are kept apart: the period and its
      // history are read again with it.
      if started { queueSummary(force: true, includeHistory: true) }
    }
  }
  /// The quota of the popover header and of the overview's Reset to date: the menu bar's harness
  /// when one is chosen and on, otherwise the first one left on that the menu bar would show (the
  /// first one left on while none is); none when Codex, Claude Code and Cursor are all off.
  var shownQuotaSource: QuotaSource? {
    if let chosen = QuotaSource(rawValue: menuBarIcon.rawValue),
      !disabledHarnesses.contains(chosen.rawValue)
    {
      return chosen
    }
    let on = QuotaSource.allCases.filter { !disabledHarnesses.contains($0.rawValue) }
    return on.first { menuBarReading(for: $0, at: quotaCheckDate) != nil } ?? on.first
  }
  var quotaChartRange: QuotaChartRange {
    didSet { defaults.set(quotaChartRange.rawValue, forKey: "quotaChartRange") }
  }
  var cursorQuotaChartRange = QuotaChartRange.rtd
  private var history: [String: [QuotaSample]] = [:]
  private var quotaHistory = QuotaHistory() {
    didSet { republishIfResetMoved() }
  }
  /// The reset date the shown summary was built with.
  private var publishedResetStart: Date?
  private var quotaSourceKey: String { customPath + "|" + codexHomes }
  private var quotaFileDate: Date?
  private var configuredQuotaSource: String?
  private var configuredDisabled: [String]?
  private var configuredPaused: Bool?
  private var collectedQuotaSource: String?
  private var quotaCollectionDate: Date?
  private var isCollectingQuotas = false
  private var pendingForcedCollection = false
  var quotaCheckDate = Date.now {
    didSet { republishIfResetMoved() }
  }
  /// The background collector is registered, so readings go on after the app is quit.
  var collectsInBackground = false
  private let defaults: UserDefaults
  private let historyURL: URL
  private let cacheURL: URL
  private var cache: ReportCache?
  /// The rates downloaded by online scans, the newest for each model, kept for the next launch.
  private var savedRates: [String: ModelPricing] = [:]
  /// The rates of offline scans, or built into the CLI when the download failed: shown over the
  /// saved ones until a scan downloads those models' again, never saved, as on Windows.
  private var sessionRates: [String: ModelPricing] = [:]
  /// The reports last read online with the prices built into the CLI, the download having failed.
  private var builtInPriceReads: Set<String> = []
  /// As Windows' "Built-in prices" tag: the full scan or the report the page shows was read with
  /// the CLI's built-in prices. Never in offline mode, which uses them anyway.
  var usesBuiltInPrices: Bool {
    !offline
      && (builtInPriceReads.contains(historyQuery.cacheKey)
        || savedSummaryKey(for: currentQuery).map(builtInPriceReads.contains) == true)
  }
  private var storedClaudeAccount: ClaudeAccount?
  private var archive = MetricsArchive()
  private var archiveWritable = true
  /// The days kept, in the file and format of the Windows app (`daily-metrics.json`).
  var archiveURL: URL {
    cacheURL.deletingLastPathComponent().appendingPathComponent("daily-metrics.json")
  }
  private var archiveFile: MetricsArchiveFile {
    MetricsArchiveFile(
      url: archiveURL,
      legacy: cacheURL.deletingLastPathComponent().appendingPathComponent("metrics-history.json"))
  }
  var recoveredCursor: AgentUsage? {
    cache?.summaries["cursor-recovered"]?.report.agents.first { $0.agent == "cursor" }
  }
  /// Every harness that has shown data once, disabled or not (`seen` on Windows): the archive
  /// keeps their days.
  var seenHarnesses: [String] {
    Set(
      (ownSummary?.agents.map(\.agent) ?? []) + (cache?.agentNames ?? [])
        + Array(archive.agents.keys)
    ).sorted()
  }
  var knownAgents: [String] { seenHarnesses.filter { !disabledHarnesses.contains($0) } }
  var harnessGroups: HarnessGroups {
    AgentBurn.harnessGroups(seen: seenHarnesses, disabled: disabledHarnesses)
  }
  /// The subscriptions of the side bar, as on Windows: those with data or a quota read (Cursor's
  /// account, which only the Mac reads, included); another device alone has no quota read.
  var shownSubscriptions: [String] {
    subscriptions(agents: pageAgents, quotas: !deviceChoice.deviceOnly)
  }
  /// The subscriptions of the menu bar's panel, which shows this Mac whatever device is chosen.
  var ownSubscriptions: [String] { subscriptions(agents: knownAgents, quotas: true) }
  private func subscriptions(agents: [String], quotas: Bool) -> [String] {
    subscriptionHarnesses.filter { id in
      agents.contains(id)
        || (quotas
          && (forecast(for: id) != nil || (id == "cursor" && ownSummary?.cursorAccount != nil)))
    }
  }
  private var scannedHarnesses: [String]? {
    scanAgents(disabled: disabledHarnesses, seen: seenHarnesses)
  }
  /// What the saved reports were read from; the folders added, once there are some.
  private var sourceKey: String {
    // Each folder with its harness: one folder can hold the logs of both.
    let folders = extraFolders.keys.sorted().flatMap { harness in
      (extraFolders[harness] ?? []).map { harness + "=" + $0 }
    }
    return customPath + "|" + codexHomes + "|" + String(offline)
      + (folders.isEmpty ? "" : "|" + folders.joined(separator: ","))
  }
  /// The environment of a CLI run reading `agents` (nil: every harness).
  private func cliEnvironment(agents: [String]?) -> [String: String] {
    ["CODEX_HOME": codexHomes].merging(extraFolderEnvironment(extraFolders, agents: agents)) {
      $1
    }
  }
  private var started = false

  init(defaults: UserDefaults = .standard, period: UsagePeriod = .all, storageDirectory: URL? = nil)
  {
    self.period = period
    self.defaults = defaults
    customPath = defaults.string(forKey: "cliPath") ?? ""
    codexHomes =
      defaults.string(forKey: "codexHomes")
      ?? SourcePaths.codexHomes(
        home: FileManager.default.homeDirectoryForCurrentUser.path,
        inherited: ProcessInfo.processInfo.environment["CODEX_HOME"])
    offline = defaults.bool(forKey: "offline")
    quotas = defaults.object(forKey: "quotas") as? Bool ?? true
    extraFolders = defaults.dictionary(forKey: "extraFolders") as? [String: [String]] ?? [:]
    disabledHarnesses = defaults.stringArray(forKey: "disabledHarnesses") ?? []
    devices = readDevices(defaults.data(forKey: "devices"))
    thisDeviceName = readThisDeviceName(defaults.string(forKey: "thisDeviceName"))
    storedDeviceChoice = DeviceChoice(stored: defaults.string(forKey: "deviceSelection"))
    // The choices of the Windows app, 0 for never; any other saved value takes the default.
    let savedRefresh = defaults.object(forKey: "refreshMinutes") as? Int
    refreshMinutes = savedRefresh.flatMap { refreshChoices.contains($0) ? $0 : nil } ?? 10
    // The harness chosen before these settings existed is kept; a new install shows the lowest
    // quota of every harness.
    menuBarIcon =
      MenuBarIcon(rawValue: defaults.string(forKey: "menuBarIcon") ?? "")
      ?? MenuBarIcon(rawValue: defaults.string(forKey: "quotaSource") ?? "") ?? .all
    menuBarWindow =
      MenuBarWindow(rawValue: defaults.string(forKey: "menuBarWindow") ?? "") ?? .tightest
    quotaChartRange =
      QuotaChartRange(rawValue: defaults.string(forKey: "quotaChartRange") ?? "") ?? .rte
    cursorQuotaChartRange = .rtd
    historyURL =
      (storageDirectory ?? QuotaCollectorConfig.directory)
      .appendingPathComponent("quota-history.json")
    cacheURL = historyURL.deletingLastPathComponent().appendingPathComponent("report-cache.json")
    defaults.set(codexHomes, forKey: "codexHomes")
    if let data = try? Data(contentsOf: historyURL),
      let decoded = try? JSONDecoder().decode([String: [QuotaSample]].self, from: data)
    {
      history = decoded
    }
    if let decoded = try? ReportCacheFile(directory: cacheURL.deletingLastPathComponent())
      .load(source: sourceKey)
    {
      cache = decoded
      summary = decoded.summaries[period.rawValue]?.report ?? decoded.summaries["all"]?.report
      updated["summary"] =
        decoded.summaries[period.rawValue]?.date
        ?? decoded.summaries["all"]?.date
      for (agent, saved) in decoded.harnesses {
        reports[agent] = saved.report
        updated[agent] = saved.date
      }
    }
    if let rates = ModelRatesFile(directory: cacheURL.deletingLastPathComponent()).load() {
      savedRates = rates
    } else if !offline {
      // Before the table, each period's report kept its scan's rates: the newest first, once.
      for saved in (cache?.summaries.values ?? [:].values).sorted(by: { $0.date > $1.date }) {
        savedRates.merge(saved.report.pricing ?? [:]) { kept, _ in kept }
      }
      if !savedRates.isEmpty { saveRates() }
    }
    storedClaudeAccount = ClaudeAccountFile(directory: cacheURL.deletingLastPathComponent()).load()
    rememberClaudeAccount(
      latestClaudeAccount(cache?.summaries.values.compactMap(\.report.claudeAccount) ?? []))
    do {
      archive = try archiveFile.load() ?? MetricsArchive()
      let encoder = JSONEncoder()
      encoder.outputFormatting = .sortedKeys
      let loaded = try? encoder.encode(archive)
      // The saved full scans, read online: the cache is that of the current mode.
      for (key, saved) in (cache?.summaries ?? [:]).sorted(by: { lhs, rhs in
        metricsIngestOrder((lhs.key, lhs.value.date), (rhs.key, rhs.value.date))
      }) where !offline && metricsRecordsDays(for: key) {
        archive.ingest(saved.report)
      }
      // Written only when something changed, or the first time: another computer dates its
      // copy by this file, so a launch alone must not make an old copy look new.
      // A damaged file, read from its recovery copy, is written again at once, even empty.
      let damaged =
        FileManager.default.fileExists(atPath: archiveURL.path) && !archiveFile.primaryIsReadable
      if damaged
        || (!archive.agents.isEmpty
          && (!archiveFile.primaryIsReadable || (try? encoder.encode(archive)) != loaded))
      {
        try archiveFile.save(archive)
      }
      if !archive.agents.isEmpty {
        summary = archive.report(
          period: effectivePeriod, live: summary, resetStart: resetStartDate)
      }
    } catch {
      archiveWritable = false
      errors["archive"] =
        AppMessage.metricsHistory.rawValue
    }
    reloadQuotas()
    publishSummary()
  }

  /// Same as `reloadQuotas`, but decodes the multi-megabyte archive off the main
  /// thread so the window never stops responding while the collector writes it.
  func reloadQuotasInBackground() async {
    let file = QuotaHistoryFile(directory: cacheURL.deletingLastPathComponent())
    let date = try? file.url.resourceValues(forKeys: [.contentModificationDateKey])
      .contentModificationDate
    if let date, date == quotaFileDate { return }
    let loaded = await Task.detached(priority: .utility) { Result { try file.load() } }.value
    switch loaded {
    case .success(let saved):
      if let saved { quotaHistory = saved }
      quotaFileDate = date
      errors["quotaHistory"] = nil
    case .failure:
      errors["quotaHistory"] =
        AppMessage.quotaHistoryRead.rawValue
    }
  }

  func reloadQuotas() {
    do {
      let file = QuotaHistoryFile(directory: cacheURL.deletingLastPathComponent())
      let date = try? file.url.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate
      if let date, date == quotaFileDate { return }
      if let saved = try file.load() {
        quotaHistory = saved
      }
      quotaFileDate = date
      errors["quotaHistory"] = nil
    } catch {
      errors["quotaHistory"] =
        AppMessage.quotaHistoryRead.rawValue
    }
  }

  func start() async {
    guard !started else { return }
    started = true
    configureQuotaCollector()
    // Only once turned on in Settings: the agent keeps reading quotas after the app quits.
    if defaults.bool(forKey: "backgroundQuotas") {
      do { try await QuotaService.registerForCurrentBundle() } catch {
        errors["quotaService"] =
          AppMessage.backgroundStart.rawValue
      }
    }
    // The footnote names where readings come from before the first check of the collector.
    collectsInBackground = QuotaService.service.status == .enabled
    async let quotas: () = watchQuotas()
    async let reports: () = refreshReports()
    _ = await (quotas, reports)
    started = false
  }

  /// Offline mode or the quota switch changed: the collector, the shown quotas and the period's
  /// report (read with or without its online block) follow.
  private func quotaReadingChanged() {
    configureQuotaCollector()
    publishSummary()
    if started { queueSummary(force: true, includeHistory: false) }
  }

  private func configureQuotaCollector() {
    guard
      configuredQuotaSource != quotaSourceKey || configuredDisabled != disabledHarnesses
        || configuredPaused != !quotasOn
    else { return }
    do {
      try QuotaCollectorConfig(
        customPath: customPath, codexHomes: codexHomes, disabled: disabledHarnesses,
        paused: !quotasOn
      )
      .save(directory: cacheURL.deletingLastPathComponent())
      configuredQuotaSource = quotaSourceKey
      configuredDisabled = disabledHarnesses
      configuredPaused = !quotasOn
      errors["quotaConfig"] = nil
    } catch {
      errors["quotaConfig"] = AppMessage.backgroundSettings.rawValue
    }
  }

  private func watchQuotas() async {
    while !Task.isCancelled {
      quotaCheckDate = .now
      configureQuotaCollector()
      await reloadQuotasInBackground()
      let backgroundEnabled = defaults.bool(forKey: "backgroundQuotas")
      let status = QuotaService.service.status
      if collectsInBackground != (status == .enabled) { collectsInBackground = status == .enabled }
      if status == .enabled {
        errors["quotaService"] = nil
      } else if backgroundEnabled {
        errors["quotaService"] =
          status == .requiresApproval
          ? AppMessage.backgroundApproval.rawValue
          : AppMessage.backgroundUnavailable.rawValue
      } else {
        errors["quotaService"] = nil
      }
      await refreshQuotasIfNeeded(backgroundAvailable: status == .enabled)
      try? await Task.sleep(for: .seconds(5))
    }
  }

  func refreshQuotasIfNeeded(backgroundAvailable: Bool, now: Date = .now) async {
    await reloadQuotasInBackground()
    guard quotasOn else { return }
    let sourceChanged = collectedQuotaSource != quotaSourceKey
    let retryDue = now.timeIntervalSince(quotaCollectionDate ?? .distantPast) >= 60
    // Registration is not evidence of successful collection: launchd can stay
    // enabled after a spawn failure. Recover before readings become stale.
    var agents = ["codex", "claude"].filter { !disabledHarnesses.contains($0) }
    if cursorHasPromotionalCredits(ownSummary?.cursorAccount) { agents.append("cursor") }
    let overdue = agents.contains { agent in
      guard let reading = quotaHistory.latest(agent: agent, source: quotaSourceKey) else {
        return true
      }
      return now.timeIntervalSince(reading.date) >= 60 || quotaError(for: agent) != nil
    }
    if sourceChanged || (retryDue && (!backgroundAvailable || overdue)) {
      await collectQuotasNow()
    }
  }

  /// `force` is a hard refresh. One requested during a running collection runs
  /// right after it rather than being dropped.
  func collectQuotasNow(force: Bool = false) async {
    guard quotasOn else { return }
    guard !isCollectingQuotas else {
      if force { pendingForcedCollection = true }
      return
    }
    isCollectingQuotas = true
    defer { isCollectingQuotas = false }
    var force = force
    repeat {
      pendingForcedCollection = false
      configureQuotaCollector()
      collectedQuotaSource = quotaSourceKey
      quotaCollectionDate = .now
      do {
        try await QuotaCollector.collect(
          directory: cacheURL.deletingLastPathComponent(), force: force)
        errors["quotaCollector"] = nil
      } catch {
        errors["quotaCollector"] =
          AppMessage.collectorSave.rawValue
      }
      await reloadQuotasInBackground()
      quotaCheckDate = .now
      force = pendingForcedCollection
    } while force
  }

  private func refreshReports() async {
    await refresh()
    // A clock that never goes back: setting the system time back does not put the reading off.
    let clock = ContinuousClock()
    var last = clock.now
    lastAutoRefresh = .now
    while !Task.isCancelled {
      // The choice is looked at again every minute, so a new one applies at once: Never stops
      // the regular reading (only at startup and with ⟳), a shorter one brings the next forward.
      let next = refreshMinutes > 0 ? last + .seconds(refreshMinutes * 60) : nil
      if let next, next <= clock.now {
        await refresh()
        last = clock.now
        lastAutoRefresh = .now
        continue
      }
      try? await Task.sleep(for: min(.seconds(60), next.map { $0 - clock.now } ?? .seconds(60)))
    }
  }

  /// The plan the CLI last named for a harness. A period without its usage carries none, and the
  /// plan does not follow the period: the newest report that names it stands, the one shown
  /// included, so an older period's report never brings back a plan left since (Codex Plus after
  /// a move to Free).
  func knownPlan(for agent: String) -> SubscriptionAgent? {
    func named(_ report: SummaryReport?) -> SubscriptionAgent? {
      report?.subscription?.agents.first { $0.agent == agent && !($0.plan ?? "").isEmpty }
    }
    let shown = summary.map { [(report: $0, date: updated["summary"] ?? .distantPast)] } ?? []
    let saved = (cache.map { Array($0.summaries.values) } ?? []).map {
      (report: $0.report, date: $0.date)
    }
    return (shown + saved).sorted { $0.date > $1.date }.lazy.compactMap { named($0.report) }.first
  }

  /// The Claude Code or Codex sign-in to renew, from the dates the collector keeps.
  func signInAlert(for agent: String) -> SignInAlert? {
    guard quotasOn, !disabledHarnesses.contains(agent) else { return nil }
    return AgentBurn.signInAlert(
      agent: agent, end: quotaHistory.signIn(agent: agent, source: quotaSourceKey),
      now: quotaCheckDate)
  }

  /// Claude Code's sign-in refused by Anthropic, as the last report says.
  var claudeSignInExpired: Bool {
    guard quotasOn, !disabledHarnesses.contains("claude") else { return false }
    // The newest reading collected, before the over-count filter that may hold it back.
    return claudeSignInRefused(
      status: claudeStatus?.value, statusDate: claudeStatus?.date,
      readAt: quotaHistory.latest(agent: "claude", source: quotaSourceKey)?.date,
      now: quotaCheckDate)
  }

  /// The sign-in notice at the top of a harness page: a countdown is left out once Claude Code's
  /// sign-in is already refused, which the quota card says.
  func shownSignInAlert(for agent: String) -> SignInAlert? {
    guard let alert = signInAlert(for: agent) else { return nil }
    if agent == "claude", alert.state != .ended, claudeSignInExpired { return nil }
    return alert
  }

  func quotaError(for agent: String) -> String? {
    (errors["quotaHistory"] ?? errors["quotaConfig"] ?? errors["quotaCollector"]
      ?? quotaHistory.failures[quotaSourceKey]?[agent]).map { errorText($0) }
  }

  /// Reports and live quotas together. `hard` re-reads every live meter now,
  /// bypassing shared readings and retrying each provider fallback.
  func refreshAll(hard: Bool = false) async {
    async let quotas: () = collectQuotasNow(force: hard)
    await refresh()
    await quotas
  }

  func refresh() async {
    guard !isRefreshing else { return }
    isRefreshing = true
    defer { isRefreshing = false }
    queueSummary(force: true, includeHistory: true)
    // The other devices are read again with each refresh, offline too.
    readOtherDevices()
    let summaries = summaryTask
    let selectedAgent = currentQuery.agent
    do {
      let executable = try CLIClient.executable(customPath: customPath)
      let useOffline = offline
      // Quota collection is independent; these reports provide spend details.
      // Every report rescans all agent logs, so run them one after another, never at once:
      // parallel scans used several gigabytes of RAM and every core, freezing the Mac.
      await summaries?.value
      // These reports read the quota online: none while quotas are not read.
      for agent in ["codex", "claude"]
      where quotasOn && (selectedAgent == nil || selectedAgent == agent)
        && !disabledHarnesses.contains(agent)
      {
        await loadHarness(agent, executable: executable, offline: useOffline)
      }
    } catch {
      for agent in ["codex", "claude"] where selectedAgent == nil || selectedAgent == agent {
        errors[agent] = error.localizedDescription
      }
    }
    await summaries?.value
  }

  private func savedSummary(for query: SummaryQuery) -> CachedReport<SummaryReport>? {
    savedSummaryKey(for: query).flatMap { cache?.summaries[$0] }
  }

  /// The key of the saved report shown for `query`, the newest that can serve it.
  private func savedSummaryKey(for query: SummaryQuery) -> String? {
    guard cache?.source == sourceKey else { return nil }
    // An all-harness report can satisfy a focused request, never the reverse; and one read with
    // every harness can stand for one read without some, filtered when shown, until it is read.
    return [query.cacheKey, query.periodKey, query.fullPeriodKey]
      .compactMap { key in cache?.summaries[key].map { (key: key, date: $0.date) } }
      .max { $0.date < $1.date }?.key
  }

  private func isFresh(_ query: SummaryQuery, interval: TimeInterval? = nil) -> Bool {
    guard let saved = savedSummary(for: query) else { return false }
    return Calendar.current.isDateInToday(saved.date)
      && Date.now.timeIntervalSince(saved.date)
        < (interval ?? (refreshMinutes > 0 ? Double(refreshMinutes * 60) : .infinity))
  }

  private func publishSummary() {
    // Apply the account status before choosing a period: an expired sign-in can hide its quota.
    let claudeEntries =
      cache?.summaries.values.sorted { $0.date > $1.date }
      .filter { $0.report.claudeAccount != nil || $0.report.claudeAccountStatus != nil } ?? []
    claudeStatus = claudeEntries.first.map { ($0.report.claudeAccountStatus, $0.date) }
    let resetStart = resetStartDate
    let resetMoved = resetStart != publishedResetStart
    publishedResetStart = resetStart
    let saved = savedSummary(for: currentQuery)
    var summary =
      archive.agents.isEmpty
      ? saved?.report
      : archive.report(period: effectivePeriod, live: saved?.report, resetStart: resetStart)
    // Account allowance is independent of the selected historical date range.
    summary?.cursorAccount =
      cache?.summaries.values.sorted { $0.date > $1.date }
      .compactMap { $0.report.cursorAccount }.first
    summary?.claudeAccount = latestClaudeAccount(
      claudeEntries.compactMap { $0.report.claudeAccount } + [storedClaudeAccount].compactMap { $0 })
    summary?.claudeAccountStatus = claudeStatus?.value
    // Rates do not depend on the period, and a report rebuilt from the archive has none: the
    // saved ones, and this session's offline or built-in ones over them.
    let rates = savedRates.merging(sessionRates) { _, session in session }
    summary?.pricing = rates.isEmpty ? nil : rates
    summary = summary.map { withoutHarnesses($0, disabledHarnesses) }
    // Quotas not read are not shown anywhere, the Claude and Cursor meters included.
    if !quotasOn {
      summary?.cursorAccount = nil
      summary?.claudeAccount = nil
      summary?.claudeAccountStatus = nil
    }
    ownSummary = summary
    self.summary = shownSummary(own: summary)
    updated["summary"] = saved?.date
    errors["summary"] = summaryErrors[currentQuery.cacheKey]
    if started, period == .rtd, resetMoved { queueSummary() }
  }

  /// The full scan of every harness read that each refresh also runs, whatever the page.
  private var historyQuery: SummaryQuery {
    SummaryQuery(period: .all, agent: nil, agents: scannedHarnesses, value: quotasOn)
  }

  /// A failed read for the status bar, as `scanError` on Windows: the page's own, or else the
  /// full scan's, which a page of another period does not show.
  var scanError: String? { errors["summary"] ?? summaryErrors[historyQuery.cacheKey] }

  private func queueSummary(force: Bool = false, includeHistory: Bool = false) {
    if cache?.source != sourceKey {
      cache = ReportCache(source: sourceKey, summaries: [:], harnesses: [:])
      // The reports they flagged are gone with it.
      builtInPriceReads = []
      reports = [:]
      updated = [:]
      summaryErrors = [:]
      publishSummary()
    }
    let query = currentQuery
    // As on Windows, each refresh is also a full scan of every harness read, whatever the page:
    // the days kept and the last scan shared with other devices (`report-cache.json`) are those
    // of the last one. A picker change does not ask for it.
    let history = historyQuery
    // A forced full scan still waiting as the overview's own read is not lost when the picker
    // moves on before it starts.
    if let waiting = pendingSummary, waiting.force, waiting.query == history, query != history {
      pendingHistory = (history, true)
    }
    // The same read asked again (another period giving the same query) stays forced if it was.
    let forced = force || (pendingSummary.map { $0.force && $0.query == query } ?? false)
    pendingSummary = forced || !isFresh(query) ? (query, forced) : nil
    // One waiting with another harness list (one just turned off), or still asking for the
    // quotas once their reading is off, is dropped.
    if pendingHistory?.query != history { pendingHistory = nil }
    if includeHistory, query != history, force || !isFresh(history) {
      pendingHistory = (history, force || pendingHistory?.force == true)
    }
    // On the overview over all time, its own read is that full scan: one read, forced if either
    // was.
    if query == history, let waiting = pendingHistory {
      pendingSummary = (history, waiting.force || pendingSummary?.force == true)
      pendingHistory = nil
    }
    guard summaryTask == nil, pendingSummary != nil || pendingHistory != nil else { return }
    summaryTask = Task {
      defer { summaryTask = nil }
      while pendingSummary != nil || pendingHistory != nil {
        // Coalesce quick selections before starting another expensive process.
        try? await Task.sleep(for: .milliseconds(200))
        if let pending = pendingSummary {
          pendingSummary = nil
          if pending.force || !isFresh(pending.query) { await loadSummary(pending.query) }
        } else if let history = pendingHistory {
          pendingHistory = nil
          if history.force || !isFresh(history.query) { await loadSummary(history.query) }
        }
      }
    }
  }

  private func loadSummary(_ query: SummaryQuery) async {
    let source = sourceKey
    do {
      let executable = try CLIClient.executable(customPath: customPath)
      let (read, output) = try await CLIClient.readWithOutput(
        SummaryReport.self, executable: executable,
        arguments: query.arguments, offline: offline,
        environment: cliEnvironment(agents: query.agent.map { [$0] } ?? query.agents))
      guard source == sourceKey else { return }
      var report = read
      // A new reset day replaces the report of the previous one.
      if query.since != nil {
        for key in cache?.summaries.keys ?? [:].keys
        where key.hasPrefix("rtd@") && key != query.cacheKey
          && key.hasSuffix(query.agent.map { ":" + $0 } ?? "")
        {
          cache?.summaries[key] = nil
        }
      }
      // One overview report per period: one read with another harness list would pass for this
      // one once the list changes back, or replay older days over newer ones at the next launch.
      if query.agent == nil {
        for key in cache?.summaries.keys ?? [:].keys
        where key != query.cacheKey && !key.contains(":")
          && key.split(separator: "~", maxSplits: 1).first.map(String.init) == query.fullPeriodKey
        {
          cache?.summaries[key] = nil
        }
      }
      // The rates go to their own table, not with the period's report: offline (this scan's mode,
      // the source not having changed since it started) or built into the CLI, for this session
      // only.
      if let rates = report.pricing {
        if offline || report.pricingFallback == true {
          sessionRates.merge(rates) { _, new in new }
        } else {
          savedRates.merge(rates) { _, new in new }
          sessionRates = sessionRates.filter { rates[$0.key] == nil }
          saveRates()
        }
      }
      if !offline {
        if report.pricingFallback == true {
          builtInPriceReads.insert(query.cacheKey)
        } else {
          builtInPriceReads.remove(query.cacheKey)
        }
      }
      report.pricing = nil
      report.pricingFallback = nil
      cache?.summaries[query.cacheKey] = CachedReport(report: report, date: .now)
      saveCache()
      rememberClaudeAccount(report.claudeAccount)
      recordAccountQuotas(report)
      // As on Windows: the last full scan goes to `report-cache.json`, and its days to the
      // archive only when read online.
      if query.agent == nil, query.period == .all {
        do {
          try SharedReportFile(directory: cacheURL.deletingLastPathComponent())
            .save(output: output, loadedAt: .now)
          errors["sharedReport"] = nil
        } catch {
          errors["sharedReport"] = AppMessage.sharedReport.rawValue
        }
      }
      if !offline, metricsRecordsDays(for: query.cacheKey) {
        archive.ingest(report)
        if archiveWritable {
          do {
            try archiveFile.save(archive)
            errors["archive"] = nil
          } catch {
            errors["archive"] = AppMessage.dailyMetrics.rawValue
          }
        }
      }
      summaryErrors[query.cacheKey] = nil
      publishSummary()
    } catch {
      guard source == sourceKey else { return }
      summaryErrors[query.cacheKey] = error.localizedDescription
      if query == currentQuery { errors["summary"] = error.localizedDescription }
    }
  }

  private func loadHarness(_ agent: String, executable: URL, offline: Bool) async {
    do {
      let source = sourceKey
      let report = try await CLIClient.read(
        HarnessReport.self, executable: executable,
        arguments: ["harness", agent], offline: offline,
        environment: cliEnvironment(agents: [agent]))
      guard source == sourceKey else { return }
      let date = Date.now
      cache?.harnesses[agent] = CachedReport(report: report, date: date)
      saveCache()
      reports[agent] = report
      updated[agent] = date
      errors[agent] = nil
      republishIfResetMoved()
    } catch { errors[agent] = error.localizedDescription }
  }

  /// Keep the displayed totals on the same period as the label, even when a failed quota
  /// disappears as the clock advances without a new reading.
  private func republishIfResetMoved() {
    guard period == .rtd, resetStartDate != publishedResetStart else { return }
    publishSummary()
  }

  func changePeriod() {
    publishSummary()
    queueSummary()
  }

  private func saveRates() {
    try? ModelRatesFile(directory: cacheURL.deletingLastPathComponent()).save(savedRates)
  }

  private func saveCache() {
    do {
      if let cache {
        try ReportCacheFile(directory: cacheURL.deletingLastPathComponent()).save(cache)
      }
      errors["cache"] = nil
    } catch { errors["cache"] = AppMessage.reportCache.rawValue }
  }

  var chartDomain: ClosedRange<Date>? {
    chartDomain(of: summary, ownDays: !deviceChoice.deviceOnly)
  }
  /// The chart range of the menu bar's panel, which shows this Mac whatever device is chosen.
  var ownChartDomain: ClosedRange<Date>? { chartDomain(of: ownSummary, ownDays: true) }
  private func chartDomain(of report: SummaryReport?, ownDays: Bool) -> ClosedRange<Date>? {
    var dates = Set(report?.daily?.map(\.date) ?? [])
    for name in knownAgents where ownDays {
      dates.formUnion(archivedDaily(for: name).map(\.date))
    }
    return activityChartDomain(
      period: effectivePeriod, knownDates: Array(dates), resetStart: resetStartDate)
  }

  var remainingPercent: Double? {
    guard let shownQuotaSource else { return nil }
    return remainingQuota(
      for: shownQuotaSource, forecast: forecast(for: shownQuotaSource.rawValue),
      cursorAccount: ownSummary?.cursorAccount)
  }

  /// This app's data folder, which no other device may point at.
  var dataDirectory: URL { cacheURL.deletingLastPathComponent() }

  /// This Mac's spend beside its name in the side bar: the period's; all time under Reset to
  /// date, as each device's.
  var ownSidebarSpend: Double? {
    guard period == .rtd, !archive.agents.isEmpty else { return ownSummary?.totals.totalCost }
    return withoutHarnesses(archive.report(period: .all, live: nil), disabledHarnesses)
      .totals.totalCost
  }

  /// The days kept of a Hermes device (`device:<id>`).
  func hermesDays(_ key: String) -> [String: [String: DailyUsage]] { archive.devices[key] ?? [:] }

  /// Keeps the days of a Hermes device's scan read online, as Windows' `cacheReport`: `online`
  /// is the mode the scan ran in, not the one it ends in.
  func recordHermesDays(_ report: SummaryReport, key: String, online: Bool) {
    guard online else { return }
    archive.ingest(report, device: key)
    guard archiveWritable else { return }
    do {
      try archiveFile.save(archive)
      errors["archive"] = nil
    } catch {
      errors["archive"] = AppMessage.dailyMetrics.rawValue
    }
  }

  /// Whether this Mac kept a day of `agent`.
  func hasArchivedDays(_ agent: String) -> Bool { archive.agents[agent] != nil }

  func archivedDaily(for agent: String) -> [DailyUsage] {
    Array(archive.agents[agent, default: [:]].values).sorted { $0.date < $1.date }
  }

  func blendRates(for agent: String) -> QuotaBlendRates? {
    guard let forecast = forecast(for: agent) else { return nil }
    return quotaBlendRates(
      forecast: forecast, report: reports[agent], daily: archivedDaily(for: agent))
  }

  /// The 5-hour session of Claude or Codex, as `reading.sessionWindow` on Windows: only while the
  /// newest reading of the quota came with it. Codex Free has none: from its first reading, a
  /// session read on Plus before is no longer shown, though its window has not reset.
  func sessionForecast(for agent: String) -> Forecast? {
    let key = sessionQuotaAgent(agent)
    guard
      agent != "claude" || forecast(for: agent) != nil,
      sessionIsCurrent(
        sessionRead: quotaHistory.latest(agent: key, source: quotaSourceKey)?.date,
        quotaRead: quotaHistory.latest(agent: agent, source: quotaSourceKey)?.date)
    else { return nil }
    return forecast(for: key)
  }

  /// This Mac's quota: the pages of another device alone show none, the menu bar always does.
  func forecast(for agent: String) -> Forecast? {
    // A disabled harness's quota is neither read nor shown, its session included; no quota is
    // while quotas are not read, their history kept for when they come back.
    guard quotasOn,
      !disabledHarnesses.contains(agent.replacingOccurrences(of: "-session", with: ""))
    else {
      return nil
    }
    if agent == "cursor" { return cursorForecast() }
    if let reading = quotaHistory.current(agent: agent, source: quotaSourceKey) {
      return visibleQuota(
        Forecast(window: reading.window, observedAt: reading.date, isLive: true), for: agent)
    }
    guard let window = reports[agent]?.window, window.isValid, let date = updated[agent] else {
      return nil
    }
    return visibleQuota(Forecast(window: window, observedAt: date), for: agent)
  }

  /// As on Windows, a failed Claude read can keep the last reading on screen for five minutes.
  /// The archive still feeds the historical chart after the current quota becomes unavailable.
  private func visibleQuota(_ reading: Forecast, for agent: String) -> Forecast? {
    if agent == "claude", quotaCheckDate.timeIntervalSince(reading.observedAt) >= 300,
      quotaError(for: agent) != nil || claudeSignInExpired
    {
      return nil
    }
    return reading
  }

  private func cursorForecast() -> Forecast? {
    cursorMeterForecast(
      account: ownSummary?.cursorAccount, now: quotaCheckDate,
      stored: quotaHistory.current(agent: "cursor", source: quotaSourceKey).map {
        Forecast(window: $0.window, observedAt: $0.date, isLive: true)
      })
  }

  private func recordAccountQuotas(_ report: SummaryReport) {
    let readings = [
      report.cursorAccount.flatMap { cursorQuotaReading($0) },
      report.claudeAccount.flatMap { claudeSessionReading($0) },
      report.claudeAccount.flatMap { claudeWeeklyReading($0) },
    ].compactMap { $0 }
    guard !readings.isEmpty else { return }
    do {
      quotaHistory = try QuotaHistoryFile(directory: cacheURL.deletingLastPathComponent())
        .commit(readings, source: quotaSourceKey)
      errors["quotaHistory"] = nil
    } catch {
      errors["quotaHistory"] =
        AppMessage.quotaHistorySave.rawValue
    }
  }

  private func rememberClaudeAccount(_ account: ClaudeAccount?) {
    guard let account,
      (account.observedAtMs ?? 0) >= (storedClaudeAccount?.observedAtMs ?? 0)
    else { return }
    storedClaudeAccount = account
    do {
      try ClaudeAccountFile(directory: cacheURL.deletingLastPathComponent()).save(account)
      errors["claudeAccount"] = nil
    } catch {
      errors["claudeAccount"] =
        AppMessage.claudeAccountSave.rawValue
    }
  }

  func archivedSamples(for agent: String) -> [QuotaSample] {
    quotaHistory.latest(agent: agent, source: quotaSourceKey) == nil
      ? history[agent] ?? [] : quotaHistory.samples(agent: agent, source: quotaSourceKey)
  }

  func chartRange(for agent: String) -> QuotaChartRange {
    agent == "cursor" ? cursorQuotaChartRange : quotaChartRange
  }

  func samples(for agent: String, range: QuotaChartRange = .rte, now: Date = .now) -> [QuotaSample]
  {
    guard let forecast = forecast(for: agent) else { return [] }
    return quotaChartSamples(
      archivedSamples(for: agent), range: range, forecast: forecast, now: now)
  }

  func resets(for agent: String) -> [QuotaReset] {
    quotaHistory.resets(agent: agent, source: quotaSourceKey)
  }

  /// The weekly limit used per day, from this Mac's own readings (Claude, whose provider gives no
  /// daily figures); `nil` while no weekly quota was ever read.
  func readingLimitDays(for agent: String) -> [LimitDay]? {
    // Quotas not read are not shown, their history included.
    guard quotasOn else { return nil }
    let readings = quotaHistory.cycleConsistentReadings(agent: agent, source: quotaSourceKey)
    guard !readings.isEmpty else { return nil }
    return limitDays(limitCycles(readings), now: .now)
  }

  /// The closed cycles of a quota series, newest first, for the ‹ › of its panel. Given the
  /// current window's length, only cycles as long: a weekly history after a move to Codex Free
  /// is not a monthly one, as the Windows app keys its series by window length.
  func pastCycles(for agent: String, before: Date, minutes: Double? = nil) -> [PastQuotaCycle] {
    pastQuotaCycles(
      quotaHistory.cycleConsistentReadings(agent: agent, source: quotaSourceKey).filter { reading in
        minutes.map { abs(reading.window.windowMinutes - $0) < 1 } ?? true
      }, before: before)
  }

  /// Start of the weekly quota cycle, for Reset to date. As on Windows, only Claude and Codex
  /// have one (Cursor's credit window is not a reset cycle), and it is the start of the current
  /// window: a detected reset is dated when it was seen, and a cycle that stays at 0% leaves none.
  var resetStartDate: Date? {
    resetStart(for: selection == "summary" ? shownQuotaSource?.rawValue ?? "" : selection)
  }

  func resetStart(for agent: String) -> Date? {
    // Without quotas read there is no cycle to start from, the archived resets included.
    guard agent != "cursor", quotasOn else { return nil }
    if let start = forecast(for: agent)?.start { return start }
    // A past Claude reset cannot define the current period after the quota disappears.
    return agent == "claude" ? nil : resets(for: agent).last?.date
  }

  /// The quota pills of Claude and Codex, the harnesses whose quota is read, as Windows'
  /// `QUOTA_HARNESSES`; the side bar and the overview show the same.
  func quotaPills(for agent: String) -> QuotaPillsState? {
    guard agent == "claude" || agent == "codex", let weekly = forecast(for: agent) else {
      return nil
    }
    return quotaPillsState(
      weekly: weekly, session: sessionForecast(for: agent), now: quotaCheckDate)
  }

  /// The spend beside a page in the side bar, as on Windows: the period's; under Reset to date,
  /// each subscription from its own reset day and the rest over all time, whatever page is open.
  func sidebarSpend(for agent: String?) -> Double? {
    var report = summary
    // Another device alone has no reset day: its pages show all time.
    if period == .rtd, !deviceChoice.deviceOnly, !archive.agents.isEmpty {
      let start = agent.flatMap(resetStart(for:))
      let since: UsagePeriod = start == nil ? .all : .rtd
      let own = withoutHarnesses(
        archive.report(period: since, live: nil, resetStart: start), disabledHarnesses)
      let others = shownDeviceSources.compactMap {
        deviceReport($0, period: since, resetStart: start, disabled: disabledHarnesses)
      }
      report = others.isEmpty ? own : mergeReports([own] + others)
    }
    guard let agent else { return report?.totals.totalCost }
    // A harness with nothing spent in the period is at 0, as Windows' `filterReport` keeps it;
    // one never used shows nothing.
    return report.flatMap { report in
      report.agents.first { $0.agent == agent }?.totalCost
        ?? (hasHistory(agent) ? 0 : nil)
    }
  }

}

/// A refused sign-in, as the report read at `statusDate` says, unless a reading collected after
/// that report proves Claude Code renewed it (with `/login`): however old that reading gets. A
/// reading dated after `now` (the clock set back) proves nothing.
func claudeSignInRefused(status: String?, statusDate: Date?, readAt: Date?, now: Date) -> Bool {
  guard status == "signInExpired" else { return false }
  guard let readAt, let statusDate, readAt <= now else { return true }
  return readAt <= statusDate
}

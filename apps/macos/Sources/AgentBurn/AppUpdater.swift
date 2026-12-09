import Combine
import Sparkle
import SwiftUI

/// Automatic checks, as on Windows (`FIRST_CHECK_MS`, `CHECK_EVERY_MS`): 20 seconds after launch
/// or after they are turned back on, then every 6 hours.
private let firstCheckDelay: TimeInterval = 20
private let checkEvery: TimeInterval = 6 * 3600
/// The automatic checks switch, this app's own: Sparkle's scheduled checks stay off.
private let autoCheckKey = "autoUpdate"
/// Where Sparkle kept that switch in 0.9.0.
private let sparkleAutoCheckKey = "SUEnableAutomaticChecks"

/// Whether automatic checks are on at launch: the choice saved, else the one 0.9.0 left in
/// Sparkle's setting, else on.
func automaticChecksOn(saved: Any?, sparkle: Any?) -> Bool {
  (saved as? Bool) ?? (sparkle as? Bool) ?? true
}

/// Updates as on Windows. This app checks by itself with Sparkle's information-only check, which
/// opens no window and leaves nothing pending: the footer's link and the Updates card offer a
/// version found, and their button opens Sparkle's window. Sparkle's own scheduled checks would
/// keep a version found waiting in a hidden alert, and check no more until it is answered.
@MainActor final class AppUpdater: ObservableObject {
  static let shared = AppUpdater()
  private let controller: SPUStandardUpdaterController
  /// Held here: the controller keeps its delegate weakly.
  private let events = UpdateEvents()
  /// Whether this build has a feed: plain SwiftPM executables, tests and the test app have none.
  private let configured: Bool
  @Published private(set) var canCheck = false
  /// The version the last check found, offered until a check finds none or it is skipped.
  @Published private(set) var found: String?
  /// Whether the last check that got an answer found no newer version.
  @Published private(set) var upToDate = false
  /// While an automatic check runs; one asked for shows in Sparkle's window.
  @Published private(set) var checking = false
  /// The last check's failure, cleared by the next check.
  @Published private(set) var checkError: String?
  /// The last check that got an answer in this session, as on Windows.
  @Published private(set) var lastCheck: Date?
  /// When the next automatic check is due; nil while they are off.
  @Published private(set) var nextCheck: Date?
  @Published var automaticallyChecks: Bool {
    didSet {
      UserDefaults.standard.set(automaticallyChecks, forKey: autoCheckKey)
      schedule()
    }
  }
  private var timer: Timer?
  /// An automatic check fell due while Sparkle was busy, its window open on a version or an
  /// error, or not started yet: it runs once, when its session ends or once it is ready.
  private var overdue = false
  private var offline = UserDefaults.standard.bool(forKey: "offline")
  private var observations: [AnyCancellable] = []

  private init() {
    configured = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
    let defaults = UserDefaults.standard
    let automatic = automaticChecksOn(
      saved: defaults.object(forKey: autoCheckKey),
      sparkle: defaults.object(forKey: sparkleAutoCheckKey))
    defaults.set(automatic, forKey: autoCheckKey)
    automaticallyChecks = automatic
    controller = SPUStandardUpdaterController(
      startingUpdater: false, updaterDelegate: events, userDriverDelegate: nil)
    events.owner = self
    guard configured else { return }
    controller.updater.automaticallyChecksForUpdates = false
    controller.startUpdater()
    observations.append(
      controller.updater.publisher(for: \.canCheckForUpdates)
        .receive(on: RunLoop.main)
        .sink { [weak self] ready in
          guard let self else { return }
          self.canCheck = ready
          // Ready at last after its start; an open window is waited for in `finished`.
          if ready && self.overdue { self.runCheck() }
        })
    // Offline mode pauses the automatic checks, and going back online plans one again.
    observations.append(
      NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
          guard let self else { return }
          let offline = UserDefaults.standard.bool(forKey: "offline")
          guard offline != self.offline else { return }
          self.offline = offline
          // An earlier failure is forgotten offline, as on Windows.
          if offline { self.checkError = nil }
          self.schedule()
        })
    schedule()
  }

  /// Checks now in Sparkle's window, which shows a version already found.
  func check() { controller.checkForUpdates(nil) }

  /// Plans the first automatic check, or none while they are off or offline.
  private func schedule() {
    timer?.invalidate()
    timer = nil
    nextCheck = nil
    overdue = false
    guard configured, automaticallyChecks, !offline else { return }
    plan(after: firstCheckDelay)
  }

  private func plan(after delay: TimeInterval) {
    nextCheck = Date.now.addingTimeInterval(delay)
    timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated { self?.runCheck() }
    }
  }

  /// An automatic check: it opens no window, and the next one is due 6 hours after it. While
  /// Sparkle is busy, it waits for it (`overdue`), with no retry in between. Sparkle says it can
  /// check while its window shows a version or an error, but it refuses a check until that
  /// session ends: `sessionInProgress` tells it.
  private func runCheck() {
    let updater = controller.updater
    guard updater.canCheckForUpdates, !updater.sessionInProgress else {
      overdue = true
      nextCheck = nil
      return
    }
    overdue = false
    checking = true
    checkError = nil
    updater.checkForUpdateInformation()
    plan(after: checkEvery)
  }

  fileprivate func found(_ version: String) {
    found = version
    upToDate = false
    lastCheck = .now
  }

  fileprivate func noneFound() {
    found = nil
    upToDate = true
    lastCheck = .now
  }

  fileprivate func skipped(_ version: String) {
    if found == version { found = nil }
  }

  fileprivate func finished(_ error: NSError?) {
    checking = false
    // A session ended, its window closed: a check that fell due meanwhile runs now, after
    // Sparkle is done with this callback.
    if overdue {
      DispatchQueue.main.async { [weak self] in
        if self?.overdue == true { self?.runCheck() }
      }
    }
    guard let error else {
      checkError = nil
      return
    }
    // No version found, a check refused offline, or an install cancelled: not a failure.
    let quiet =
      error.domain == offlineErrorDomain
      || (error.domain == SUSparkleErrorDomain
        && [noUpdateErrorCode, installationCanceledErrorCode].contains(error.code))
    checkError = quiet ? nil : error.localizedDescription
  }
}

private let offlineErrorDomain = "AIUsageRadar"
/// `SUNoUpdateError` and `SUInstallationCanceledError`.
private let noUpdateErrorCode = 1001
private let installationCanceledErrorCode = 4007

/// What Sparkle tells of a check. Offline mode pauses updates, as on Windows: no check on GitHub,
/// automatic or asked for. Sparkle calls these on the main thread.
private final class UpdateEvents: NSObject, SPUUpdaterDelegate {
  weak var owner: AppUpdater?

  private func tell(_ event: @MainActor (AppUpdater) -> Void) {
    MainActor.assumeIsolated {
      if let owner { event(owner) }
    }
  }

  func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
    guard UserDefaults.standard.bool(forKey: "offline") else { return }
    throw NSError(
      domain: offlineErrorDomain, code: 1,
      userInfo: [
        NSLocalizedDescriptionKey: tr(
          "Off in offline mode: no check on GitHub.",
          "Désactivé en mode hors ligne : aucune recherche sur GitHub.")
      ])
  }

  func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
    let version = item.displayVersionString
    tell { $0.found(version) }
  }

  func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
    tell { $0.noneFound() }
  }

  func updater(
    _ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
    forUpdate updateItem: SUAppcastItem, state: SPUUserUpdateState
  ) {
    let version = updateItem.displayVersionString
    if choice == .skip { tell { $0.skipped(version) } }
  }

  func updater(
    _ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
    error: (any Error)?
  ) {
    let error = error.map { $0 as NSError }
    tell { $0.finished(error) }
  }
}

/// The time of a check: "at 14:02" today, "on 8 Dec at 14:02" another day.
func updateCheckTime(_ date: Date, now: Date = .now) -> String {
  let time = date.formatted(.app(date: .omitted, time: .shortened))
  guard !Calendar.current.isDate(date, inSameDayAs: now) else {
    return tr("at \(time)", "à \(time)")
  }
  let day = date.formatted(.dateTime.day().month(.abbreviated).locale(Lang.current.locale))
  return tr("on \(day) at \(time)", "le \(day) à \(time)")
}

/// The installed version's line, as `checkHint` on Windows: the last check and the next
/// automatic one. It stays the same when a version is found, which gets a line of its own.
func updateCheckText(
  checking: Bool, error: String?, upToDate: Bool, last: Date?, next: Date?, now: Date = .now
) -> String {
  if checking { return tr("Checking…", "Recherche en cours…") }
  if let error { return tr("Check failed: \(error)", "Recherche impossible : \(error)") }
  let following =
    next.map {
      let time = $0.formatted(.app(date: .omitted, time: .shortened))
      return tr(" · next check around \(time)", " · prochaine vérification vers \(time)")
    } ?? ""
  guard let last else { return tr("Not checked yet", "Pas encore vérifié") + following }
  let at = updateCheckTime(last, now: now)
  return
    (upToDate
    ? tr("Up to date · checked \(at)", "À jour · vérifié \(at)")
    : tr("Checked \(at)", "Vérifié \(at)")) + following
}

struct UpdateSettings: View {
  @ObservedObject private var updater = AppUpdater.shared
  /// Offline mode pauses updates, as on Windows: greyed out here, refused by `OfflineGate`.
  @AppStorage("offline") private var offline = false
  var body: some View {
    // The Updates card of the Windows app: the switch, then the installed version and the check.
    SettingsCard(
      id: "updates", title: tr("Updates", "Mises à jour"), icon: .symbol("arrow.down.circle")
    ) {
      SettingRow(
        tr("Check for updates automatically", "Rechercher les mises à jour automatiquement"),
        offline
          ? tr(
            "Off in offline mode: no check on GitHub.",
            "Désactivé en mode hors ligne : aucune recherche sur GitHub.")
          : tr(
            "Signed updates are delivered from the open-source GitHub releases.",
            "Les mises à jour signées viennent des versions publiées sur le dépôt GitHub open source."
          )
      ) {
        SettingSwitch(
          tr("Check for updates automatically", "Rechercher les mises à jour automatiquement"),
          isOn: Binding(
            get: { !offline && updater.automaticallyChecks },
            set: { updater.automaticallyChecks = $0 })
        )
        .disabled(offline)
      }
      // Checking stays at hand when a version is found: a newer one may follow.
      SettingRow(
        tr(
          "Installed version: \(bundleVersionText())",
          "Version installée : \(bundleVersionText())"),
        updateCheckText(
          // An earlier failure is not said offline, as on Windows.
          checking: updater.checking, error: offline ? nil : updater.checkError,
          upToDate: updater.upToDate, last: updater.lastCheck, next: updater.nextCheck)
      ) {
        Button(tr("Check now", "Rechercher maintenant")) { updater.check() }.disabled(
          offline || !updater.canCheck || updater.checking)
      }
      if let version = updater.found {
        SettingRow(
          tr("Version \(version) available", "Version \(version) disponible"),
          offline
            ? tr(
              "Version \(version) was found: go back online to install it.",
              "La version \(version) a été trouvée : repassez en ligne pour l'installer.")
            : tr(
              "See what's new before installing it.", "Voir ses nouveautés avant de l'installer.")
        ) {
          Button(tr("See \(version)", "Voir la \(version)")) { updater.check() }
            .buttonStyle(.borderedProminent).disabled(offline || !updater.canCheck)
        }
      }
    }
  }
}

struct UpdateCommands: Commands {
  @ObservedObject private var updater = AppUpdater.shared
  @AppStorage("offline") private var offline = false
  var body: some Commands {
    CommandGroup(after: .appInfo) {
      Button(tr("Check for Updates…", "Rechercher les mises à jour…")) { updater.check() }.disabled(
        offline || !updater.canCheck)
    }
  }
}

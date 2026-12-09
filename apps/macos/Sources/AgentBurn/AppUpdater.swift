import Combine
import Sparkle
import SwiftUI

@MainActor final class AppUpdater: ObservableObject {
  static let shared = AppUpdater()
  private let controller: SPUStandardUpdaterController
  /// Held here: the controller keeps its delegate weakly.
  private let gate = OfflineGate()
  @Published private(set) var canCheck = false
  private var observation: AnyCancellable?

  private init() {
    // Plain SwiftPM executables and render tests have no update configuration.
    let configured = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
    controller = SPUStandardUpdaterController(
      startingUpdater: configured, updaterDelegate: gate, userDriverDelegate: nil)
    observation = controller.updater.publisher(for: \.canCheckForUpdates)
      .receive(on: RunLoop.main)
      .sink { [weak self] in self?.canCheck = $0 }
  }

  var automaticallyChecks: Bool {
    get { controller.updater.automaticallyChecksForUpdates }
    set { controller.updater.automaticallyChecksForUpdates = newValue }
  }

  func check() { controller.checkForUpdates(nil) }

  /// When Sparkle last looked for a version, if it ever did.
  var lastCheck: Date? { controller.updater.lastUpdateCheckDate }
}

/// Offline mode pauses updates, as on Windows: no check on GitHub, automatic or asked for.
private final class OfflineGate: NSObject, SPUUpdaterDelegate {
  func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
    guard UserDefaults.standard.bool(forKey: "offline") else { return }
    throw NSError(
      domain: "AIUsageRadar", code: 1,
      userInfo: [
        NSLocalizedDescriptionKey: tr(
          "Off in offline mode: no check on GitHub.",
          "Désactivé en mode hors ligne : aucune recherche sur GitHub.")
      ])
  }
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
      SettingRow(
        tr(
          "Installed version: \(bundleVersionText())",
          "Version installée : \(bundleVersionText())"),
        updater.lastCheck.map {
          let date = $0.formatted(.app(date: .abbreviated, time: .shortened))
          return tr("Last checked \(date).", "Dernière vérification : \(date).")
        } ?? tr("Not checked yet.", "Pas encore vérifié.")
      ) {
        Button(tr("Check now", "Rechercher maintenant")) { updater.check() }.disabled(
          offline || !updater.canCheck)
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

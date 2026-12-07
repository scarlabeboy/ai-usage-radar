import Combine
import Sparkle
import SwiftUI

@MainActor final class AppUpdater: ObservableObject {
  static let shared = AppUpdater()
  private let controller: SPUStandardUpdaterController
  @Published private(set) var canCheck = false
  private var observation: AnyCancellable?

  private init() {
    // Plain SwiftPM executables and render tests have no update configuration.
    let configured = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
    controller = SPUStandardUpdaterController(
      startingUpdater: configured, updaterDelegate: nil, userDriverDelegate: nil)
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

struct UpdateSettings: View {
  @ObservedObject private var updater = AppUpdater.shared
  var body: some View {
    // The Updates card of the Windows app: the switch, then the installed version and the check.
    Section("Updates") {
      Toggle(
        "Check for updates automatically",
        isOn: Binding(
          get: { updater.automaticallyChecks }, set: { updater.automaticallyChecks = $0 }))
      Text("Signed updates are delivered from the open-source GitHub releases.")
        .font(.caption).foregroundStyle(.secondary)
      LabeledContent("Installed version: \(bundleVersionText())") {
        Button("Check now") { updater.check() }.disabled(!updater.canCheck)
      }
      Text(
        updater.lastCheck.map {
          "Last checked \($0.formatted(date: .abbreviated, time: .shortened))."
        } ?? "Not checked yet."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
  }
}

struct UpdateCommands: Commands {
  @ObservedObject private var updater = AppUpdater.shared
  var body: some Commands {
    CommandGroup(after: .appInfo) {
      Button("Check for Updates…") { updater.check() }.disabled(!updater.canCheck)
    }
  }
}

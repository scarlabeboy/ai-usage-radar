import ServiceManagement
import SwiftUI

enum QuotaService {
  /// build.sh names the agent after the bundle, so the test build has its own.
  static var plistName: String {
    (Bundle.main.bundleIdentifier ?? "dev.scarlabeboy.aiusageradar") + ".quota.plist"
  }
  static var service: SMAppService { .agent(plistName: plistName) }

  /// Refresh the ServiceManagement registration so an app replacement never
  /// leaves launchd pointing at the previous signed bundle.
  static func registerForCurrentBundle() async throws {
    if service.status == .enabled {
      try await service.unregister()
    }
    try service.register()
  }
}

struct QuotaCollectionSettings: View {
  /// Off until turned on here, as Launch at login: the agent keeps running after the app quits.
  @AppStorage("backgroundQuotas") private var enabled = false
  @State private var item = LoginItem(
    readStatus: { QuotaService.service.status },
    register: { try QuotaService.service.register() },
    unregister: { try await QuotaService.service.unregister() },
    failureTitle: {
      tr(
        "Could not change background quota collection",
        "Impossible de changer le relevé des quotas en arrière-plan")
    })

  var body: some View {
    Section(tr("Background quota history", "Historique des quotas en arrière-plan")) {
      Toggle(
        tr("Collect quotas every minute", "Relever les quotas chaque minute"),
        isOn: Binding(
          get: { item.isEnabled },
          set: { value in
            enabled = value
            Task { await item.setEnabled(value) }
          })
      )
      .disabled(item.isUpdating)
      Text(
        tr(
          "Records live Codex, Claude, and Cursor promotional-credit quotas even after you quit AI Usage Radar. Collection resumes when your Mac wakes or you sign in. Saved readings remain available during outages.",
          "Enregistre en direct les quotas de Codex, de Claude et des crédits promotionnels de Cursor, même après avoir quitté AI Usage Radar. Le relevé reprend quand le Mac sort de veille ou que vous ouvrez une session. Les relevés gardés restent disponibles pendant les pannes."
        )
      )
      .font(.caption).foregroundStyle(.secondary)
      if item.requiresApproval {
        Text(
          tr(
            "Allow AI Usage Radar to run in the background in System Settings to enable collection.",
            "Autorisez AI Usage Radar à fonctionner en arrière-plan dans les Réglages Système pour activer le relevé."
          )
        )
        .font(.caption).foregroundStyle(.secondary)
        Button(loginItemsButton) { SMAppService.openSystemSettingsLoginItems() }
      }
      if let error = item.errorMessage {
        Text(error).font(.caption).foregroundStyle(.red)
      }
    }
    .onAppear { item.refresh() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in
      item.refresh()
    }
  }
}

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
  @AppStorage("backgroundQuotas") private var enabled = true
  @State private var item = LoginItem(
    readStatus: { QuotaService.service.status },
    register: { try QuotaService.service.register() },
    unregister: { try await QuotaService.service.unregister() })

  var body: some View {
    Section("Background quota history") {
      Toggle(
        "Collect quotas every minute",
        isOn: Binding(
          get: { item.isEnabled },
          set: { value in
            enabled = value
            Task { await item.setEnabled(value) }
          })
      )
      .disabled(item.isUpdating)
      Text(
        "Records live Codex, Claude, and Cursor promotional-credit quotas even after you quit AI Usage Radar. Collection resumes when your Mac wakes or you sign in. Saved readings remain available during outages."
      )
      .font(.caption).foregroundStyle(.secondary)
      if item.requiresApproval {
        Text("Allow AI Usage Radar to run in the background in System Settings to enable collection.")
          .font(.caption).foregroundStyle(.secondary)
        Button("Open Login Items Settings…") { SMAppService.openSystemSettingsLoginItems() }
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

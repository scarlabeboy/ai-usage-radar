import AppKit
import Observation
import ServiceManagement
import SwiftUI

@Observable @MainActor final class LoginItem {
  private let readStatus: () -> SMAppService.Status
  private let register: () throws -> Void
  private let unregister: () async throws -> Void
  private(set) var status: SMAppService.Status
  private(set) var isUpdating = false
  /// What could not be changed, written when it is shown so it follows the language.
  private let failureTitle: () -> String
  /// The system's reason when the last change failed.
  private var failure: String?
  var errorMessage: String? {
    failure.map { failureTitle() + tr(": ", "\u{00A0}: ") + $0 }
  }

  var isEnabled: Bool { status == .enabled || status == .requiresApproval }
  var requiresApproval: Bool { status == .requiresApproval }

  init(
    readStatus: @escaping () -> SMAppService.Status = { SMAppService.mainApp.status },
    register: @escaping () throws -> Void = { try SMAppService.mainApp.register() },
    unregister: @escaping () async throws -> Void = { try await SMAppService.mainApp.unregister() },
    failureTitle: @escaping () -> String = {
      tr("Could not change login behavior", "Impossible de changer l'ouverture à la connexion")
    }
  ) {
    self.readStatus = readStatus
    self.failureTitle = failureTitle
    self.register = register
    self.unregister = unregister
    status = readStatus()
  }

  func refresh() { status = readStatus() }

  func setEnabled(_ enabled: Bool) async {
    guard !isUpdating else { return }
    isUpdating = true
    failure = nil
    defer {
      refresh()
      isUpdating = false
    }
    do {
      if enabled { try register() } else { try await unregister() }
    } catch {
      failure = error.localizedDescription
    }
  }
}

struct LoginItemSettings: View {
  @State private var loginItem = LoginItem()

  var body: some View {
    VStack(spacing: 0) {
      SettingRow(
        tr("Launch at login", "Ouvrir à la connexion"),
        tr(
          "Start AI Usage Radar automatically when you sign in to your Mac. Your menu-bar-only preference is respected.",
          "Démarre AI Usage Radar quand vous ouvrez une session sur votre Mac. Le choix « Barre des menus seulement » est respecté."
        )
      ) {
        SettingSwitch(
          tr("Launch at login", "Ouvrir à la connexion"),
          isOn: Binding(
            get: { loginItem.isEnabled },
            set: { enabled in Task { await loginItem.setEnabled(enabled) } })
        )
        .disabled(loginItem.isUpdating)
      }
      if loginItem.requiresApproval {
        SettingRow(
          tr(
            "Allow AI Usage Radar in System Settings to finish enabling launch at login.",
            "Autorisez AI Usage Radar dans les Réglages Système pour finir d'activer l'ouverture à la connexion."
          )
        ) {
          Button(loginItemsButton) { SMAppService.openSystemSettingsLoginItems() }
        }
      }
      if let error = loginItem.errorMessage { SettingMessage(text: error, error: true) }
    }
    .onAppear { loginItem.refresh() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in
      loginItem.refresh()
    }
  }
}

/// The button that opens the login items of System Settings.
var loginItemsButton: String {
  tr("Open Login Items Settings…", "Ouvrir les réglages des éléments de connexion…")
}

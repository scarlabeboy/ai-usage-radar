import AppKit
import Observation
import SwiftUI

/// The light or dark mode of the app, as the Windows setting: the system's, or always one.
enum AppTheme: String, CaseIterable {
  case system, dark, light

  var label: String {
    switch self {
    case .system: "System"
    case .dark: "Dark"
    case .light: "Light"
    }
  }

  /// The hints of the Windows setting, for macOS.
  var hint: String {
    switch self {
    case .system: "The app follows macOS's light or dark mode."
    case .dark: "The app stays in dark mode."
    case .light: "The app stays in light mode."
    }
  }

  /// nil follows the system.
  var appearance: NSAppearance? {
    switch self {
    case .system: nil
    case .dark: NSAppearance(named: .darkAqua)
    case .light: NSAppearance(named: .aqua)
    }
  }
}

@Observable @MainActor final class AppAppearance {
  static let shared = AppAppearance()
  private let defaults: UserDefaults
  private let applyPolicy: (NSApplication.ActivationPolicy) -> Void
  private let applyTheme: (NSAppearance?) -> Void

  var menuBarOnly: Bool {
    didSet {
      defaults.set(menuBarOnly, forKey: "menuBarOnly")
      apply()
    }
  }

  /// Every window follows it: the dashboard, the menu bar popover and Settings.
  var theme: AppTheme {
    didSet {
      defaults.set(theme.rawValue, forKey: "theme")
      applyTheme(theme.appearance)
    }
  }

  init(
    defaults: UserDefaults = .standard,
    applyPolicy: @escaping (NSApplication.ActivationPolicy) -> Void = {
      NSApplication.shared.setActivationPolicy($0)
    },
    applyTheme: @escaping (NSAppearance?) -> Void = { NSApplication.shared.appearance = $0 }
  ) {
    self.defaults = defaults
    self.applyPolicy = applyPolicy
    self.applyTheme = applyTheme
    menuBarOnly = defaults.bool(forKey: "menuBarOnly")
    theme = defaults.string(forKey: "theme").flatMap(AppTheme.init(rawValue:)) ?? .system
  }

  func apply() {
    applyPolicy(menuBarOnly ? .accessory : .regular)
    applyTheme(theme.appearance)
  }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.applicationIconImage = AppLogo.window
    applyWindowLogo()
    AppAppearance.shared.apply()
    if AppAppearance.shared.menuBarOnly {
      // SwiftUI has finished creating its initial dashboard at this point.
      for window in NSApplication.shared.windows where window.title == "AI Usage Radar" {
        window.orderOut(nil)
      }
    }
  }

  func applicationDidBecomeActive(_ notification: Notification) { applyWindowLogo() }

  private func applyWindowLogo() {
    for window in NSApplication.shared.windows where window.title == "AI Usage Radar" {
      window.representedURL = Bundle.main.bundleURL
      window.standardWindowButton(.documentIconButton)?.image = AppLogo.window
    }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

/// The General tab of the Windows settings: the theme for now; the colours and the language come
/// with their own steps.
struct ThemeSettings: View {
  @Bindable private var appearance = AppAppearance.shared
  var body: some View {
    Section("General") {
      Picker("Theme", selection: $appearance.theme) {
        ForEach(AppTheme.allCases, id: \.self) { Text($0.label).tag($0) }
      }
      Text(appearance.theme.hint).font(.caption).foregroundStyle(.secondary)
    }
  }
}

struct AppearanceSettings: View {
  @Bindable private var appearance = AppAppearance.shared
  var body: some View {
    Group {
      Toggle("Menu bar only", isOn: $appearance.menuBarOnly)
      Text(
        "Hide AI Usage Radar from the Dock and Command-Tab. Open the dashboard and Settings from the menu bar. This choice is remembered when the app restarts."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
  }
}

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

  /// The colour theme, which the views drawing its colours follow at once (`Palette.current`).
  var palette: Palette {
    didSet {
      defaults.set(palette.rawValue, forKey: "palette")
      Palette.current = palette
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
    palette = defaults.string(forKey: "palette").flatMap(Palette.init(rawValue:)) ?? .aquamarine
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

/// The General tab of the Windows settings: the theme and the colours; the language comes with
/// its own step.
struct ThemeSettings: View {
  @Bindable private var appearance = AppAppearance.shared
  var body: some View {
    Section("General") {
      Picker("Theme", selection: $appearance.theme) {
        ForEach(AppTheme.allCases, id: \.self) { Text($0.label).tag($0) }
      }
      Text(appearance.theme.hint).font(.caption).foregroundStyle(.secondary)
      VStack(alignment: .leading, spacing: 8) {
        Text("Colors")
        // Each theme shows its logo, so its colour is seen before it is chosen.
        HStack(spacing: 4) {
          ForEach(Palette.allCases, id: \.self) { palette in
            PaletteChoice(palette: palette, chosen: palette == appearance.palette) {
              appearance.palette = palette
            }
          }
        }
        .frame(maxWidth: .infinity)
        Text("Accent color of the interface, in light and dark mode alike.")
          .font(.caption).foregroundStyle(.secondary)
      }
    }
  }
}

/// A colour theme to choose, as `.palette-choice` on Windows: its logo and its name, outlined in
/// the accent once chosen.
private struct PaletteChoice: View {
  let palette: Palette
  let chosen: Bool
  let action: () -> Void
  @State private var hovered = false
  var body: some View {
    Button(action: action) {
      VStack(spacing: 4) {
        Group {
          if let logo = PaletteLogo.image(palette) {
            Image(nsImage: logo).resizable().interpolation(.high)
          } else {
            RoundedRectangle(cornerRadius: 8).fill(Palette.Tone(palette.colors.accent.dark).color)
          }
        }
        .frame(width: 32, height: 32)
        Text(palette.label).font(.system(size: 11))
          .foregroundStyle(chosen || hovered ? BurnTheme.ink : BurnTheme.muted)
      }
      .frame(width: 70).padding(.vertical, 6)
      .background(
        hovered ? BurnTheme.hover : Color.clear, in: RoundedRectangle(cornerRadius: 10)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 10).strokeBorder(
          chosen ? BurnTheme.radar : Color.clear, lineWidth: 2)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 }
    .accessibilityLabel(palette.label)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}

/// The logo of each colour theme, the Windows app's (`appLogo.ts`, 64 px).
enum PaletteLogo {
  @MainActor private static var cache: [Palette: NSImage] = [:]

  @MainActor static func image(_ palette: Palette) -> NSImage? {
    if let image = cache[palette] { return image }
    let resources =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    let image = resources.url(
      forResource: palette.rawValue, withExtension: "png", subdirectory: "Logos"
    ).flatMap { NSImage(contentsOf: $0) }
    cache[palette] = image
    return image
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

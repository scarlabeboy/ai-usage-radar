import AppKit
import Observation
import SwiftUI

/// The light or dark mode of the app, as the Windows setting: the system's, or always one.
enum AppTheme: String, CaseIterable {
  case system, dark, light

  var label: String {
    switch self {
    case .system: tr("System", "Système")
    case .dark: tr("Dark", "Sombre")
    case .light: tr("Light", "Clair")
    }
  }

  /// The hints of the Windows setting, for macOS.
  var hint: String {
    switch self {
    case .system:
      tr(
        "The app follows macOS's light or dark mode.",
        "L'application suit le mode clair ou sombre de macOS.")
    case .dark: tr("The app stays in dark mode.", "L'application reste en mode sombre.")
    case .light: tr("The app stays in light mode.", "L'application reste en mode clair.")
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
  private let applyLogo: () -> Void
  private let applyLanguage: (Lang) -> Void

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
      applyLogo()
    }
  }

  /// The interface language: macOS's until one is chosen, then the chosen one. The views
  /// writing text or numbers follow it at once (`Lang.current`).
  var language: Lang {
    didSet {
      defaults.set(language.rawValue, forKey: "language")
      applyLanguage(language)
      preferLanguage()
    }
  }

  /// A language chosen here is also the app's own preferred language: Sparkle picks the update
  /// notes in it, and macOS writes its menus in it from the next launch. Until one is chosen,
  /// nothing is written, so a language set for the app in System Settings stays.
  private func preferLanguage() {
    guard defaults.string(forKey: "language").flatMap(Lang.init(rawValue:)) != nil else { return }
    defaults.set([language.rawValue], forKey: "AppleLanguages")
  }

  init(
    defaults: UserDefaults = .standard,
    applyPolicy: @escaping (NSApplication.ActivationPolicy) -> Void = {
      NSApplication.shared.setActivationPolicy($0)
    },
    applyTheme: @escaping (NSAppearance?) -> Void = { NSApplication.shared.appearance = $0 },
    applyLogo: @escaping () -> Void = { AppLogo.apply() },
    applyLanguage: @escaping (Lang) -> Void = { Lang.current = $0 },
    systemLanguage: Lang = Lang.system()
  ) {
    self.defaults = defaults
    self.applyPolicy = applyPolicy
    self.applyTheme = applyTheme
    self.applyLogo = applyLogo
    self.applyLanguage = applyLanguage
    menuBarOnly = defaults.bool(forKey: "menuBarOnly")
    theme = defaults.string(forKey: "theme").flatMap(AppTheme.init(rawValue:)) ?? .system
    palette = defaults.string(forKey: "palette").flatMap(Palette.init(rawValue:)) ?? .aquamarine
    language = defaults.string(forKey: "language").flatMap(Lang.init(rawValue:)) ?? systemLanguage
  }

  /// The Dock's tile, back when menu-bar-only mode ends, takes the colour theme's logo again.
  func apply() {
    applyPolicy(menuBarOnly ? .accessory : .regular)
    applyTheme(theme.appearance)
    applyLogo()
    applyLanguage(language)
    preferLanguage()
  }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    AppAppearance.shared.apply()
    if AppAppearance.shared.menuBarOnly {
      // SwiftUI has finished creating its initial dashboard at this point.
      for window in NSApplication.shared.windows where window.title == "AI Usage Radar" {
        window.orderOut(nil)
      }
    }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

/// The General tab of the Windows settings: the language, the theme and the colours.
struct ThemeSettings: View {
  @Bindable private var appearance = AppAppearance.shared
  var body: some View {
    SettingsCard(id: "general", title: tr("Appearance", "Apparence"), icon: .symbol("gearshape")) {
      SettingRow(
        tr("Language", "Langue"),
        tr(
          "Language of the interface, amounts and dates.",
          "Langue de l'interface, des montants et des dates.")
      ) {
        Picker(tr("Language", "Langue"), selection: $appearance.language) {
          ForEach(Lang.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .labelsHidden().fixedSize()
      }
      SettingRow(tr("Theme", "Thème"), appearance.theme.hint) {
        Picker(tr("Theme", "Thème"), selection: $appearance.theme) {
          ForEach(AppTheme.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .labelsHidden().fixedSize()
      }
      // The choices below their name: beside it, the six would leave the text no room.
      SettingRow(
        tr("Colors", "Couleurs"),
        tr(
          "Accent color of the interface, in light and dark mode alike.",
          "Couleur d'accent de l'interface, en mode clair comme en sombre.")
      ) { EmptyView() }
      // Each theme shows its logo, so its colour is seen before it is chosen.
      HStack(spacing: 4) {
        ForEach(Palette.allCases, id: \.self) { palette in
          PaletteChoice(palette: palette, chosen: palette == appearance.palette) {
            appearance.palette = palette
          }
        }
      }
      .frame(maxWidth: .infinity)
      .padding(.bottom, 10)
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
        // One line: "Aigue-marine" is a little wider than the others.
        Text(palette.label).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.8)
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
    SettingRow(
      tr("Menu bar only", "Barre des menus seulement"),
      tr(
        "Hide AI Usage Radar from the Dock and Command-Tab. Open the dashboard and Settings from the menu bar. This choice is remembered when the app restarts.",
        "Masque AI Usage Radar du Dock et de Commande-Tab. Le tableau de bord et les Réglages s'ouvrent depuis la barre des menus. Ce choix est gardé au redémarrage de l'app."
      )
    ) {
      SettingSwitch(
        tr("Menu bar only", "Barre des menus seulement"), isOn: $appearance.menuBarOnly)
    }
  }
}

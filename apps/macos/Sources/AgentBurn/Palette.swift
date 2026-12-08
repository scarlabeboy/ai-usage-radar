import AppKit
import SwiftUI

/// The colour themes of the Windows app (`data-palette` in apps/windows/src/styles.css), named
/// after gems. Aquamarine, the radar icon's teal and blue, is the default.
enum Palette: String, CaseIterable {
  case aquamarine, amber, emerald, amethyst, ruby, graphite

  /// Its name, as `palettes` in the Windows texts.
  var label: String {
    switch self {
    case .aquamarine: tr("Aquamarine", "Aigue-marine")
    case .amber: tr("Amber", "Ambre")
    case .emerald: tr("Emerald", "Émeraude")
    case .amethyst: tr("Amethyst", "Améthyste")
    case .ruby: tr("Ruby", "Rubis")
    case .graphite: "Graphite"
    }
  }

  /// A colour in dark mode, then in light mode, as `0xRRGGBB`.
  struct Tone {
    let dark: Int
    let light: Int
    init(_ dark: Int, _ light: Int? = nil) {
      self.dark = dark
      self.light = light ?? dark
    }
  }

  /// The variables a palette sets on Windows.
  struct Colors {
    /// `--accent`: controls, the chosen device or environment, the reading dot.
    let accent: Tone
    /// `--title-accent`: the card title icons that follow the theme.
    let titleAccent: Tone
    /// `--pricing-tone`: the pricing badges of the models.
    let pricingTone: Tone
    /// `--chart-1` and `--chart-4`: the first and the contrasting series of a chart.
    let chart1: Tone
    let chart4: Tone
    /// `--nav-selected`: the page chosen in the side bar.
    let navSelected: Tone
    /// `--on-accent`: text on the accent.
    let onAccent: Tone
    /// `--overview-from` and `--overview-to`: the Overview badge, in both modes.
    let overviewFrom: Int
    let overviewTo: Int
  }

  var colors: Colors {
    switch self {
    case .aquamarine:
      Colors(
        accent: Tone(0x1fb0c0, 0x0a7f8d), titleAccent: Tone(0x3fc6d4, 0x0a8a99),
        pricingTone: Tone(0x3fc6d4, 0x0a8a99), chart1: Tone(0x22b8c8, 0x0f9aaa),
        chart4: Tone(0xff8a3d), navSelected: Tone(0x2f6dde), onAccent: Tone(0xffffff),
        overviewFrom: 0x2ad0d8, overviewTo: 0x2563eb)
    // The original orange: the values of `:root` on Windows.
    case .amber:
      Colors(
        accent: Tone(0xff7a2f, 0xe8641c), titleAccent: Tone(0xff8a3d),
        pricingTone: Tone(0xff8a3d, 0xe8641c), chart1: Tone(0xff8a3d),
        chart4: Tone(0x2ec4b6), navSelected: Tone(0xb5470f), onAccent: Tone(0xffffff),
        overviewFrom: 0xff9a3d, overviewTo: 0xe8457c)
    case .emerald:
      Colors(
        accent: Tone(0x10b981, 0x047857), titleAccent: Tone(0x34d399, 0x047857),
        pricingTone: Tone(0x34d399, 0x047857), chart1: Tone(0x2fcf98, 0x0f9f70),
        chart4: Tone(0xff8a3d), navSelected: Tone(0x0f766e), onAccent: Tone(0xffffff),
        overviewFrom: 0x34d399, overviewTo: 0x0f766e)
    case .amethyst:
      Colors(
        accent: Tone(0x8b5cf6, 0x6d28d9), titleAccent: Tone(0xa78bfa, 0x6d28d9),
        pricingTone: Tone(0xa78bfa, 0x6d28d9), chart1: Tone(0xa78bfa, 0x7c4ee6),
        chart4: Tone(0xff8a3d), navSelected: Tone(0x5b3fd1), onAccent: Tone(0xffffff),
        overviewFrom: 0xb794f6, overviewTo: 0x5b3fd1)
    case .ruby:
      Colors(
        accent: Tone(0xd6285f, 0xbe123c), titleAccent: Tone(0xf0708f, 0xbe123c),
        pricingTone: Tone(0xf0708f, 0xbe123c), chart1: Tone(0xf0708f, 0xd6285f),
        chart4: Tone(0xff8a3d), navSelected: Tone(0x8f1239, 0x9f1239), onAccent: Tone(0xffffff),
        overviewFrom: 0xf0708f, overviewTo: 0x8f1239)
    // A light grey accent in dark mode: dark text on it.
    case .graphite:
      Colors(
        accent: Tone(0xd4d4d8, 0x3f3f46), titleAccent: Tone(0xc4c4cc, 0x3f3f46),
        pricingTone: Tone(0xc4c4cc, 0x3f3f46), chart1: Tone(0xc4c4cc, 0x52525b),
        chart4: Tone(0xff8a3d), navSelected: Tone(0x52525b, 0x18181b),
        onAccent: Tone(0x19191b, 0xffffff), overviewFrom: 0xa1a1aa, overviewTo: 0x3f3f46)
    }
  }

  /// The palette chosen in Settings, read by `BurnTheme` while views are drawn. Observed: a view
  /// that drew one of its colours is drawn again when it changes, and keeps its state. Set by
  /// `AppAppearance` on the main thread only.
  static var current: Palette {
    get { PaletteState.shared.palette }
    set { PaletteState.shared.palette = newValue }
  }
}

@Observable final class PaletteState: @unchecked Sendable {
  static let shared = PaletteState()
  var palette =
    UserDefaults.standard.string(forKey: "palette").flatMap(Palette.init(rawValue:)) ?? .aquamarine
}

extension Palette.Tone {
  /// The colour of the current light or dark mode.
  var color: Color { Color(nsColor: nsColor) }

  /// The same, for AppKit.
  var nsColor: NSColor {
    let dark = AgentBurn.nsColor(dark)
    let light = AgentBurn.nsColor(light)
    return NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    }
  }
}

func nsColor(_ hex: Int) -> NSColor {
  NSColor(
    red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
    blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

import Foundation
import Observation
import SwiftUI

/// The interface language, as on Windows (`apps/windows/src/i18n/index.ts`): French or English.
/// Amounts, dates and percentages are written its way.
enum Lang: String, CaseIterable {
  case fr, en

  /// Each language is named in itself, whatever the interface language.
  var label: String {
    switch self {
    case .fr: "Français"
    case .en: "English"
    }
  }

  var locale: Locale { Locale(identifier: self == .fr ? "fr_FR" : "en_US") }

  /// macOS's own language, or the one System Settings sets for the app, used until a language is
  /// chosen in Settings.
  static func system(_ preferred: [String] = Locale.preferredLanguages) -> Lang {
    preferred.first?.lowercased().hasPrefix("fr") == true ? .fr : .en
  }

  /// The language chosen in Settings, read while views are drawn. Observed: a view that wrote
  /// text in it is drawn again when it changes, and keeps its state. English until the app sets
  /// it at launch (`AppAppearance.apply`), so tests read English whatever the Mac's language.
  /// Set on the main thread only.
  static var current: Lang {
    get { LangState.shared.lang }
    set { LangState.shared.lang = newValue }
  }
}

@Observable final class LangState: @unchecked Sendable {
  static let shared = LangState()
  var lang = Lang.en
}

/// A text in the chosen language, given in English then in French, as `t()` on Windows. Read
/// while a view is drawn, it is written again when the language changes.
func tr(_ en: String, _ fr: String) -> String { Lang.current == .fr ? fr : en }

/// A percentage written the language's way: "40 %" in French, "40%" in English. The French
/// space is a no-break one, so the sign never goes to the next line alone.
func percentText(_ number: String, _ lang: Lang = .current) -> String {
  lang == .fr ? number + "\u{00A0}%" : number + "%"
}

extension FormatStyle where Self == FloatingPointFormatStyle<Double> {
  /// `.number` in the chosen language: "4,5" in French, "4.5" in English.
  static var appNumber: Self { Self(locale: Lang.current.locale) }
}

extension FormatStyle where Self == IntegerFormatStyle<Int> {
  /// `.number` in the chosen language: "1 234" in French, "1,234" in English.
  static var appNumber: Self { Self(locale: Lang.current.locale) }
}

extension FormatStyle where Self == FloatingPointFormatStyle<Double>.Percent {
  /// `.percent` in the chosen language.
  static var appPercent: Self { Self(locale: Lang.current.locale) }
}

extension FormatStyle where Self == Date.FormatStyle {
  /// `.dateTime` in the chosen language: "8 déc." in French, "Dec 8" in English.
  static var appDateTime: Self { Date.FormatStyle(locale: Lang.current.locale) }

  /// `date.formatted(date:time:)` in the chosen language.
  static func app(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> Self {
    Date.FormatStyle(date: date, time: time, locale: Lang.current.locale)
  }
}

/// The chosen language for what SwiftUI writes itself: chart axes, `Text(date, style:)`.
private struct AppLocale: ViewModifier {
  func body(content: Content) -> some View {
    content.environment(\.locale, Lang.current.locale)
  }
}

extension View {
  func appLocale() -> some View { modifier(AppLocale()) }
}

/// An error message in the chosen language. Messages of the system or the CLI that the app does
/// not know stay as they are.
func errorText(_ message: String, _ lang: Lang = .current) -> String {
  guard lang == .fr else { return message }
  if let known = AppMessage(rawValue: message) { return known.french }
  // The app's own exit message only: a number between its two fixed parts.
  if message.hasPrefix(cliExitPrefix), message.hasSuffix(cliExitSuffix),
    let code = Int32(message.dropFirst(cliExitPrefix.count).dropLast(cliExitSuffix.count))
  {
    return
      "AI Usage Radar s'est arrêté avec le code \(code). Vérifiez la configuration du CLI et la connexion des harness, puis réessayez."
  }
  return message
}

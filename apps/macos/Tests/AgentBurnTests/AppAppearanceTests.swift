import AppKit
import Testing

@testable import AgentBurn

@Test @MainActor func menuBarOnlyPersistsAndRestoresDockVisibility() throws {
  let suite = "AgentBurn.appearance.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  var policies: [NSApplication.ActivationPolicy] = []
  var logos = 0
  let appearance = AppAppearance(
    defaults: defaults, applyPolicy: { policies.append($0) }, applyTheme: { _ in },
    applyLogo: { logos += 1 }, applyLanguage: { _ in })
  appearance.apply()
  #expect(policies == [.regular])
  appearance.menuBarOnly = true
  #expect(policies.last == .accessory)
  appearance.menuBarOnly = false
  // The Dock's tile comes back with the colour theme's logo.
  #expect(logos == 3)
  appearance.menuBarOnly = true
  let reopened = AppAppearance(
    defaults: defaults, applyPolicy: { policies.append($0) }, applyLanguage: { _ in })
  #expect(reopened.menuBarOnly)
  reopened.apply()
  #expect(policies.last == .accessory)
  reopened.menuBarOnly = false
  #expect(policies.last == .regular)
  #expect(!AppAppearance(defaults: defaults, applyPolicy: { _ in }).menuBarOnly)
}

/// The theme of the Windows General tab: the system's by default, remembered, applied to the app.
@Test @MainActor func theThemeIsRememberedAndApplied() throws {
  let suite = "AgentBurn.theme.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  var applied: [NSAppearance.Name?] = []
  let appearance = AppAppearance(
    defaults: defaults, applyPolicy: { _ in }, applyTheme: { applied.append($0?.name) },
    applyLanguage: { _ in })
  #expect(appearance.theme == .system)
  appearance.apply()
  #expect(applied == [nil])
  appearance.theme = .dark
  #expect(applied.last == .darkAqua)
  let reopened = AppAppearance(
    defaults: defaults, applyPolicy: { _ in }, applyTheme: { applied.append($0?.name) },
    applyLanguage: { _ in })
  #expect(reopened.theme == .dark)
  reopened.theme = .light
  #expect(applied.last == .aqua)
  defaults.set("purple", forKey: "theme")
  let unknown = quietAppearance(defaults)
  #expect(unknown.theme == .system)
}

/// The colour theme: Aquamarine by default, remembered, and the one the colours are read from.
@Test @MainActor func theColourThemeIsRememberedAndDrawn() throws {
  let suite = "AgentBurn.palette.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  let before = Palette.current
  defer {
    defaults.removePersistentDomain(forName: suite)
    Palette.current = before
  }
  var logos = 0
  let appearance = AppAppearance(
    defaults: defaults, applyPolicy: { _ in }, applyTheme: { _ in }, applyLogo: { logos += 1 },
    applyLanguage: { _ in })
  #expect(appearance.palette == .aquamarine)
  appearance.palette = .ruby
  #expect(Palette.current == .ruby)
  // The Dock and the title bar take the new logo.
  #expect(logos == 1)
  let reopened = quietAppearance(defaults)
  #expect(reopened.palette == .ruby)
  defaults.set("pink", forKey: "palette")
  let unknown = quietAppearance(defaults)
  #expect(unknown.palette == .aquamarine)
}

/// An appearance that changes nothing in the running app.
@MainActor private func quietAppearance(
  _ defaults: UserDefaults, system: Lang = .en, languages: ((Lang) -> Void)? = nil
) -> AppAppearance {
  AppAppearance(
    defaults: defaults, applyPolicy: { _ in }, applyTheme: { _ in }, applyLogo: {},
    applyLanguage: languages ?? { _ in }, systemLanguage: system)
}

/// The language of the Windows General tab: macOS's until one is chosen, then remembered.
@Test @MainActor func theLanguageFollowsMacOSUntilChosen() throws {
  #expect(Lang.system(["fr-FR", "en-US"]) == .fr)
  #expect(Lang.system(["fr"]) == .fr)
  #expect(Lang.system(["en-GB", "fr-FR"]) == .en)
  #expect(Lang.system(["de-DE"]) == .en)
  #expect(Lang.system([]) == .en)
  let suite = "AgentBurn.language.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  var applied: [Lang] = []
  let appearance = quietAppearance(defaults, system: .fr) { applied.append($0) }
  #expect(appearance.language == .fr)
  appearance.apply()
  #expect(applied == [.fr])
  // The app's own preferred language (update notes, macOS's menus): untouched until one is chosen,
  // so a language set for the app in System Settings stays.
  let own = { defaults.persistentDomain(forName: suite)?["AppleLanguages"] as? [String] }
  #expect(own() == nil)
  defaults.set(["de"], forKey: "AppleLanguages")
  appearance.apply()
  #expect(own() == ["de"])
  appearance.language = .en
  #expect(applied.last == .en)
  #expect(own() == ["en"])
  // Chosen once, it no longer follows macOS.
  #expect(quietAppearance(defaults, system: .fr).language == .en)
  defaults.set("de", forKey: "language")
  #expect(quietAppearance(defaults, system: .fr).language == .fr)
}

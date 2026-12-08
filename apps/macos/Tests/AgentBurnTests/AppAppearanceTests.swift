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
    applyLogo: { logos += 1 })
  appearance.apply()
  #expect(policies == [.regular])
  appearance.menuBarOnly = true
  #expect(policies.last == .accessory)
  appearance.menuBarOnly = false
  // The Dock's tile comes back with the colour theme's logo.
  #expect(logos == 3)
  appearance.menuBarOnly = true
  let reopened = AppAppearance(defaults: defaults) { policies.append($0) }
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
  let appearance = AppAppearance(defaults: defaults, applyPolicy: { _ in }) {
    applied.append($0?.name)
  }
  #expect(appearance.theme == .system)
  appearance.apply()
  #expect(applied == [nil])
  appearance.theme = .dark
  #expect(applied.last == .darkAqua)
  let reopened = AppAppearance(defaults: defaults, applyPolicy: { _ in }) {
    applied.append($0?.name)
  }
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
    defaults: defaults, applyPolicy: { _ in }, applyTheme: { _ in }, applyLogo: { logos += 1 })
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
@MainActor private func quietAppearance(_ defaults: UserDefaults) -> AppAppearance {
  AppAppearance(defaults: defaults, applyPolicy: { _ in }, applyTheme: { _ in }, applyLogo: {})
}

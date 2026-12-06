import AppKit
import Testing

@testable import AgentBurn

@Test @MainActor func applicationLogoKeepsFullResolutionAndColorOutsideAppBundle() throws {
  let image = AppLogo.window
  #expect(!image.isTemplate)
  #expect(image.size.width >= 512)
  let data = try #require(image.tiffRepresentation)
  let bitmap = try #require(NSBitmapImageRep(data: data))
  let center = try #require(
    bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
  // The radar's centre is cyan: colour kept, not a grey template.
  #expect(center.blueComponent > center.redComponent * 1.5)
  #expect(center.greenComponent > center.redComponent * 1.5)
}

@Test @MainActor func menuBarKeepsOfficialLogoColorWithoutResizingApplicationLogo() {
  #expect(!AppLogo.menuBar.isTemplate)
  #expect(AppLogo.menuBar.size == NSSize(width: 18, height: 18))
  #expect(AppLogo.menuBar !== AppLogo.window)
  #expect(AppLogo.window.size.width >= 512)
}

@Test @MainActor func overviewBadgeIsTheWindowsOne() throws {
  // The SVG of the Windows app's OverviewIcon, read by AppKit.
  let image = try #require(OverviewIcon.image)
  #expect(image.size == NSSize(width: 24, height: 24))
}

@Test @MainActor func cardBadgesUseTheWindowsGlyphsAndHermesItsOwnLogo() {
  // The robot of the Windows app replaces Agent Burn's flame, tinted like an SF Symbol.
  let bot = TitleGlyphs.images["bot"]
  #expect(bot?.isTemplate == true)
  // Every card pictogram of the Windows app that the Mac uses.
  for name in [
    "spend", "tokens", "rate", "models", "chart", "breakdown", "subscription", "alert", "clock",
  ] {
    #expect(TitleGlyphs.images[name]?.isTemplate == true, "\(name)")
  }
  #expect(BrandImages.images["hermes"] != nil)
}

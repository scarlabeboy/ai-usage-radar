import AppKit
import Testing

@testable import AgentBurn

@Test @MainActor func applicationLogoKeepsFullResolutionAndColorOutsideAppBundle() throws {
  let image = AppLogo.window(.aquamarine)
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
  for palette in Palette.allCases {
    #expect(!AppLogo.menuBar(palette).isTemplate)
    #expect(AppLogo.menuBar(palette).size == NSSize(width: 18, height: 18))
    #expect(AppLogo.menuBar(palette) !== AppLogo.window(palette))
    #expect(AppLogo.window(palette).size.width >= 512, "\(palette)")
  }
}

/// The logo takes the colour theme's colour, as on Windows: Ruby's radar is red, not cyan.
@Test @MainActor func theLogoFollowsTheColourTheme() throws {
  // Each themed logo is found, rather than the Aquamarine icon standing in for a missing one.
  #expect(AppLogo.themedURL(.aquamarine) == nil)
  for palette in Palette.allCases where palette != .aquamarine {
    let url = try #require(AppLogo.themedURL(palette), "\(palette)")
    #expect(NSImage(contentsOf: url) != nil, "\(palette)")
    #expect(AppLogo.window(palette) !== AppLogo.window(.aquamarine), "\(palette)")
  }
  let data = try #require(AppLogo.window(.ruby).tiffRepresentation)
  let bitmap = try #require(NSBitmapImageRep(data: data))
  let center = try #require(
    bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
  #expect(center.redComponent > center.greenComponent * 1.5)
  #expect(center.redComponent > center.blueComponent)
}

@Test @MainActor func overviewBadgeIsTheWindowsOne() throws {
  // The SVG of the Windows app's OverviewIcon, read by AppKit, in each theme's gradient.
  for palette in Palette.allCases {
    let image = try #require(OverviewIcon.image(palette), "\(palette)")
    #expect(image.size == NSSize(width: 24, height: 24))
  }
  #expect(hexText(0x2563eb) == "#2563eb")
  #expect(hexText(0x0a7f8d) == "#0a7f8d")
  // Ruby's gradient replaces Aquamarine's, which stays for Aquamarine.
  let svg = ##"<stop stop-color="#2ad0d8"/><stop stop-color="#2563eb"/>"##
  #expect(
    overviewBadgeSVG(svg, palette: .ruby)
      == ##"<stop stop-color="#f0708f"/><stop stop-color="#8f1239"/>"##)
  #expect(overviewBadgeSVG(svg, palette: .aquamarine) == svg)
}

/// The six colour themes of the Windows app, each with its logo to choose it by.
@Test @MainActor func everyColourThemeHasItsWindowsLogoAndColours() {
  #expect(Palette.allCases.map(\.rawValue) == [
    "aquamarine", "amber", "emerald", "amethyst", "ruby", "graphite",
  ])
  for palette in Palette.allCases {
    #expect(PaletteLogo.image(palette) != nil, "\(palette)")
  }
  // Aquamarine, the default, is the radar icon's teal (`styles.css`).
  #expect(Palette.aquamarine.colors.accent.dark == 0x1fb0c0)
  #expect(Palette.aquamarine.colors.accent.light == 0x0a7f8d)
  // Beside Amber's orange, the contrasting series is teal; orange everywhere else.
  #expect(Palette.amber.colors.chart4.dark == 0x2ec4b6)
  #expect(Palette.ruby.colors.chart4.dark == 0xff8a3d)
  // Graphite's light grey accent takes dark text in dark mode.
  #expect(Palette.graphite.colors.onAccent.dark == 0x19191b)
  #expect(Palette.graphite.colors.onAccent.light == 0xffffff)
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

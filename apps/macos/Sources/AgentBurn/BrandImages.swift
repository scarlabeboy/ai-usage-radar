import AppKit
import SwiftUI

/// The app's logo in the colour theme's colour, as on Windows (`appLogo.ts`, `set_app_logo`):
/// in the Dock while the app runs, the menu bar, the popover and About. Mac windows show no app
/// icon in their title bar: the page's logo is in the toolbar.
/// Aquamarine is the app's own icon; the others are the Windows logos placed in the same macOS
/// icon template (`Resources/Logos/<palette>-icon.png`, 512 px). The Finder and Launchpad keep
/// the app's Aquamarine icon, as the exe keeps its blue one on Windows: changing it would write
/// into the app and break its signature.
@MainActor enum AppLogo {
  private static var windows: [Palette: NSImage] = [:]
  private static var menuBars: [Palette: NSImage] = [:]

  static func window(_ palette: Palette = Palette.current) -> NSImage {
    if let image = windows[palette] { return image }
    let resources =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    let image =
      themedURL(palette).flatMap { NSImage(contentsOf: $0) }
      ?? NSImage(contentsOf: resources.url(forResource: "AppIcon", withExtension: "icns")!)!
    image.isTemplate = false
    windows[palette] = image
    return image
  }

  static func menuBar(_ palette: Palette = Palette.current) -> NSImage {
    if let image = menuBars[palette] { return image }
    let image = window(palette).copy() as! NSImage
    image.size = NSSize(width: 18, height: 18)
    menuBars[palette] = image
    return image
  }

  /// The Dock's icon while the app runs, which SwiftUI does not draw.
  static func apply() { NSApplication.shared.applicationIconImage = window() }

  /// The themed logo's file, nil for Aquamarine, which is the app's own icon.
  static func themedURL(_ palette: Palette) -> URL? {
    guard palette != .aquamarine else { return nil }
    let resources =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    return resources.url(
      forResource: palette.rawValue + "-icon", withExtension: "png", subdirectory: "Logos")
  }
}

/// The Overview badge of the Windows app (`OverviewIcon` in apps/windows/src/views.tsx), in the
/// gradient of the colour theme (`--overview-from`, `--overview-to`), so both apps mark the
/// overview the same way.
struct OverviewIcon: View {
  var size: CGFloat = 20
  @MainActor private static var images: [Palette: NSImage] = [:]

  /// The SVG drawn with Aquamarine's colours, which the palette's replace.
  @MainActor static func image(_ palette: Palette) -> NSImage? {
    if let image = images[palette] { return image }
    let resources =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    guard
      let url = resources.url(forResource: "Overview", withExtension: "svg"),
      let svg = try? String(contentsOf: url, encoding: .utf8)
    else { return nil }
    let image = NSImage(data: Data(overviewBadgeSVG(svg, palette: palette).utf8))
    images[palette] = image
    return image
  }

  var body: some View {
    Group {
      if let image = Self.image(Palette.current) {
        Image(nsImage: image).resizable().interpolation(.high)
      } else {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(BurnTheme.radar)
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// Line glyphs of the Windows app (`GLYPHS` in apps/windows/src/TitleIcons.tsx), as template
/// images, so both apps draw the same pictograms: every SVG of Resources/Glyphs, by file name. A
/// badge falls back to an SF Symbol for any other name.
@MainActor enum TitleGlyphs {
  static let images: [String: NSImage] = {
    let bundle =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    let urls = bundle.urls(forResourcesWithExtension: "svg", subdirectory: "Glyphs") ?? []
    return Dictionary(
      uniqueKeysWithValues: urls.compactMap { url in
        guard let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        return (url.deletingPathExtension().lastPathComponent, image)
      })
  }()
}

@MainActor enum BrandImages {
  // Cursor, Claude and ChatGPT: icons exported from their installed macOS apps.
  // Other icons: first-party favicons from opencode.ai, openclaw.ai, factory.ai,
  // pi.dev, gemini.google.com (gstatic), kimi.com, ampcode.com, qwen.ai (alicdn) and
  // hermes-agent.nousresearch.com (web-assets.nousresearch.com).
  static let images: [String: NSImage] = {
    let bundle =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    return Dictionary(
      uniqueKeysWithValues: [
        "cursor", "claude", "codex", "opencode", "openclaw", "droid", "pi", "gemini", "kimi", "amp",
        "qwen", "hermes",
      ].compactMap { name in
        guard let url = bundle.url(forResource: name, withExtension: "png", subdirectory: "Brands"),
          let image = NSImage(contentsOf: url)
        else { return nil }
        image.isTemplate = false
        return (name, image)
      })
  }()
}

/// The Overview badge's SVG, drawn with Aquamarine's gradient, in the palette's.
func overviewBadgeSVG(_ svg: String, palette: Palette) -> String {
  svg.replacingOccurrences(of: "#2ad0d8", with: hexText(palette.colors.overviewFrom))
    .replacingOccurrences(of: "#2563eb", with: hexText(palette.colors.overviewTo))
}

/// "#2ad0d8" for 0x2ad0d8.
func hexText(_ hex: Int) -> String { "#" + String(format: "%06x", hex) }

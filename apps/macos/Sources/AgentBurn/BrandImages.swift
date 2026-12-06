import AppKit
import SwiftUI

@MainActor enum AppLogo {
  static let menuBar: NSImage = {
    let image = window.copy() as! NSImage
    image.size = NSSize(width: 18, height: 18)
    return image
  }()

  static let window: NSImage = {
    let resources =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    let image = NSImage(
      contentsOf: resources.url(forResource: "AppIcon", withExtension: "icns")!)!
    image.isTemplate = false
    return image
  }()
}

/// The Overview badge of the Windows app (`OverviewIcon` in apps/windows/src/views.tsx), in its
/// Aquamarine colours, so both apps mark the overview the same way.
struct OverviewIcon: View {
  var size: CGFloat = 20
  @MainActor static let image: NSImage? = {
    let resources =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    return resources.url(forResource: "Overview", withExtension: "svg")
      .flatMap { NSImage(contentsOf: $0) }
  }()

  var body: some View {
    Group {
      if let image = Self.image {
        Image(nsImage: image).resizable().interpolation(.high)
      } else {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(BurnTheme.radar)
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

@MainActor enum BrandImages {
  // Cursor, Claude and ChatGPT: icons exported from their installed macOS apps.
  // Other icons: first-party favicons from opencode.ai, openclaw.ai, factory.ai,
  // pi.dev, gemini.google.com (gstatic), kimi.com, ampcode.com and qwen.ai (alicdn).
  static let images: [String: NSImage] = {
    let bundle =
      Bundle.main.url(forResource: "AgentBurn_AgentBurn", withExtension: "bundle")
      .flatMap { Bundle(url: $0) } ?? Bundle.module
    return Dictionary(
      uniqueKeysWithValues: [
        "cursor", "claude", "codex", "opencode", "openclaw", "droid", "pi", "gemini", "kimi", "amp",
        "qwen",
      ].compactMap { name in
        guard let url = bundle.url(forResource: name, withExtension: "png", subdirectory: "Brands"),
          let image = NSImage(contentsOf: url)
        else { return nil }
        image.isTemplate = false
        return (name, image)
      })
  }()
}

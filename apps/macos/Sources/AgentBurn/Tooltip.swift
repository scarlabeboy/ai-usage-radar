import AppKit
import SwiftUI

enum TipSide: Equatable, Sendable { case top, left, right, bottom }

/// Where a tooltip goes, by the Windows app's rule (`tooltipPlacement.ts`), in top-left
/// coordinates: above first, then left, right and below. The first side that fits wins;
/// otherwise the roomiest side, kept inside the margin even if it covers the trigger.
func tooltipPlacement(trigger: CGRect, tooltip: CGSize, viewport: CGSize)
  -> (origin: CGPoint, side: TipSide)
{
  let margin: CGFloat = 8
  func clamp(_ value: CGFloat, _ size: CGFloat, _ extent: CGFloat) -> CGFloat {
    max(margin, min(value, extent - margin - size))
  }
  let centerX = clamp((trigger.minX + trigger.maxX - tooltip.width) / 2, tooltip.width, viewport.width)
  let centerY = clamp((trigger.minY + trigger.maxY - tooltip.height) / 2, tooltip.height, viewport.height)
  let candidates: [(side: TipSide, origin: CGPoint, space: CGFloat)] = [
    (.top, CGPoint(x: centerX, y: trigger.minY - 8 - tooltip.height), trigger.minY - 8 - margin),
    (.left, CGPoint(x: trigger.minX - 8 - tooltip.width, y: centerY), trigger.minX - 8 - margin),
    (.right, CGPoint(x: trigger.maxX + 8, y: centerY), viewport.width - margin - trigger.maxX - 8),
    // Leaves room for the pointer below the trigger.
    (.bottom, CGPoint(x: centerX, y: trigger.maxY + 28), viewport.height - margin - trigger.maxY - 28),
  ]
  if let fitting = candidates.first(where: {
    $0.origin.x >= margin && $0.origin.y >= margin
      && $0.origin.x + tooltip.width <= viewport.width - margin
      && $0.origin.y + tooltip.height <= viewport.height - margin
  }) {
    return (fitting.origin, fitting.side)
  }
  // Keep the first side on ties.
  let best = candidates.dropFirst().reduce(candidates[0]) { $1.space > $0.space ? $1 : $0 }
  let origin = CGPoint(
    x: clamp(best.origin.x, tooltip.width, viewport.width),
    y: clamp(best.origin.y, tooltip.height, viewport.height))
  return (origin, best.side)
}

/// The app's tooltip, as on Windows: a rounded bubble 400 ms after the pointer enters. It lives in
/// a floating panel that never takes focus or clicks, so a click reaches the control at once.
struct BurnTip: ViewModifier {
  let text: String
  @State private var anchor = TipAnchor()
  @State private var delay: Task<Void, Never>?

  func body(content: Content) -> some View {
    content
      .background(TipAnchorView(anchor: anchor))
      .onHover { inside in
        delay?.cancel()
        guard inside, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          return TipPanel.shared.hide(owner: anchor)
        }
        // A click, scroll, key or app switch during the wait cancels the bubble, as on Windows.
        let ticket = TipPanel.shared.dismissals
        delay = Task {
          try? await Task.sleep(for: .milliseconds(400))
          guard !Task.isCancelled, TipPanel.shared.dismissals == ticket, let view = anchor.view
          else { return }
          TipPanel.shared.show(text, around: view, owner: anchor)
        }
      }
      .onDisappear {
        delay?.cancel()
        TipPanel.shared.hide(owner: anchor)
      }
  }
}

extension View {
  func burnTip(_ text: String) -> some View { modifier(BurnTip(text: text)) }
}

@MainActor private final class TipAnchor {
  weak var view: NSView?
}

private struct TipAnchorView: NSViewRepresentable {
  let anchor: TipAnchor
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    anchor.view = view
    return view
  }
  func updateNSView(_ nsView: NSView, context: Context) { anchor.view = nsView }
}

private struct TipBubble: View {
  let text: String
  var body: some View {
    Text(text)
      .font(.system(size: 12))
      .lineSpacing(2)
      .padding(.horizontal, 9).padding(.vertical, 6)
      .background(BurnTheme.background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .strokeBorder(BurnTheme.cardStroke, lineWidth: 1))
  }
}

@MainActor private final class TipPanel {
  static let shared = TipPanel()
  private let panel: NSPanel
  private let host = NSHostingController(rootView: TipBubble(text: ""))
  private weak var owner: TipAnchor?
  /// Counts the clicks, scrolls, keys and app switches, so a bubble still waiting knows it was dismissed.
  private(set) var dismissals = 0

  private init() {
    panel = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = true
    panel.level = .popUpMenu
    panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    // The panel frame is set by hand below. Left on, the hosting controller also resizes the
    // panel from its content while AppKit lays it out, which loops and crashes the app.
    host.sizingOptions = []
    // Inside a plain container, so the hosting view never sets the panel's size limits either.
    let container = NSView()
    host.view.autoresizingMask = [.width, .height]
    container.addSubview(host.view)
    panel.contentView = container
    // As on Windows: a click, a scroll or a key closes the bubble, and the event goes on. One
    // monitor for the app's life, so it also cancels a bubble still waiting for its delay.
    NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .keyDown]
    ) { event in
      MainActor.assumeIsolated { TipPanel.shared.dismiss() }
      return event
    }
    // Closed, not only hidden by AppKit, so it does not come back at its old place on return.
    NotificationCenter.default.addObserver(
      forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
    ) { _ in
      MainActor.assumeIsolated { TipPanel.shared.dismiss() }
    }
  }

  func show(_ text: String, around view: NSView, owner: TipAnchor) {
    guard let window = view.window, let screen = window.screen ?? NSScreen.main else { return }
    host.rootView = TipBubble(text: text)
    let frame = screen.visibleFrame
    // 280 pt wide at most, as on Windows, and never wider than the screen.
    let fitted = host.sizeThatFits(
      in: CGSize(width: min(280, frame.width - 16), height: .greatestFiniteMagnitude))
    // Round up: a window snaps to whole pixels, and a fraction lost would cut the last word.
    // Never taller than the screen, as on Windows: a longer text is cut.
    let size = CGSize(
      width: ceil(fitted.width) + 1, height: min(ceil(fitted.height) + 1, frame.height - 16))
    let rect = window.convertToScreen(view.convert(view.bounds, to: nil))
    let trigger = CGRect(
      x: rect.minX - frame.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    let placement = tooltipPlacement(trigger: trigger, tooltip: size, viewport: frame.size)
    panel.setFrame(
      CGRect(
        x: frame.minX + placement.origin.x, y: frame.maxY - placement.origin.y - size.height,
        width: size.width, height: size.height),
      display: true)
    panel.orderFront(nil)
    self.owner = owner
  }

  func hide(owner: TipAnchor) {
    if self.owner === owner { close() }
  }

  private func dismiss() {
    dismissals &+= 1
    close()
  }

  private func close() {
    panel.orderOut(nil)
    owner = nil
  }
}

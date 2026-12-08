import CoreGraphics
import Testing

@testable import AgentBurn

/// The same cases as the Windows app's `tooltipPlacement.test.ts`.
private let viewport = CGSize(width: 800, height: 600)
private let tip = CGSize(width: 200, height: 60)

private func trigger(top: CGFloat, right: CGFloat, bottom: CGFloat, left: CGFloat) -> CGRect {
  CGRect(x: left, y: top, width: right - left, height: bottom - top)
}

@Test func topRightTriggerUsesTheLeftSide() {
  let placed = tooltipPlacement(
    trigger: trigger(top: 12, right: 780, bottom: 46, left: 746), tooltip: tip, viewport: viewport)
  #expect(placed.side == .left && placed.origin == CGPoint(x: 538, y: 8))
}

@Test func bottomLeftTriggerUsesTheTopSide() {
  let placed = tooltipPlacement(
    trigger: trigger(top: 570, right: 108, bottom: 592, left: 8), tooltip: tip, viewport: viewport)
  #expect(placed.side == .top && placed.origin == CGPoint(x: 8, y: 502))
}

@Test func middleTriggerPrefersTheTopSide() {
  let placed = tooltipPlacement(
    trigger: trigger(top: 280, right: 420, bottom: 320, left: 380), tooltip: tip, viewport: viewport)
  #expect(placed.side == .top && placed.origin == CGPoint(x: 300, y: 212))
}

@Test func rightSideComesBeforeTheBottomSide() {
  let placed = tooltipPlacement(
    trigger: trigger(top: 8, right: 48, bottom: 42, left: 14), tooltip: tip, viewport: viewport)
  #expect(placed.side == .right && placed.origin == CGPoint(x: 56, y: 8))
}

@Test func bottomSideLeavesRoomForThePointer() {
  let placed = tooltipPlacement(
    trigger: trigger(top: 8, right: 420, bottom: 42, left: 380),
    tooltip: CGSize(width: 760, height: 60), viewport: viewport)
  #expect(placed.side == .bottom && placed.origin == CGPoint(x: 20, y: 70))
}

@Test func fittingSideBeatsRoomierSide() {
  let placed = tooltipPlacement(
    trigger: trigger(top: 70, right: 420, bottom: 110, left: 380),
    tooltip: CGSize(width: 200, height: 50), viewport: viewport)
  #expect(placed.side == .top && placed.origin == CGPoint(x: 300, y: 12))
}

@Test func smallViewportKeepsTheTipInsideTheMargin() {
  let size = CGSize(width: 220, height: 90)
  let small = CGSize(width: 300, height: 120)
  let rect = trigger(top: 50, right: 160, bottom: 70, left: 140)
  let placed = tooltipPlacement(trigger: rect, tooltip: size, viewport: small)
  #expect(placed.side == .left)
  #expect(placed.origin.x >= 8 && placed.origin.y >= 8)
  #expect(placed.origin.x + size.width <= small.width - 8)
  #expect(placed.origin.y + size.height <= small.height - 8)
  #expect(CGRect(origin: placed.origin, size: size).intersects(rect))
}

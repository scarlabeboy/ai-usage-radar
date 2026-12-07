import Foundation
import Testing

@testable import AgentBurn

private func window(used: Double, elapsed: Double) -> QuotaWindow {
  QuotaWindow(
    windowMinutes: 10_080, usedPercent: used, elapsedPercent: elapsed, apiEquivalentSpent: 0)
}

// The cases of the Windows app's `projectable`, `projectedUse` and `budget` (quota.ts).
@Test func projectsOnlyOnceTenPercentPassedOrUsed() {
  #expect(!quotaProjectable(window(used: 0, elapsed: 50)))
  #expect(!quotaProjectable(window(used: 5, elapsed: 0.5)))
  #expect(!quotaProjectable(window(used: 5, elapsed: 5)))
  #expect(quotaProjectable(window(used: 5, elapsed: 10)))
  #expect(quotaProjectable(window(used: 12, elapsed: 2)))
  #expect(quotaProjectedUse(window(used: 8, elapsed: 14.8)) == 8 * 100 / 14.8)
  #expect(quotaProjectedUse(window(used: 90, elapsed: 1)) == 999)
}

@Test func advisesADailyPaceWhileADayIsLeftThenWhatRemains() {
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  // 8% used of a week, 1 day in: 6 days left for 92%.
  let week = Forecast(window: window(used: 8, elapsed: 100.0 / 7), observedAt: now)
  let daily = advisedPace(week)
  #expect(daily.perDay)
  #expect(abs(daily.percent - 92.0 / 6) < 1e-9)
  // 52% left with 1 h 30 to go: the whole remaining share, not 830%/day.
  let late = Forecast(window: window(used: 48, elapsed: 100 - 90.0 / 10_080 * 100), observedAt: now)
  let last = advisedPace(late)
  #expect(!last.perDay)
  #expect(last.percent == 52)
}

@Test func aLastReadingKeepsItsAdvisedPace() {
  let observed = Date(timeIntervalSince1970: 1_800_000_000)
  // 50% left with two days to go at the reading: 25%/day, however long the outage lasts.
  let reading = Forecast(
    window: window(used: 50, elapsed: 100 - 200.0 / 7), observedAt: observed)
  #expect(abs(advisedPace(reading).percent - 25) < 1e-9)
}

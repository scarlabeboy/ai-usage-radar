import Foundation
import Testing

@testable import AgentBurn

@Test func quotaChartDoesNotConnectAcrossMissingMeasurements() {
  let date = Date.now
  let samples = [
    QuotaSample(date: date, remaining: 86),
    QuotaSample(date: date.addingTimeInterval(60), remaining: 85),
    QuotaSample(date: date.addingTimeInterval(3600), remaining: 75),
  ]
  #expect(quotaSampleSegments(samples).map { $0.map(\.remaining) } == [[86, 85], [75]])
  #expect(
    quotaRecordedSegments(samples, connectGaps: false).map { $0.map(\.remaining) } == [
      [86, 85], [75],
    ])
}

/// The menu bar follows `trayPercent` on Windows: the lowest quota for the window chosen, the
/// logo alone when nothing is read or all of it is left, and the reading's age with the figure.
@Test func theMenuBarShowsTheLowestQuotaLikeWindows() {
  let claude = MenuBarReading(weekly: 70, session: 30, stale: false)
  let codex = MenuBarReading(weekly: 40, session: 100, stale: true)
  #expect(menuBarFigure([claude, codex], window: .tightest) == MenuBarFigure(value: 30, stale: false))
  #expect(menuBarFigure([claude, codex], window: .weekly) == MenuBarFigure(value: 40, stale: true))
  #expect(menuBarFigure([claude, codex], window: .session) == MenuBarFigure(value: 30, stale: false))
  #expect(menuBarFigure([codex], window: .session) == nil)
  #expect(menuBarFigure([], window: .tightest) == nil)
  #expect(menuBarFigure([MenuBarReading(weekly: 99.6, session: 100, stale: false)], window: .weekly) == nil)
  #expect(menuBarFigure([MenuBarReading(weekly: 42.4, session: 100, stale: false)], window: .weekly)?.value == 42)
  // Of equal ones, the fresh reading.
  let fresh = MenuBarReading(weekly: 40, session: 100, stale: false)
  #expect(menuBarFigure([codex, fresh], window: .weekly)?.stale == false)
  #expect(menuBarFigure([fresh, codex], window: .weekly)?.stale == false)
  // A window reset since its reading, or no session under way, has all of its quota.
  let date = Date(timeIntervalSince1970: 1_800_000_000)
  let session = Forecast(
    window: QuotaWindow(windowMinutes: 300, usedPercent: 60, elapsedPercent: 50, apiEquivalentSpent: 0),
    observedAt: date, isLive: true)
  #expect(remainingNow(session, at: date.addingTimeInterval(60)) == 40)
  #expect(remainingNow(session, at: date.addingTimeInterval(151 * 60)) == 100)
  #expect(remainingNow(nil, at: date) == 100)
}

@Test func liveQuotaBecomesStaleWhenMinuteRefreshStops() {
  let date = Date(timeIntervalSince1970: 1_800_000_000)
  let forecast = Forecast(
    window: QuotaWindow(
      windowMinutes: 10080, usedPercent: 25, elapsedPercent: 20,
      apiEquivalentSpent: 0), observedAt: date, isLive: true)
  #expect(forecast.isFresh(at: date.addingTimeInterval(60)))
  #expect(!forecast.isFresh(at: date.addingTimeInterval(91)))
  #expect(!forecast.isFresh(at: date.addingTimeInterval(-1)))
}

@Test func cachedQuotaIsNeverPresentedAsLive() {
  let date = Date.now
  let forecast = Forecast(
    window: QuotaWindow(
      windowMinutes: 10080, usedPercent: 14, elapsedPercent: 20,
      apiEquivalentSpent: 0), observedAt: date)
  #expect(!forecast.isFresh(at: date))
  #expect(forecast.freshnessLabel(at: date) == "Saved reading")
}

@Test func resetQuotaIsStaleEvenIfRecentlyFetched() {
  let date = Date.now
  let forecast = Forecast(
    window: QuotaWindow(
      windowMinutes: 1, usedPercent: 25, elapsedPercent: 90,
      apiEquivalentSpent: 0), observedAt: date, isLive: true)
  #expect(!forecast.isFresh(at: date.addingTimeInterval(7)))
}

@Test func failedRefreshLabelsTheLastKnownValue() {
  let date = Date.now
  let forecast = Forecast(
    window: QuotaWindow(
      windowMinutes: 10080, usedPercent: 25, elapsedPercent: 20,
      apiEquivalentSpent: 0), observedAt: date, isLive: true)
  #expect(forecast.freshnessLabel(at: date) == "Live · every minute")
  #expect(forecast.freshnessLabel(at: date, failed: true) == "Update failed · retrying")
  #expect(forecast.freshnessLabel(at: date.addingTimeInterval(91)) == "Stale · waiting for update")
}

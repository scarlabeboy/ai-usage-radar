import Foundation
import Testing

@testable import AgentBurn

// The cases of `limitDays.test.ts` in the Windows app.
private let week: TimeInterval = 7 * 86_400
/// Local time, `day` of November 2026.
private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
  Calendar.current.date(
    from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
}
private func cycle(_ start: Date, _ samples: [(Date, Double)]) -> LimitCycle {
  LimitCycle(start: start, samples: samples.map { (date: $0.0, used: $0.1, reset: false) })
}

@Test func eachDayCountsWhatWasUsedBetweenItsOwnReadings() {
  let days = limitDays(
    [cycle(at(2, 8), [(at(2, 9), 5), (at(2, 18), 12), (at(3, 9), 12), (at(3, 20), 30)])],
    now: at(3, 21))
  #expect(
    days == [
      LimitDay(date: "2026-11-02", measured: 12, approx: 0, read: true),
      LimitDay(date: "2026-11-03", measured: 18, approx: 0, read: true),
    ])
}

@Test func usageWhileTheAppWasClosedCountsOnTheNextDayReadAsApproximate() {
  let days = limitDays(
    [cycle(at(2, 8), [(at(2, 9), 5), (at(2, 18), 10), (at(4, 10), 25), (at(4, 20), 31)])],
    now: at(4, 21))
  #expect(
    days == [
      LimitDay(date: "2026-11-02", measured: 10, approx: 0, read: true),
      LimitDay(date: "2026-11-03", measured: 0, approx: 0, read: false),
      LimitDay(date: "2026-11-04", measured: 6, approx: 15, read: true),
    ])
}

@Test func aResetStartsAgainFromZero() {
  let first = cycle(at(2, 8).addingTimeInterval(-week), [(at(2, 7), 80)])
  let second = cycle(at(2, 8), [(at(2, 9), 4), (at(2, 12), 9)])
  let day = limitDays([first, second], now: at(2, 13)).first
  #expect(day?.measured == 9)
  #expect(day?.approx == 0)
}

@Test func afterAResetInsideTheCycleTheDayCountsFromZeroAgain() {
  var reset = cycle(
    at(2, 8), [(at(3, 18), 80), (at(3, 21), 93), (at(3, 22), 0), (at(4, 9), 3), (at(4, 20), 9)])
  var samples = reset.samples
  samples[2].reset = true
  reset = LimitCycle(start: reset.start, samples: samples)
  let days = limitDays([reset], now: at(4, 21))
  #expect(
    Array(days.suffix(2)) == [
      LimitDay(date: "2026-11-03", measured: 13, approx: 0, read: true),
      LimitDay(date: "2026-11-04", measured: 6, approx: 3, read: true),
    ])
}

@Test func theFirstReadingOfAllIsAStartingPointNotADaysUse() {
  // History begins days into the cycle: its 40% may come from any day before.
  let day = limitDays([cycle(at(1, 8), [(at(4, 9), 40), (at(4, 12), 43)])], now: at(4, 13)).first
  #expect(day?.measured == 3)
  #expect(day?.approx == 0)
}

@Test func onlyTheLastDaysAreKeptAndNothingWithoutAnyReading() {
  #expect(limitDays([], now: at(4, 13)).isEmpty)
  let days = limitDays([cycle(at(1, 8), [(at(1, 9), 1), (at(5, 9), 9)])], now: at(5, 10), days: 3)
  #expect(days.map(\.date) == ["2026-11-03", "2026-11-04", "2026-11-05"])
}

@Test func aReadingAPointBelowTheCyclesPeakThenBackToItAddsNothing() {
  let day = limitDays(
    [cycle(at(2, 8), [(at(2, 9), 10), (at(2, 10), 11), (at(2, 11), 10), (at(2, 12), 11)])],
    now: at(2, 13)
  ).first
  #expect(day?.measured == 11)
}

@Test func readingsOfOneWindowShareACycle() {
  let reading = { (date: Date, used: Double, elapsedHours: Double) in
    QuotaReading(
      agent: "claude", observedAt: date.timeIntervalSince1970 * 1000,
      window: QuotaWindow(
        windowMinutes: 10_080, usedPercent: used, elapsedPercent: elapsedHours / 168 * 100,
        apiEquivalentSpent: 0))
  }
  // Two readings of the cycle that started on the 2nd at 8:00, then one of the next cycle.
  let cycles = limitCycles([
    reading(at(2, 9), 4, 1), reading(at(3, 8), 20, 24), reading(at(9, 10), 2, 2),
  ])
  #expect(cycles.map(\.samples.count) == [2, 1])
  #expect(abs(cycles[0].start.timeIntervalSince(at(2, 8))) < 1)
}

@Test func aMonthlyWindowIsNotAWeeklyCycle() {
  let monthly = QuotaReading(
    agent: "codex", observedAt: at(2, 9).timeIntervalSince1970 * 1000,
    window: QuotaWindow(
      windowMinutes: 43_200, usedPercent: 12, elapsedPercent: 10, apiEquivalentSpent: 0))
  #expect(limitCycles([monthly]).isEmpty)
}

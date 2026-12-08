import Foundation
import Testing

@testable import AgentBurn

/// A 5-hour reading taken `elapsedMinutes` into a session that started at `start`.
private func sessionReading(_ start: Date, elapsedMinutes: Double, used: Double) -> QuotaReading {
  QuotaReading(
    agent: "codex-session",
    observedAt: start.addingTimeInterval(elapsedMinutes * 60).timeIntervalSince1970 * 1000,
    window: QuotaWindow(
      windowMinutes: 300, usedPercent: used, elapsedPercent: elapsedMinutes / 300 * 100,
      apiEquivalentSpent: 0))
}

private let base = Date(timeIntervalSince1970: 1_800_000_000)
private func hours(_ value: Double) -> Date { base.addingTimeInterval(value * 3600) }

@Test func pastCyclesAreTheClosedOnesNewestFirst() {
  let readings = [
    sessionReading(hours(0), elapsedMinutes: 30, used: 10),
    sessionReading(hours(0), elapsedMinutes: 120, used: 40),
    sessionReading(hours(6), elapsedMinutes: 60, used: 25),
    // The session under way, ending at hour 17.
    sessionReading(hours(12), elapsedMinutes: 10, used: 5),
  ]
  let cycles = pastQuotaCycles(readings, before: hours(17))
  #expect(cycles.map(\.samples.count) == [1, 2])
  #expect(abs(cycles[0].end.timeIntervalSince(hours(11))) < 1)
  #expect(abs(cycles[1].start.timeIntervalSince(hours(0))) < 1)
  #expect(cycles[1].forecast.remaining == 60)
}

@Test func aCycleThatUsedNothingIsNotOffered() {
  let readings = [
    sessionReading(hours(0), elapsedMinutes: 30, used: 0),
    sessionReading(hours(0), elapsedMinutes: 90, used: 0),
  ]
  #expect(pastQuotaCycles(readings, before: hours(10)).isEmpty)
}

@Test func withoutACycleUnderWayTheLastOneEndedIsPast() {
  let readings = [sessionReading(hours(0), elapsedMinutes: 60, used: 30)]
  // Before the end of the session, it is the one under way.
  #expect(pastQuotaCycles(readings, before: hours(4)).isEmpty)
  #expect(pastQuotaCycles(readings, before: hours(6)).count == 1)
}

@Test func aSessionRangeGivesItsDayOnce() {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .current
  let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
  let cycle = PastQuotaCycle(
    start: start, end: start.addingTimeInterval(5 * 3600), samples: [],
    last: sessionReading(start, elapsedMinutes: 60, used: 10))
  let text = pastCycleRangeText(cycle, now: start.addingTimeInterval(86_400))
  #expect(text.components(separatedBy: " → ").count == 2)
  #expect(
    text.hasSuffix(
      " → " + cycle.end.formatted(Date.FormatStyle.appDateTime.hour().minute())))
}

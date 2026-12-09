import Foundation
import Testing

@testable import AgentBurn

@Test func claudeAccountSurvivesArchivalProjection() throws {
  let report = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(
      """
      {"totals":{"totalCost":0,"totalTokens":0},"agents":[],"models":[],"claudeAccount":{"sessionUsedPercent":18,"weeklyUsedPercent":9,"weeklyResetsAtMs":1790000000000,"scoped":[{"name":"Fable","usedPercent":15}],"extraEnabled":true,"extraUsedUSD":25,"extraLimitUSD":1000,"extraUsedPercent":2.5}}
      """.utf8))
  let projected = MetricsArchive().report(period: .all, live: report)
  #expect(projected.claudeAccount?.sessionUsedPercent == 18)
  #expect(projected.claudeAccount?.weeklyUsedPercent == 9)
  #expect(projected.claudeAccount?.scoped.first?.name == "Fable")
  #expect(projected.claudeAccount?.extraUsedUSD == 25)
}

@Test func claudeRemainingUsesWeeklyMeterWhenForecastIsMissing() throws {
  let account = try JSONDecoder().decode(
    ClaudeAccount.self,
    from: Data(#"{"weeklyUsedPercent":12,"scoped":[]}"#.utf8))
  #expect(
    remainingQuota(for: .claude, forecast: nil, cursorAccount: nil, claudeAccount: account) == 88)
}

@Test func extraUsagePercentFallsBackToUsedOverLimit() {
  let account = ClaudeAccount(extraUsedUSD: 25, extraLimitUSD: 1000)
  #expect(extraUsedPercent(account) == 2.5)
}

private func claudeForecast(minutes: Double, elapsed: Double, used: Double, at now: Date)
  -> Forecast
{
  Forecast(
    window: QuotaWindow(
      windowMinutes: minutes, usedPercent: used, elapsedPercent: elapsed, apiEquivalentSpent: 0),
    observedAt: now, isLive: true)
}

/// As Windows: what the weekly window keeps at the reset and the pace that lasts until it.
@Test func claudeVerdictIsOnTrackWhenTheWeekLastsUntilReset() throws {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  let weekly = claudeForecast(minutes: 10080, elapsed: 25, used: 3, at: now)
  let verdict = try #require(
    claudeVerdict(
      session: claudeForecast(minutes: 300, elapsed: 20, used: 10, at: now), weekly: weekly,
      now: now))
  // Under six days away: the weekday alone, written here without the function under test.
  let reset = weekly.reset.formatted(.appDateTime.weekday(.abbreviated).hour().minute())
  #expect(!verdict.atRisk)
  #expect(verdict.headline == "On track.")
  // 12% by the reset; 97% left over the remaining 5.25 days.
  #expect(
    verdict.detail
      == "At the current pace, ≈ 88% will be left at the reset (\(reset)). You can use up to \(18.5.formatted(.appNumber.precision(.fractionLength(1))))%/day."
  )
  // The session alone says nothing, as on Windows.
  #expect(
    claudeVerdict(
      session: claudeForecast(minutes: 300, elapsed: 20, used: 10, at: now), weekly: nil, now: now)
      == nil)
}

@Test func claudeVerdictNamesSessionRunOutAndHourlyPace() throws {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  let session = claudeForecast(minutes: 300, elapsed: 20, used: 38, at: now)
  let verdict = try #require(
    claudeVerdict(
      session: session, weekly: claudeForecast(minutes: 10080, elapsed: 25, used: 34, at: now),
      now: now))
  let empty = session.projectedEnd.formatted(.app(date: .omitted, time: .shortened))
  #expect(verdict.atRisk)
  #expect(verdict.headline == "Session runs out ≈ \(empty).")
  // 62% left over the remaining 4 hours.
  #expect(verdict.detail.hasPrefix("Slow to 15.5%/h to last until the "))
}

@Test func claudeVerdictFallsBackToWeeklyDailyPace() throws {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  let verdict = try #require(
    claudeVerdict(
      session: nil, weekly: claudeForecast(minutes: 10080, elapsed: 50, used: 80, at: now),
      now: now))
  #expect(verdict.headline.hasPrefix("The weekly limit will be reached ≈ "))
  // 20% left over the remaining 3.5 days.
  #expect(verdict.detail.hasPrefix("Stay under 5.7%/day to last until the reset ("))
  #expect(claudeVerdict(session: nil, weekly: nil, now: now) == nil)
}

@Test func claudePanelLabelsUsePointsAndCompactDurations() {
  #expect(claudePaceText(10) == "+10 pts ahead")
  #expect(claudePaceText(-18.04) == "−18 pts behind")
  #expect(claudePaceText(21.46) == "+21.5 pts ahead")
  #expect(claudePaceText(0.01) == "On pace")
  #expect(quotaPercentText(90) == "90%")
  #expect(quotaPercentText(96.54) == "96.5%")
  #expect(quotaDurationLabel(4 * 3_600) == "4h 00m")
  #expect(quotaDurationLabel(2 * 3_600 + 22 * 60) == "2h 22m")
  #expect(quotaDurationLabel(45 * 60) == "45m")
  #expect(quotaDurationLabel(5 * 86_400 + 6 * 3_600) == "5d 6h")
}

@Test func claudeAccountFileKeepsNewestReadingAndRecoversFromBackup() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = ClaudeAccountFile(directory: directory)
  #expect(file.load() == nil)
  try file.save(ClaudeAccount(weeklyUsedPercent: 10, observedAtMs: 1))
  try file.save(ClaudeAccount(weeklyUsedPercent: 20, observedAtMs: 2))
  #expect(file.load()?.weeklyUsedPercent == 20)
  try Data("broken".utf8).write(to: file.url)
  #expect(file.load()?.weeklyUsedPercent == 10)
}

@Test func latestClaudeAccountPrefersTheNewestObservation() {
  let older = ClaudeAccount(weeklyUsedPercent: 10, observedAtMs: 1)
  let newer = ClaudeAccount(weeklyUsedPercent: 20, observedAtMs: 2)
  #expect(latestClaudeAccount([older, newer])?.weeklyUsedPercent == 20)
  #expect(latestClaudeAccount([newer, older])?.weeklyUsedPercent == 20)
  #expect(latestClaudeAccount([]) == nil)
}

@MainActor private func claudeStore(
  cached: ClaudeAccount?, status: String?, saved: ClaudeAccount?,
  in directory: URL, defaults: UserDefaults
) throws -> UsageStore {
  defaults.set("/missing/cli", forKey: "cliPath")
  defaults.set("/test/codex", forKey: "codexHomes")
  if let saved { try ClaudeAccountFile(directory: directory).save(saved) }
  var report = SummaryReport(
    totals: Totals(totalCost: 0, totalTokens: 0), agents: [], models: [], daily: nil,
    subscription: nil)
  report.claudeAccount = cached
  report.claudeAccountStatus = status
  try ReportCacheFile(directory: directory).save(
    ReportCache(
      source: "/missing/cli|/test/codex|false",
      summaries: ["all": CachedReport(report: report, date: .now)], harnesses: [:]))
  return UsageStore(defaults: defaults, period: .all, storageDirectory: directory)
}

@Test @MainActor func claudeMetersSurviveRestartAfterSignInExpires() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let suite = "claude-account-\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: directory)
  }
  let saved = ClaudeAccount(
    sessionUsedPercent: 30, weeklyUsedPercent: 12,
    scoped: [ClaudeScopedLimit(name: "Fable", usedPercent: 15, resetsAtMs: nil)],
    observedAtMs: 2_000)
  let store = try claudeStore(
    cached: ClaudeAccount(weeklyUsedPercent: 5, observedAtMs: 1_000), status: "signInExpired",
    saved: saved, in: directory, defaults: defaults)
  #expect(store.summary?.claudeAccount?.weeklyUsedPercent == 12)
  #expect(store.summary?.claudeAccount?.scoped.first?.name == "Fable")
  #expect(store.summary?.claudeAccountStatus == "signInExpired")
  #expect(ClaudeAccountFile(directory: directory).load()?.observedAtMs == 2_000)
}

@Test @MainActor func newerCachedClaudeMetersAreSavedOnLaunch() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let suite = "claude-account-\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: directory)
  }
  let store = try claudeStore(
    cached: ClaudeAccount(weeklyUsedPercent: 40, observedAtMs: 3_000), status: nil,
    saved: ClaudeAccount(weeklyUsedPercent: 12, observedAtMs: 2_000), in: directory,
    defaults: defaults)
  #expect(store.summary?.claudeAccount?.weeklyUsedPercent == 40)
  #expect(store.summary?.claudeAccountStatus == nil)
  #expect(ClaudeAccountFile(directory: directory).load()?.weeklyUsedPercent == 40)
}

@Test func claudeWeeklyReadingUsesProviderObservationTime() throws {
  let observed = Date(timeIntervalSince1970: 1_800_000_000)
  let account = ClaudeAccount(
    weeklyUsedPercent: 20,
    weeklyResetsAtMs: observed.addingTimeInterval(5.25 * 86_400).timeIntervalSince1970 * 1000,
    observedAtMs: observed.timeIntervalSince1970 * 1000)
  let weekly = try #require(claudeWeeklyReading(account, now: observed.addingTimeInterval(600)))
  #expect(weekly.agent == "claude")
  #expect(weekly.date == observed)
  #expect(weekly.window.windowMinutes == 10080)
  #expect(abs(weekly.window.elapsedPercent - 25) < 0.001)
  #expect(claudeWeeklyReading(ClaudeAccount(weeklyUsedPercent: 20)) == nil)
}

@Test func noForecastRightAfterAResetExceptForCursorCredits() {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  // 1% used half a percent into the week: Windows projects nothing yet.
  var early = claudeForecast(minutes: 10080, elapsed: 0.5, used: 1, at: now)
  #expect(early.projectedUse == nil)
  #expect(early.projectedEnd == early.reset)
  #expect(claudeVerdict(session: nil, weekly: early, now: now) == nil)
  let cursor = quotaChartReading(
    at: early.reset, samples: [QuotaSample(date: now, remaining: 99)], forecast: early,
    range: .rte)
  #expect(cursor.value == nil)
  #expect(!cursor.projected)
  // Cursor's credits span a whole year: they project from the first use, as before.
  early.projectsFromFirstUse = true
  #expect(early.projectedUse != nil)
}

@Test func onTrackNeedsHalfAPointLeftAtTheReset() {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  // 49.9% used halfway: 99.8% by the reset, 0.2% left.
  let tight = claudeForecast(minutes: 10080, elapsed: 50, used: 49.9, at: now)
  #expect(claudeVerdict(session: nil, weekly: tight, now: now) == nil)
}

@Test func aStaleReadingSaysWhenItWasReadAndWhy() {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  let read = now.addingTimeInterval(-600)
  let waiting = quotaStaleVerdict(observedAt: read, now: now, failure: nil)
  #expect(waiting.stale && !waiting.atRisk)
  #expect(waiting.headline == "No longer live.")
  #expect(
    waiting.detail.hasSuffix("The figures and the projection will update with the next read."))
  let failed = quotaStaleVerdict(observedAt: read, now: now, failure: "Network unavailable")
  #expect(failed.detail.hasSuffix("Last read failed: Network unavailable."))
}

@Test func aMonthlyQuotaIsNamedSoInTheVerdict() throws {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  let verdict = try #require(
    claudeVerdict(
      session: nil, weekly: claudeForecast(minutes: 43_200, elapsed: 20, used: 60, at: now),
      now: now, monthly: true))
  let monthly = claudeForecast(minutes: 43_200, elapsed: 20, used: 60, at: now)
  // Runs out four days from now, the weekday alone; resets in 24 days, with its date as Windows.
  let empty = monthly.projectedEnd.formatted(.appDateTime.weekday(.abbreviated).hour().minute())
  let reset = monthly.reset.formatted(
    .appDateTime.weekday(.abbreviated).day(.twoDigits).month(.twoDigits).hour().minute())
  #expect(verdict.headline == "The monthly limit will be reached ≈ \(empty).")
  // 40% left over 24 days.
  #expect(
    verdict.detail
      == "Stay under \((40.0 / 24).formatted(.appNumber.precision(.fractionLength(1))))%/day to last until the reset (\(reset))."
  )
}

/// With less than a day to the reset, the pace is the whole remaining share, as on Windows.
@Test func theLastDayGivesTheRemainingShare() throws {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  // 90% of a week passed: 16.8 hours left.
  let late = claudeForecast(minutes: 10080, elapsed: 90, used: 95, at: now)
  let verdict = try #require(claudeVerdict(session: nil, weekly: late, now: now))
  let reset = late.reset.formatted(.appDateTime.weekday(.abbreviated).hour().minute())
  #expect(verdict.detail == "5% left to last until the reset (\(reset)).")
  // On track on the last day: no daily pace to offer.
  let calm = claudeForecast(minutes: 10080, elapsed: 90, used: 50, at: now)
  #expect(
    claudeVerdict(session: nil, weekly: calm, now: now)?.detail
      == "At the current pace, ≈ 44% will be left at the reset (\(reset)).")
}

@Test func bannerDatesAreDatedSixDaysAway() {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  let near = now.addingTimeInterval(5 * 86_400)
  let far = now.addingTimeInterval(6 * 86_400)
  #expect(
    quotaBannerDay(near, now: now)
      == near.formatted(.appDateTime.weekday(.abbreviated).hour().minute()))
  #expect(
    quotaBannerDay(far, now: now)
      == far.formatted(
        .appDateTime.weekday(.abbreviated).day(.twoDigits).month(.twoDigits).hour().minute()))
}

/// A meter use without a reset says a session is under way only while it can be the current one.
@Test func anOldSessionMeterSaysNothing() {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  func meter(hoursAgo: Double, reset: Double? = nil) -> ClaudeAccount {
    ClaudeAccount(
      sessionUsedPercent: 40, sessionResetsAtMs: reset,
      observedAtMs: (now.timeIntervalSince1970 - hoursAgo * 3_600) * 1000)
  }
  #expect(sessionMeterUse(meter(hoursAgo: 1), now: now) == 40)
  #expect(sessionMeterUse(meter(hoursAgo: 6), now: now) == nil)
  #expect(sessionMeterUse(meter(hoursAgo: 5), now: now) == nil)
  #expect(sessionMeterUse(meter(hoursAgo: 1, reset: 1), now: now) == nil)
  #expect(sessionMeterUse(nil, now: now) == nil)
}

/// The cases of Windows' quota.test.ts for the session layout, and what the Mac adds: a reading
/// that is no longer live and an account meter without a reset.
@Test func theSessionLayoutFollowsWindows() {
  let now = Date(timeIntervalSince1970: 1_790_000_000)
  func layout(
    session: Forecast? = nil, reset: Date? = nil, meterUse: Double? = nil, live: Bool = true,
    monthly: Bool = false, noSession: Bool = false
  ) -> QuotaSessionLayout {
    quotaSessionLayout(
      session: session, sessionReset: reset, meterUse: meterUse, live: live, monthly: monthly,
      noSession: noSession, now: now)
  }
  let running = claudeForecast(minutes: 300, elapsed: 20, used: 10, at: now)
  // A paid plan at rest: the session panel stays, full until the first message.
  #expect(layout() == QuotaSessionLayout(idle: true, sessionless: false))
  // Codex Free and Claude Ultra without a session: the long window alone.
  #expect(layout(monthly: true) == QuotaSessionLayout(idle: true, sessionless: true))
  #expect(layout(noSession: true) == QuotaSessionLayout(idle: true, sessionless: true))
  // A session under way, read or only known by its reset, is shown, even on Ultra.
  #expect(
    layout(session: running, noSession: true) == QuotaSessionLayout(idle: false, sessionless: false)
  )
  #expect(
    layout(reset: now.addingTimeInterval(3_600), noSession: true)
      == QuotaSessionLayout(idle: false, sessionless: false))
  // A past reset does not keep a session under way.
  #expect(layout(reset: now.addingTimeInterval(-60)).idle)
  // An account meter with use but no reset is a session under way.
  #expect(layout(meterUse: 40) == QuotaSessionLayout(idle: false, sessionless: false))
  // Without a live reading a session may have started since: not called idle.
  #expect(layout(live: false) == QuotaSessionLayout(idle: false, sessionless: false))
  #expect(
    layout(live: false, noSession: true) == QuotaSessionLayout(idle: false, sessionless: true))
}

/// A period without Claude usage carries no plan: the last one named still says Ultra.
@Test @MainActor func thePlanOutlivesAPeriodWithoutUsage() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let suite = "AgentBurn.plan.\(UUID().uuidString)"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("/missing/cli", forKey: "cliPath")
  defaults.set("/test/codex", forKey: "codexHomes")
  let ultra = SubscriptionAgent(
    agent: "claude", plan: "max20", pricePerMonth: 200, periodUsage: 50, liveLimits: true,
    shortWindow: nil)
  func report(_ subscription: SubscriptionReport?) -> SummaryReport {
    SummaryReport(
      totals: Totals(totalCost: 0, totalTokens: 0), agents: [], models: [], daily: nil,
      subscription: subscription)
  }
  try ReportCacheFile(directory: directory).save(
    ReportCache(
      source: "/missing/cli|/test/codex|false",
      summaries: [
        "all": CachedReport(
          report: report(SubscriptionReport(agents: [ultra])), date: .now.addingTimeInterval(-60)),
        "today": CachedReport(report: report(nil), date: .now),
      ], harnesses: [:]))
  let store = UsageStore(defaults: defaults, period: .today, storageDirectory: directory)
  #expect(store.summary?.subscription == nil)
  #expect(store.knownPlan(for: "claude")?.plan == "max20")
  #expect(store.knownPlan(for: "codex") == nil)
  // A period's report read before a plan changed does not bring the old plan back.
  let plus = SubscriptionAgent(
    agent: "codex", plan: "Plus", pricePerMonth: 20, periodUsage: 50, liveLimits: true,
    shortWindow: nil)
  let free = SubscriptionAgent(
    agent: "codex", plan: "Free", pricePerMonth: 0, periodUsage: 50, liveLimits: true,
    shortWindow: nil)
  try ReportCacheFile(directory: directory).save(
    ReportCache(
      source: "/missing/cli|/test/codex|false",
      summaries: [
        "all": CachedReport(report: report(SubscriptionReport(agents: [free])), date: .now),
        "today": CachedReport(
          report: report(SubscriptionReport(agents: [plus])), date: .now.addingTimeInterval(-60)),
      ], harnesses: [:]))
  let moved = UsageStore(defaults: defaults, period: .today, storageDirectory: directory)
  #expect(moved.summary?.subscription?.agents.first?.plan == "Plus")
  #expect(moved.knownPlan(for: "codex")?.plan == "Free")
  // The popover takes it over the harness report kept, still Plus, without Free's price of 0.
  let kept = HarnessReport(
    agent: "codex", plan: "Plus", liveLimits: true, window: nil, apiEquivalentPerMonth: 0,
    daily: [], topModels: [], pricePerMonth: 20, economics: nil, estimate: nil, spendMix: nil,
    weeklyTrend: nil, imageGenerations: nil)
  let shown = popoverPlan(agent: "codex", known: moved.knownPlan(for: "codex"), report: kept)
  #expect(shown.name == "Free")
  #expect(shown.price == nil)
  // Without a plan named, the report's; named as on the overview.
  #expect(popoverPlan(agent: "codex", known: nil, report: kept).name == "Plus")
  #expect(popoverPlan(agent: "codex", known: nil, report: kept).price == 20)
  #expect(popoverPlan(agent: "claude", known: ultra, report: nil).name == "Ultra")
  #expect(popoverPlan(agent: "claude", known: ultra, report: nil).price == 200)
  #expect(popoverPlan(agent: "claude", known: nil, report: nil).name == nil)
}

/// A refused Claude Code sign-in stays said until a reading collected after the report that saw
/// it, however old that reading gets: a `/login` is not forgotten when the collector stalls.
@Test func aRefusedSignInEndsWithAReadingCollectedAfterIt() {
  let report = Date(timeIntervalSince1970: 1_000_000)
  let now = report.addingTimeInterval(3_600)
  func refused(_ status: String?, readAt offset: TimeInterval?) -> Bool {
    claudeSignInRefused(
      status: status, statusDate: report, readAt: offset.map { report.addingTimeInterval($0) },
      now: now)
  }
  #expect(!refused(nil, readAt: nil))
  #expect(refused("signInExpired", readAt: nil))
  #expect(refused("signInExpired", readAt: -30))
  #expect(!refused("signInExpired", readAt: 60))
  // A reading dated in the future, the clock set back, does not end it.
  #expect(refused("signInExpired", readAt: 7_200))
}

/// A model-scoped limit (Fable) as on Windows: ended past its reset, its reading's age said past
/// five minutes.
@Test func aScopedLimitEndsAtItsResetAndSaysItsAge() {
  let now = Date(timeIntervalSince1970: 1_796_000_000)
  let ms = now.timeIntervalSince1970 * 1000
  let running = ClaudeScopedLimit(name: "Fable", usedPercent: 40, resetsAtMs: ms + 3_600_000)
  let ended = ClaudeScopedLimit(name: "Fable", usedPercent: 40, resetsAtMs: ms - 1)
  let unknown = ClaudeScopedLimit(name: "Fable", usedPercent: 40, resetsAtMs: nil)
  #expect(!scopedLimitEnded(running, now: now))
  #expect(scopedLimitEnded(ended, now: now))
  #expect(!scopedLimitEnded(unknown, now: now))
  #expect(scopedLimitEnded(ClaudeScopedLimit(name: "Fable", usedPercent: 40, resetsAtMs: ms), now: now))
  #expect(scopedReadingAge(observedAtMs: ms - 60_000, now: now) == nil)
  #expect(scopedReadingAge(observedAtMs: ms - 300_000, now: now) == nil)
  // The row's texts, in English as Windows' en.ts: what is left as a whole number.
  let texts = ScopedLimitTexts(
    ClaudeScopedLimit(name: "Fable", usedPercent: 40.6, resetsAtMs: ms + 2 * 3_600_000),
    observedAtMs: ms - 3_900_000, now: now)
  #expect(texts.name == "Fable · weekly")
  #expect(texts.age == " · read 1 h ago")
  #expect(texts.reset == "Resets in 2h 00m · ")
  #expect(texts.percent == "59%")
  #expect(texts.left == " left")
  #expect(texts.ended == nil)
  let over = ScopedLimitTexts(ended, observedAtMs: ms, now: now)
  #expect(over.age == nil)
  #expect(over.ended == "Cycle ended · waiting for a new reading")
  #expect(ScopedLimitTexts(unknown, observedAtMs: nil, now: now).reset == nil)
  // A half rounds up, as toFixed(0); over 100% used is none left; an absurd value does not crash.
  func percent(_ used: Double) -> String {
    ScopedLimitTexts(
      ClaudeScopedLimit(name: "Fable", usedPercent: used, resetsAtMs: nil), observedAtMs: nil,
      now: now
    ).percent
  }
  #expect(percent(40.5) == "60%")
  #expect(percent(120) == "0%")
  #expect(percent(-1e300) == "1000%")
  // The bar's colour, as Windows' trayTone.
  #expect(scopedLimitTone(20) == .bad)
  #expect(scopedLimitTone(20.1) == .mid)
  #expect(scopedLimitTone(50) == .mid)
  #expect(scopedLimitTone(50.1) == .ok)
  #expect(scopedReadingAge(observedAtMs: ms - 600_000, now: now) == 600)
  #expect(scopedReadingAge(observedAtMs: nil, now: now) == nil)
}

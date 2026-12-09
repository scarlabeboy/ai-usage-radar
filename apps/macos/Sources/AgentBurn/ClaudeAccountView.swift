import SwiftUI

struct ClaudeAccount: Codable, Sendable {
  let sessionUsedPercent: Double?
  let sessionResetsAtMs: Double?
  let weeklyUsedPercent: Double?
  let weeklyResetsAtMs: Double?
  var scoped: [ClaudeScopedLimit]
  let extraEnabled: Bool?
  let extraUsedUSD: Double?
  let extraLimitUSD: Double?
  let extraUsedPercent: Double?
  /// When Anthropic reported these meters; the CLI may serve a shared cached reading.
  let observedAtMs: Double?

  init(
    sessionUsedPercent: Double? = nil, sessionResetsAtMs: Double? = nil,
    weeklyUsedPercent: Double? = nil, weeklyResetsAtMs: Double? = nil,
    scoped: [ClaudeScopedLimit] = [], extraEnabled: Bool? = nil, extraUsedUSD: Double? = nil,
    extraLimitUSD: Double? = nil, extraUsedPercent: Double? = nil, observedAtMs: Double? = nil
  ) {
    self.sessionUsedPercent = sessionUsedPercent
    self.sessionResetsAtMs = sessionResetsAtMs
    self.weeklyUsedPercent = weeklyUsedPercent
    self.weeklyResetsAtMs = weeklyResetsAtMs
    self.scoped = scoped
    self.extraEnabled = extraEnabled
    self.extraUsedUSD = extraUsedUSD
    self.extraLimitUSD = extraLimitUSD
    self.extraUsedPercent = extraUsedPercent
    self.observedAtMs = observedAtMs
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    sessionUsedPercent = try container.decodeIfPresent(Double.self, forKey: .sessionUsedPercent)
    sessionResetsAtMs = try container.decodeIfPresent(Double.self, forKey: .sessionResetsAtMs)
    weeklyUsedPercent = try container.decodeIfPresent(Double.self, forKey: .weeklyUsedPercent)
    weeklyResetsAtMs = try container.decodeIfPresent(Double.self, forKey: .weeklyResetsAtMs)
    scoped = try container.decodeIfPresent([ClaudeScopedLimit].self, forKey: .scoped) ?? []
    extraEnabled = try container.decodeIfPresent(Bool.self, forKey: .extraEnabled)
    extraUsedUSD = try container.decodeIfPresent(Double.self, forKey: .extraUsedUSD)
    extraLimitUSD = try container.decodeIfPresent(Double.self, forKey: .extraLimitUSD)
    extraUsedPercent = try container.decodeIfPresent(Double.self, forKey: .extraUsedPercent)
    observedAtMs = try container.decodeIfPresent(Double.self, forKey: .observedAtMs)
  }
}

struct ClaudeScopedLimit: Codable, Sendable, Identifiable {
  let name: String
  let usedPercent: Double?
  let resetsAtMs: Double?
  var id: String { name }
}

/// Split Deck: a one-line verdict, then the 5-hour session and weekly limits side by
/// side with their until-reset charts, then slim rows for model-scoped limits and extra usage.
/// Codex gets the same deck from its readings, as on Windows; the account meters are Claude's.
struct ClaudeAccountView: View {
  @Environment(UsageStore.self) private var store
  let account: ClaudeAccount?
  var agent = "claude"
  private var now: Date { store.quotaCheckDate }
  private var tint: Color { BurnTheme.color(for: agent) }
  private var weekly: Forecast? { store.forecast(for: agent) }
  /// The session of the newest quota reading, kept after its window resets for the reset time,
  /// until the quota is read without one (Codex Free).
  private var lastSession: Forecast? { store.sessionForecast(for: agent) }
  private var session: Forecast? { lastSession.flatMap { $0.reset > now ? $0 : nil } }
  /// The report's status is only as new as the report; a live reading collected
  /// since then proves Claude Code renewed its sign-in.
  private var signInExpired: Bool {
    agent == "claude" && store.claudeSignInExpired
  }
  private var alert: SignInAlert? { store.signInAlert(for: agent) }
  private var resetsBanked: Int { store.reports[agent]?.resetCreditsAvailable ?? 0 }
  private var stale: Bool { signInExpired || alert?.state == .ended }
  private var sessionReset: Date? {
    [claudeDate(account?.sessionResetsAtMs), lastSession?.reset].compactMap { $0 }.max()
  }
  /// A monthly quota (Codex Free) instead of a weekly one.
  private var monthly: Bool { weekly.map { isMonthlyQuota($0.window.windowMinutes) } ?? false }
  private var layout: QuotaSessionLayout {
    let plan = store.knownPlan(for: agent)
    return quotaSessionLayout(
      session: session, sessionReset: sessionReset,
      meterUse: sessionMeterUse(account, now: now),
      live: !stale && weekly?.isFresh(at: now) == true, monthly: monthly,
      noSession: planProfile(agent: agent, plan: plan?.plan, price: plan?.pricePerMonth)?.noSession
        ?? false, now: now)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      // The plan and its price are in the subscription card, as on Windows.
      CardHeader(
        title: tr(harnessName(agent) + " quota", "Quota " + harnessName(agent)), symbol: "rate",
        tint: tint, brand: agent
      ) {
        HStack(spacing: 12) {
          if resetsBanked > 0 {
            Label(
              resetsBanked == 1
                ? tr("1 reset banked", "1 reset en stock")
                : tr("\(resetsBanked) resets banked", "\(resetsBanked) resets en stock"),
              systemImage: "arrow.counterclockwise"
            )
            .monospacedDigit()
            .padding(.horizontal, 8).padding(.vertical, 3)
            .overlay(Capsule().strokeBorder(BurnTheme.cardStroke))
            .burnTip(
              tr(
                monthly
                  ? "Resets you can use to start the monthly quota again"
                  : "Resets you can use to start the weekly quota again",
                monthly
                  ? "Resets à utiliser pour repartir sur un quota mensuel neuf"
                  : "Resets à utiliser pour repartir sur un quota hebdomadaire neuf"))
          }
          if let latest = weekly ?? session { freshness(latest) }
        }
      }
      // A sign-in to renew is said at the top of the page (`SignInNotice`); once ended, the
      // quota is no longer read, so no verdict is given.
      if alert?.state == .ended {
        EmptyView()
      } else if signInExpired {
        ClaudeVerdictBanner(verdict: claudeSignInExpiredVerdict())
      } else if let verdict = claudeVerdict(
        // As on Windows, only a live reading of a window still running says where it is going.
        session: session.flatMap { $0.isFresh(at: now) ? $0 : nil },
        weekly: weekly.flatMap { $0.isFresh(at: now) ? $0 : nil }, now: now, monthly: monthly)
      {
        ClaudeVerdictBanner(verdict: verdict)
      } else if let shown = weekly ?? lastSession, !shown.isFresh(at: now) {
        ClaudeVerdictBanner(
          verdict: quotaStaleVerdict(
            observedAt: shown.observedAt, now: now, failure: store.quotaError(for: agent)))
      }
      if account != nil || weekly != nil || lastSession != nil {
        HStack(alignment: .top, spacing: 14) {
          if !layout.sessionless {
            ClaudeLimitPanel(
              title: tr("5-hour session", "Session 5\u{00A0}h"), forecast: session,
              samples: store.samples(for: sessionQuotaAgent(agent), range: .rte, now: now),
              now: now, tint: tint,
              // A meter with a reset says when it ends; without one, only a recent one counts.
              used: account?.sessionResetsAtMs != nil
                ? account?.sessionUsedPercent : sessionMeterUse(account, now: now),
              resetsAt: sessionReset, stale: stale, idle: layout.idle,
              cycles: store.pastCycles(
                for: sessionQuotaAgent(agent), before: session?.reset ?? now,
                minutes: lastSession?.window.windowMinutes))
          }
          ClaudeLimitPanel(
            title: monthly ? tr("Monthly", "Mensuel") : tr("Weekly", "Hebdomadaire"),
            forecast: weekly,
            samples: store.samples(for: agent, range: .rte, now: now),
            now: now, tint: tint, used: account?.weeklyUsedPercent,
            resetsAt: claudeDate(account?.weeklyResetsAtMs), stale: stale,
            cycles: store.pastCycles(
              for: agent, before: weekly?.reset ?? now, minutes: weekly?.window.windowMinutes))
        }
        // Both panels as tall as the taller one: a closed cycle has a line of dates more.
        .fixedSize(horizontal: false, vertical: true)
      }
      if let account, !account.scoped.isEmpty || showsExtra(account) {
        Divider()
        secondaryMeters(account)
      }
      if weekly != nil || lastSession != nil {
        // As on Windows, where the readings come from and where the curve starts.
        Text(
          store.collectsInBackground
            ? tr(
              "Readings are recorded every minute, even when the app is closed; the curve starts at the first reading.",
              "Les relevés sont enregistrés chaque minute, même quand l'application est fermée ; la courbe commence au premier relevé."
            )
            : tr(
              "Readings are recorded while the app is open; the curve starts at the first reading.",
              "Les relevés sont enregistrés tant que l'application est ouverte ; la courbe commence au premier relevé."
            )
        )
        .font(.system(size: 11)).foregroundStyle(BurnTheme.muted)
        .fixedSize(horizontal: false, vertical: true)
      }
      if agent == "claude", account == nil, !stale {
        Text(
          store.quotaOffReason
            ?? tr(
              "Live account limits are unavailable. Refresh with live data turned on to load Claude’s meters.",
              "Les limites du compte ne sont pas lues en direct. Actualisez avec la lecture en ligne activée pour charger les jauges de Claude."
            )
        )
        .font(.caption).foregroundStyle(.secondary)
      }
    }
    .burnCard(padding: 18)
  }

  private func freshness(_ forecast: Forecast) -> some View {
    let fresh = forecast.isFresh(at: now) && store.quotaError(for: agent) == nil
    return HStack(spacing: 6) {
      Circle().fill(fresh ? BurnTheme.ahead : .orange).frame(width: 7, height: 7)
      Text(forecast.observedAt.formatted(.app(date: .omitted, time: .shortened))).monospacedDigit()
    }
    .burnTip(
      fresh
        ? tr("Live reading · updates every minute", "Lecture en direct · mise à jour chaque minute")
        : store.quotaError(for: agent) ?? lastKnownReadingText
    )
  }

  /// As on Windows, the model-scoped limits one per line across the card, then extra usage.
  private func secondaryMeters(_ account: ClaudeAccount) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      ForEach(account.scoped) { window in
        ScopedLimitRow(window: window, observedAtMs: account.observedAtMs, now: now)
      }
      if showsExtra(account) {
        ClaudeMeterRow(
          title: tr("Extra usage", "Usage supplémentaire"), used: extraUsedPercent(account),
          tint: tint,
          value: account.extraUsedUSD.map { extraRemaining(account, used: $0) },
          detail: account.extraLimitUSD.map {
            tr("of " + currency($0) + " limit", "sur une limite de " + currency($0))
          })
      }
    }
  }
}

/// A model-scoped limit (Fable) as on Windows: its name and the reading's age past five minutes,
/// the reset counted from now and what is left, then a bar coloured by what is left. Past its
/// reset, the percentage read before is no longer the account's.
struct ScopedLimitRow: View {
  let window: ClaudeScopedLimit
  let observedAtMs: Double?
  let now: Date

  var body: some View {
    let texts = ScopedLimitTexts(window, observedAtMs: observedAtMs, now: now)
    let left = max(0, 100 - (window.usedPercent ?? 0))
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 12) {
        (Text(texts.name).fontWeight(.semibold)
          + Text(texts.age ?? "").foregroundStyle(BurnTheme.muted))
          .lineLimit(1)
        Spacer(minLength: 8)
        if let notice = texts.ended {
          Text(notice).foregroundStyle(BurnTheme.warnBar).fixedSize()
        } else {
          (Text(texts.reset ?? "").foregroundStyle(BurnTheme.muted)
            + Text(texts.percent).fontWeight(.semibold).foregroundStyle(BurnTheme.ink)
            + Text(texts.left).foregroundStyle(BurnTheme.muted))
            .monospacedDigit().fixedSize()
        }
      }
      .font(.system(size: 13)).lineLimit(1)
      if texts.ended == nil {
        ShareBar(value: left / 100, tint: BurnTheme.quotaTone(scopedLimitTone(left)), height: 6)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

/// How the 5-hour session is shown, as `idleSession` and `sessionless` on Windows (quota.ts).
/// `idle`: untouched, shown full until the first message (`IdleSessionCard`). `sessionless`: a
/// monthly quota (Codex Free) or a plan without a 5-hour session (Claude Ultra) shows its long
/// window alone, across the row.
struct QuotaSessionLayout: Equatable {
  let idle: Bool
  let sessionless: Bool
}

/// Windows reads the session from the last response; the Mac keeps only used sessions, so no
/// session is under way when none was read before its reset, no reset is to come and the account
/// meter shows no use. Without a live reading a session may have started since: not idle then.
func quotaSessionLayout(
  session: Forecast?, sessionReset: Date?, meterUse: Double?, live: Bool, monthly: Bool,
  noSession: Bool, now: Date
) -> QuotaSessionLayout {
  let none =
    session == nil && !(sessionReset.map { $0 > now } ?? false) && (meterUse ?? 0) <= 0
  return QuotaSessionLayout(idle: none && live, sessionless: none && (monthly || noSession))
}

/// The single sentence that says whether both limits last until they reset.
struct ClaudeVerdict: Equatable {
  let atRisk: Bool
  let headline: String
  let detail: String
  /// The reading is no longer live: a grey banner, the figures and forecast may be out of date.
  var stale = false
  /// Something will be lost but is not yet: a yellow banner with a clock, as Windows' warnings.
  var warning = false
}

/// The grey banner of the Windows app when the quota is no longer live: when it was read, then
/// why the last read failed, or that the next read updates it.
func quotaStaleVerdict(observedAt: Date, now: Date, failure: String?) -> ClaudeVerdict {
  let age = now.timeIntervalSince(observedAt)
  let clock = observedAt.formatted(
    age > 12 * 3_600
      ? .appDateTime.weekday(.abbreviated).hour().minute() : .appDateTime.hour().minute())
  let cause = failure.map { $0.hasSuffix(".") ? $0 : $0 + "." }
  return ClaudeVerdict(
    atRisk: false, headline: tr("No longer live.", "Plus en direct."),
    detail: tr(
      "Read at \(clock) · \(quotaDurationLabel(age)) ago. ",
      "Relevé de \(clock) · il y a \(quotaDurationLabel(age)). ")
      + (cause.map { tr("Last read failed: ", "Dernière lecture ratée : ") + $0 }
        ?? tr(
          "The figures and the projection will update with the next read.",
          "Les chiffres et la projection seront remis à jour à la prochaine lecture.")),
    stale: true)
}

/// When renewal is allowed, the CLI renews an expired Claude Code token itself; this verdict
/// means Anthropic refused the refresh token, so only `/login` in `claude` recovers.
func claudeSignInExpiredVerdict() -> ClaudeVerdict {
  ClaudeVerdict(
    atRisk: true, headline: tr("Claude Code sign-in expired.", "Connexion Claude Code expirée."),
    detail: tr(
      "Anthropic refused to renew the sign-in. Run claude in Terminal and use /login. Showing the last saved readings.",
      "Anthropic a refusé de renouveler la connexion. Lancez claude dans le Terminal puis /login. Les derniers relevés enregistrés restent affichés."
    ))
}

/// Session run-outs come first because they lock you out soonest. The weekly or monthly banners
/// are the Windows app's (`QuotaSection`): when the limit will be reached and the pace that lasts,
/// or what will be left at the reset and how much can be used per day.
func claudeVerdict(
  session: Forecast?, weekly: Forecast?, now: Date, monthly: Bool = false
) -> ClaudeVerdict? {
  if let session, let verdict = claudeRunOutVerdict(session, now: now) {
    return verdict
  }
  guard let weekly else { return nil }
  let reset = quotaBannerDay(weekly.reset, now: now)
  if weekly.remaining <= 0 {
    return ClaudeVerdict(
      atRisk: true,
      headline: monthly
        ? tr("Monthly limit reached.", "Limite mensuelle atteinte.")
        : tr("Weekly limit reached.", "Limite hebdomadaire atteinte."),
      detail: tr("It resets \(reset).", "Reset \(reset)."))
  }
  let pace = advisedPace(weekly)
  let perDay =
    percentText(pace.percent.formatted(.appNumber.precision(.fractionLength(1))))
    + tr("/day", "/jour")
  if weekly.projectedEnd < weekly.reset {
    let empty = quotaBannerDay(weekly.projectedEnd, now: now)
    return ClaudeVerdict(
      atRisk: true,
      headline: monthly
        ? tr(
          "The monthly limit will be reached ≈ \(empty).",
          "La limite mensuelle sera atteinte ≈ \(empty).")
        : tr(
          "The weekly limit will be reached ≈ \(empty).",
          "La limite hebdomadaire sera atteinte ≈ \(empty)."),
      detail: pace.perDay
        ? tr(
          "Stay under \(perDay) to last until the reset (\(reset)).",
          "Restez sous \(perDay) pour tenir jusqu'au reset (\(reset)).")
        : tr(
          "\(wholePercent(pace.percent)) left to last until the reset (\(reset)).",
          "Il reste \(wholePercent(pace.percent)) pour tenir jusqu'au reset (\(reset))."))
  }
  // As on Windows, on track only says what a projection shows: none yet right after a reset, and
  // less than half a point left at the reset is no longer on track.
  guard weekly.projectedUse != nil, weekly.projectedRemaining >= 0.5 else { return nil }
  return ClaudeVerdict(
    atRisk: false, headline: tr("On track.", "Dans les temps."),
    detail: tr(
      "At the current pace, ≈ \(wholePercent(weekly.projectedRemaining)) will be left at the reset (\(reset)).",
      "Au rythme actuel, il restera ≈ \(wholePercent(weekly.projectedRemaining)) au reset (\(reset))."
    )
      + (pace.perDay
        ? tr(" You can use up to \(perDay).", " Vous pouvez monter jusqu'à \(perDay).") : ""))
}

/// As `formatDay` in the Windows app: six days away or more, a weekday alone would read as the
/// coming one, so the date is added.
func quotaBannerDay(_ date: Date, now: Date) -> String {
  let style = Date.FormatStyle.appDateTime.weekday(.abbreviated).hour().minute()
  return date.formatted(
    abs(date.timeIntervalSince(now)) >= 6 * 86_400 ? style.day(.twoDigits).month(.twoDigits) : style
  )
}

/// The account meter's session use when it has no reset, which still says a session is under
/// way. A session lasts five hours, so an older meter says nothing of the current one.
func sessionMeterUse(_ account: ClaudeAccount?, now: Date) -> Double? {
  guard let account, account.sessionResetsAtMs == nil,
    let observed = claudeDate(account.observedAtMs), now.timeIntervalSince(observed) < 5 * 3_600
  else { return nil }
  return account.sessionUsedPercent
}

private func wholePercent(_ value: Double) -> String {
  percentText(value.formatted(.appNumber.precision(.fractionLength(0))))
}

private func claudeRunOutVerdict(_ forecast: Forecast, now: Date) -> ClaudeVerdict? {
  let reset = quotaChartEdgeLabel(forecast.reset, isStart: false, forecast: forecast)
  if forecast.remaining <= 0 {
    return ClaudeVerdict(
      atRisk: true, headline: tr("Session reached.", "Session épuisée."),
      detail: tr("It resets \(reset).", "Reset \(reset)."))
  }
  guard forecast.projectedEnd < forecast.reset else { return nil }
  let empty = quotaChartEdgeLabel(forecast.projectedEnd, isStart: false, forecast: forecast)
  let left = max(60, forecast.reset.timeIntervalSince(max(now, forecast.observedAt)))
  let pace =
    forecast.duration <= 86_400
    ? tr(
      "Slow to \(quotaRateText(forecast.remaining / (left / 3_600)))/h",
      "Ralentissez à \(quotaRateText(forecast.remaining / (left / 3_600)))/h")
    : tr(
      "Keep under \(quotaRateText(forecast.remaining / (left / 86_400)))/day",
      "Restez sous \(quotaRateText(forecast.remaining / (left / 86_400)))/jour")
  return ClaudeVerdict(
    atRisk: true,
    headline: tr("Session runs out ≈ \(empty).", "La session sera épuisée ≈ \(empty)."),
    detail: tr(
      "\(pace) to last until the \(reset) reset.", "\(pace) pour tenir jusqu'au reset de \(reset).")
  )
}

private func quotaRateText(_ value: Double) -> String {
  percentText(value.formatted(.appNumber.precision(.fractionLength(0...1))))
}

struct ClaudeVerdictBanner: View {
  let verdict: ClaudeVerdict
  private var tone: Color {
    verdict.stale
      ? BurnTheme.muted
      : verdict.warning ? BurnTheme.warn : verdict.atRisk ? BurnTheme.behind : BurnTheme.ahead
  }
  private var symbol: String {
    verdict.stale || verdict.warning
      ? "clock" : verdict.atRisk ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
  }

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: symbol)
        .font(.system(size: 14)).foregroundStyle(tone)
      (Text(verdict.headline).fontWeight(.semibold).foregroundStyle(
        verdict.atRisk ? tone : BurnTheme.ink)
        + Text(" " + verdict.detail).foregroundStyle(BurnTheme.muted))
        .font(.system(size: 13)).monospacedDigit()
        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 14).padding(.vertical, 11)
    .background(tone.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .accessibilityElement(children: .combine)
  }
}

/// One limit: remaining share, pace delta, reset countdown and an until-reset chart.
/// Without a collected reading it falls back to the account meter and a plain bar.
/// ‹ › browse its closed cycles back to the oldest recorded, as the Windows window cards.
struct ClaudeLimitPanel: View {
  let title: String
  let forecast: Forecast?
  let samples: [QuotaSample]
  let now: Date
  let tint: Color
  var used: Double? = nil
  var resetsAt: Date? = nil
  /// The readings cannot update, so even a recent one is only the last known value.
  var stale = false
  /// A session that has not started: full, with nothing to chart until the first message.
  var idle = false
  /// Closed cycles, newest first.
  var cycles: [PastQuotaCycle] = []
  /// The end of the closed cycle shown; `nil` for the cycle under way.
  @State private var shownEnd: Date?

  private var shown: PastQuotaCycle? { cycles.first { $0.end == shownEnd } }
  private var older: PastQuotaCycle? {
    cycles.first { cycle in shown.map { cycle.end < $0.end } ?? true }
  }
  private var newer: PastQuotaCycle? {
    shown.flatMap { shown in cycles.last { $0.end > shown.end } }
  }

  private var reset: Date? { forecast?.reset ?? resetsAt }
  private var hasReset: Bool { reset.map { $0 <= now } ?? false }
  private var remaining: Double? {
    if let forecast { return forecast.remaining }
    if idle || hasReset { return 100 }
    return used.map { max(0, min(100, 100 - $0)) }
  }
  private var paceDelta: Double? {
    guard let forecast else { return nil }
    return quotaChartReading(
      at: forecast.observedAt, samples: samples, forecast: forecast, range: .rte
    ).paceDelta
  }
  private var atRisk: Bool {
    forecast.map { $0.remaining <= 0 || $0.projectedEnd < $0.reset } ?? false
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if let shown { pastCycle(shown) } else { currentCycle }
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(BurnTheme.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(
          atRisk && shown == nil ? BurnTheme.behind.opacity(0.28) : BurnTheme.cardStroke)
    )
  }

  private func titleRow(stale: Bool, trailing: some View) -> some View {
    HStack(spacing: 6) {
      Text(title.uppercased())
        .font(.system(size: 11, weight: .semibold)).tracking(0.6)
        .foregroundStyle(BurnTheme.muted).lineLimit(1).fixedSize()
      if stale {
        Image(systemName: "clock.badge.exclamationmark")
          .font(.system(size: 11)).foregroundStyle(.orange)
          .burnTip(lastKnownReadingText)
          .accessibilityLabel(
            tr(
              "Last known reading; update pending", "Dernier relevé connu ; mise à jour en attente")
          )
      }
      navigation
      Spacer(minLength: 8)
      trailing
    }
  }

  @ViewBuilder private var navigation: some View {
    if !cycles.isEmpty {
      HStack(spacing: 0) {
        navigationButton(
          "chevron.left", label: tr("Previous window", "Fenêtre précédente"), enabled: older != nil
        ) {
          shownEnd = older?.end
        }
        navigationButton(
          "chevron.right", label: tr("Next window", "Fenêtre suivante"), enabled: shown != nil
        ) {
          shownEnd = newer?.end
        }
        if shown != nil {
          Button(tr("Current", "Actuelle")) { shownEnd = nil }
            .buttonStyle(.borderless).font(.system(size: 11, weight: .semibold))
            .padding(.leading, 4)
        }
      }
    }
  }

  private func navigationButton(
    _ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 10, weight: .bold))
        .frame(width: 18, height: 18).contentShape(Rectangle())
    }
    .buttonStyle(.borderless).disabled(!enabled)
    .burnTip(label).accessibilityLabel(label)
  }

  /// A closed cycle as recorded: its dates, what was left at its last reading, and its curve.
  @ViewBuilder private func pastCycle(_ cycle: PastQuotaCycle) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      // The dates on their own line: beside the title and the arrows they would not fit.
      VStack(alignment: .leading, spacing: 4) {
        titleRow(stale: false, trailing: EmptyView())
        Text(pastCycleRangeText(cycle, now: now))
          .font(.system(size: 12)).foregroundStyle(BurnTheme.muted).monospacedDigit()
          .lineLimit(1).minimumScaleFactor(0.8)
      }
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(quotaPercentText(cycle.forecast.remaining))
          .font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
        Text(tr("left at the last reading", "restants au dernier relevé")).font(.system(size: 14))
          .foregroundStyle(BurnTheme.muted)
      }
      .lineLimit(1).minimumScaleFactor(0.7)
      .accessibilityElement(children: .combine)
    }
    QuotaChart(
      forecast: cycle.forecast, samples: cycle.samples, color: tint, range: .rte, now: cycle.end,
      height: 150, idleBadge: false, minimal: true, past: true)
  }

  @ViewBuilder private var currentCycle: some View {
    VStack(alignment: .leading, spacing: 10) {
      titleRow(
        stale: stale || forecast.map({ !$0.isFresh(at: now) }) == true, trailing: resetText)
      HStack(alignment: .center, spacing: 8) {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(remaining.map(quotaPercentText) ?? "—")
            .font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
            .contentTransition(.numericText()).animation(.snappy, value: remaining)
            // As Windows' idle card: the full share is a default, not a reading.
            .opacity(idle && forecast == nil ? 0.55 : 1)
          Text(tr("left", "restants")).font(.system(size: 14)).foregroundStyle(BurnTheme.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(tr("\(title) remaining", "\(title) restant"))
        Spacer(minLength: 8)
        if let paceDelta { ClaudePaceBadge(delta: paceDelta) }
      }
    }
    if let forecast {
      QuotaChart(
        forecast: forecast, samples: samples, color: tint, range: .rte, now: now,
        height: 150, idleBadge: false, minimal: true)
    } else if idle {
      IdleQuotaChart(
        note: tr("Starts with your first message.", "Démarre dès votre premier message."))
    } else {
      placeholder
    }
  }

  @ViewBuilder private var resetText: some View {
    if idle, forecast == nil {
      Text(tr("No session running", "Pas de session en cours"))
        .font(.system(size: 12)).foregroundStyle(BurnTheme.muted).lineLimit(1).fixedSize()
    } else if let reset {
      Group {
        if hasReset {
          Text("Reset")
        } else {
          Text(tr("Resets in ", "Reset dans "))
            + Text(quotaDurationLabel(reset.timeIntervalSince(now)))
            .fontWeight(.semibold).foregroundStyle(BurnTheme.ink)
        }
      }
      .font(.system(size: 12)).foregroundStyle(BurnTheme.muted).monospacedDigit()
      .lineLimit(1).fixedSize()
      .burnTip(tr("Resets ", "Reset ") + quotaDateCompact(reset))
    }
  }

  private var placeholder: some View {
    VStack(alignment: .leading, spacing: 10) {
      Spacer(minLength: 0)
      if let remaining { ShareBar(value: remaining / 100, tint: tint, height: 6) }
      Text(
        hasReset
          ? tr(
            "Limit reset. A new window starts with your next request.",
            "Limite remise à zéro. Une nouvelle fenêtre démarre à votre prochaine requête.")
          : tr(
            "The chart appears after the next live reading.",
            "Le graphique apparaît après le prochain relevé en direct.")
      )
      .font(.system(size: 11)).foregroundStyle(BurnTheme.muted)
      Spacer(minLength: 0)
    }
    .frame(height: 150)
  }
}

/// "+10 pts ahead" / "−18 pts behind": remaining minus even pace, in percentage points.
struct ClaudePaceBadge: View {
  let delta: Double
  private var tone: Color { delta < -0.05 ? BurnTheme.behind : BurnTheme.ahead }

  var body: some View {
    Text(claudePaceText(delta))
      .font(.system(size: 12, weight: .semibold)).monospacedDigit()
      .foregroundStyle(tone)
      .padding(.horizontal, 8).padding(.vertical, 4)
      .background(tone.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
      .fixedSize()
      .burnTip(
        tr(
          "Remaining now minus an even pace until reset.",
          "Restant actuel moins un rythme régulier jusqu'au reset."))
  }
}

func claudePaceText(_ delta: Double) -> String {
  if abs(delta) < 0.05 { return tr("On pace", "Au rythme") }
  let magnitude = abs(delta).formatted(.appNumber.precision(.fractionLength(0...1)))
  return delta > 0
    ? tr("+\(magnitude) pts ahead", "+\(magnitude) pts d'avance")
    : tr("−\(magnitude) pts behind", "−\(magnitude) pts de retard")
}

/// Extra usage: title, optional detail, a thin bar and the value.
struct ClaudeMeterRow: View {
  let title: String
  let used: Double?
  var tint: Color = BurnTheme.radar
  var value: String? = nil
  var detail: String? = nil

  private var remaining: Double? { used.map { max(0, min(100, 100 - $0)) } }

  var body: some View {
    HStack(spacing: 16) {
      Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize()
      if let detail {
        Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
      }
      Group {
        if let remaining {
          ShareBar(
            value: remaining / 100, tint: remaining < 15 ? BurnTheme.behind : tint, height: 6)
        } else {
          Spacer(minLength: 0)
        }
      }
      .frame(minWidth: 48, maxWidth: .infinity)
      .layoutPriority(-1)
      Group {
        if let value {
          Text(value).fontWeight(.semibold).foregroundStyle(BurnTheme.ink)
        } else {
          Text(remaining.map(quotaPercentText) ?? "—").fontWeight(.semibold)
            .foregroundStyle(BurnTheme.ink)
            + Text(tr(" left", " restants")).foregroundStyle(BurnTheme.muted)
        }
      }
      .font(.system(size: 13)).monospacedDigit()
      .lineLimit(1).fixedSize()
    }
    .accessibilityElement(children: .combine)
  }
}

/// The texts of a model-scoped limit's row, as Windows' (`scopedWeekly`, `scopedAge`, `resetIn`,
/// `percentLeft`, `cycleEnded`): what is left as a whole number, as Windows' `toFixed(0)`.
struct ScopedLimitTexts: Equatable {
  let name: String
  let age: String?
  let reset: String?
  let percent: String
  let left: String
  /// Said instead of the reset and what is left, once the limit is past its reset.
  let ended: String?

  init(_ window: ClaudeScopedLimit, observedAtMs: Double?, now: Date) {
    name = window.name + tr(" · weekly", " · hebdomadaire")
    age = scopedReadingAge(observedAtMs: observedAtMs, now: now).map {
      tr(" · read \(formatAge($0)) ago", " · relevé il y a \(formatAge($0))")
    }
    reset = claudeDate(window.resetsAtMs).map {
      tr("Resets in ", "Reset dans ") + quotaDurationLabel($0.timeIntervalSince(now)) + " · "
    }
    // Bounded before it is made whole: a value far out of 0 to 100 would not fit an Int.
    percent = percentText(
      String(Int(min(1_000, max(0, 100 - (window.usedPercent ?? 0))).rounded())))
    left = tr(" left", " restants")
    ended =
      scopedLimitEnded(window, now: now)
      ? tr("Cycle ended · waiting for a new reading", "Cycle terminé · nouveau relevé attendu")
      : nil
  }
}

/// A model-scoped limit's bar colour, as Windows' `trayTone`: 20% left or less red, 50% or less
/// orange, green above.
func scopedLimitTone(_ remaining: Double) -> QuotaPillTone {
  remaining <= 20 ? .bad : remaining <= 50 ? .mid : .ok
}

/// A model-scoped limit past its reset: the percentage read before is no longer the account's.
func scopedLimitEnded(_ window: ClaudeScopedLimit, now: Date) -> Bool {
  claudeDate(window.resetsAtMs).map { $0 <= now } ?? false
}

/// The age of the account reading, said once it is over five minutes, as on Windows.
func scopedReadingAge(observedAtMs: Double?, now: Date) -> TimeInterval? {
  guard let read = claudeDate(observedAtMs) else { return nil }
  let age = now.timeIntervalSince(read)
  return age > 5 * 60 ? age : nil
}

func claudeDate(_ milliseconds: Double?) -> Date? {
  milliseconds.map { Date(timeIntervalSince1970: $0 / 1000) }
}

/// Extra usage is noise until it is switched on or has actually been spent.
func showsExtra(_ account: ClaudeAccount) -> Bool {
  account.extraEnabled == true || (account.extraUsedUSD ?? 0) > 0
}

func extraUsedPercent(_ account: ClaudeAccount) -> Double? {
  if let used = account.extraUsedPercent { return max(0, min(100, used)) }
  guard let used = account.extraUsedUSD, let limit = account.extraLimitUSD, limit > 0 else {
    return nil
  }
  return max(0, min(100, used / limit * 100))
}

func extraRemaining(_ account: ClaudeAccount, used: Double) -> String {
  account.extraLimitUSD.map { currency(max(0, $0 - used)) + tr(" left", " restants") }
    ?? currency(used) + tr(" used", " utilisés")
}

/// A closed quota cycle as recorded: its window, its readings and its last reading.
struct PastQuotaCycle: Identifiable {
  let start: Date
  let end: Date
  let samples: [QuotaSample]
  let last: QuotaReading
  var id: Date { end }
  /// The cycle as it stood at its last reading, for the chart and the remaining share.
  var forecast: Forecast { Forecast(window: last.window, observedAt: last.date) }
}

/// The closed cycles of one window, newest first, as `pastCycles` in the Windows app: those that
/// ended two minutes or more before `before` (the end of the cycle under way, or now without
/// one), and that used something. Readings whose window starts within five minutes of the
/// cycle's first one share it, as `cycleConsistentReadings` groups them.
func pastQuotaCycles(_ readings: [QuotaReading], before: Date) -> [PastQuotaCycle] {
  var groups: [[QuotaReading]] = []
  for reading in readings {
    if let first = groups.last?.first,
      abs(reading.windowStart.timeIntervalSince(first.windowStart)) <= 300
    {
      groups[groups.count - 1].append(reading)
    } else {
      groups.append([reading])
    }
  }
  return groups.reversed().compactMap { group in
    guard let first = group.first, let last = group.last,
      group.contains(where: { $0.window.usedPercent > 0 })
    else { return nil }
    let end = first.windowStart.addingTimeInterval(max(1, last.window.windowMinutes * 60))
    guard end < before.addingTimeInterval(-120) else { return nil }
    return PastQuotaCycle(
      start: first.windowStart, end: end,
      samples: group.map { QuotaSample(date: $0.date, remaining: 100 - $0.window.usedPercent) },
      last: last)
  }
}

/// "Mon 01/12, 09:00 → Mon 08/12, 09:00" for a week; "Mon 14:00 → 19:00" for a session, its day
/// written twice when it ran past midnight, with the date once it is six days old, as Windows.
func pastCycleRangeText(_ cycle: PastQuotaCycle, now: Date) -> String {
  let clock = Date.FormatStyle.appDateTime.hour().minute()
  if cycle.end.timeIntervalSince(cycle.start) > 86_400 {
    let style = clock.weekday(.abbreviated).day(.twoDigits).month(.twoDigits)
    return cycle.start.formatted(style) + " → " + cycle.end.formatted(style)
  }
  func day(_ date: Date) -> String {
    let style = clock.weekday(.abbreviated)
    return abs(date.timeIntervalSince(now)) >= 6 * 86_400
      ? date.formatted(style.day(.twoDigits).month(.twoDigits)) : date.formatted(style)
  }
  let sameDay = Calendar.current.isDate(cycle.start, inSameDayAs: cycle.end)
  return day(cycle.start) + " → " + (sameDay ? cycle.end.formatted(clock) : day(cycle.end))
}

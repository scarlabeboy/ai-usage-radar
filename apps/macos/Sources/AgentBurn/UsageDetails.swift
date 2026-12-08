import Charts
import SwiftUI

struct SpendMetric: View {
  let title: String
  let value: String
  var detail = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(BurnTheme.muted)
      Text(value).font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.7)
        .contentTransition(.numericText()).animation(.snappy, value: value)
      if !detail.isEmpty { Text(detail).font(.system(size: 11)).foregroundStyle(BurnTheme.muted) }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct QuotaSummary: View {
  let forecast: Forecast
  let samples: [QuotaSample]
  let now: Date
  var stale = false
  var staleHelp: String?
  var compact = false
  var availableResets: Int? = nil
  var rates: QuotaBlendRates? = nil
  var style = QuotaMeterStyle.weekly
  private var muted: Color { compact ? BurnTheme.quotaMuted : BurnTheme.muted }
  private var reading: QuotaChartReading {
    quotaChartReading(at: forecast.observedAt, samples: samples, forecast: forecast, range: .rte)
  }
  private var paceText: String? { quotaChartDeltaText(reading.paceDelta) }
  private var paceColor: Color {
    reading.paceDelta.map { $0 < -0.05 ? BurnTheme.behind : BurnTheme.ahead } ?? muted
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if !compact { title }
      if compact { compactHero } else { hero }
      if !compact { facts }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var title: some View {
    HStack(spacing: 6) {
      Text(style.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
      if stale { staleMark }
    }
  }

  private var hero: some View {
    VStack(alignment: .leading, spacing: 9) {
      remainingLabel
      if let paceText {
        StatusBadge(text: paceText, color: paceColor)
          .burnTip(
            tr(
              "Recorded remaining minus even pace at the latest reading.",
              "Restant relevé moins un rythme régulier, au dernier relevé."))
      }
      remainingBar
    }
  }

  private var compactHero: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .top, spacing: 12) {
        remainingLabel
        Spacer(minLength: 8)
        VStack(alignment: .trailing, spacing: 6) {
          if let paceText {
            StatusBadge(text: paceText, color: paceColor)
              .burnTip(
                tr(
                  "Recorded remaining minus even pace at the latest reading.",
                  "Restant relevé moins un rythme régulier, au dernier relevé."))
          }
          Text("\(style.resetTitle) \(quotaTimeLeft(forecast, now: now))")
            .font(.system(size: 12))
            .foregroundStyle(muted)
            .lineLimit(1)
          Text(quotaDateCompact(forecast.reset))
            .font(.system(size: 12))
            .foregroundStyle(muted)
            .monospacedDigit()
            .lineLimit(1)
            .burnTip(style.resetHelp)
          if let availableResets {
            Text(availableResets == 1 ? "1 reset" : "\(availableResets) resets")
              .font(.system(size: 12, weight: .medium))
              .foregroundStyle(BurnTheme.ink)
              .lineLimit(1)
              .burnTip(
                tr(
                  "Codex rate-limit resets you can redeem now.",
                  "Resets de limite Codex utilisables maintenant."))
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(style.resetTitle)
        .accessibilityValue(
          "\(quotaTimeLeft(forecast, now: now)). \(quotaDateCompact(forecast.reset))")
      }
      remainingBar
    }
  }

  private var remainingLabel: some View {
    VStack(alignment: .leading, spacing: 2) {
      if compact {
        HStack(spacing: 6) {
          Text(style.remainingCaption).font(.system(size: 12)).foregroundStyle(muted).lineLimit(1)
          if stale { staleMark }
        }
      }
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(quotaChartPercentLabel(forecast.remaining))
          .font(.system(size: compact ? 44 : 38, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .contentTransition(.numericText())
          .animation(.snappy, value: forecast.remaining)
          .foregroundStyle(BurnTheme.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        if !compact {
          Text(tr("remaining", "restants")).font(.system(size: 13)).foregroundStyle(muted)
            .fixedSize()
        }
      }
    }
    .burnTip(
      tr("Updated ", "Mis à jour le ")
        + forecast.observedAt.formatted(
          .appDateTime.month(.abbreviated).day().hour().minute().second())
    )
    .accessibilityElement(children: .combine)
    .accessibilityLabel(tr("Remaining quota", "Quota restant"))
    .accessibilityValue(quotaChartPercentLabel(forecast.remaining))
  }

  @ViewBuilder private var staleMark: some View {
    Image(systemName: "clock.badge.exclamationmark")
      .foregroundStyle(.orange)
      .burnTip(staleHelp ?? lastKnownReadingText)
      .accessibilityLabel(
        tr("Last known quota; update pending", "Dernier quota connu ; mise à jour en attente"))
  }

  /// Weekday reads faster than a date inside one window; beyond six days it would be ambiguous.
  private var resetDetail: String {
    forecast.reset.timeIntervalSince(now) < 6 * 86_400
      ? forecast.reset.formatted(.appDateTime.weekday(.abbreviated).hour().minute())
      : quotaDayLabel(forecast.reset)
  }

  private var facts: some View {
    VStack(spacing: 8) {
      row(
        style.resetTitle, quotaTimeLeft(forecast, now: now),
        detail: resetDetail,
        help: "\(style.resetHelp) \(quotaDateText(forecast.reset)).")
      row(
        tr("Used", "Utilisé"),
        "\(percentText(quotaUsedPercent(forecast).formatted(.appNumber.precision(.fractionLength(1)))))",
        detail: tr("since ", "depuis le ") + quotaDayLabel(forecast.start),
        help: style.usedHelp
      )
      row(
        tr("Daily", "Par jour"),
        percentText(forecast.dailyAllowance.formatted(.appNumber.precision(.fractionLength(1))))
          + tr("\u{00A0}/ day", "\u{00A0}/ jour"),
        help: tr(
          "Remaining quota divided by the time until reset.",
          "Quota restant divisé par le temps jusqu'au reset."))
      if let dollars = quotaDollarsPerPercentLabel(rates?.dollarsPerPercent) {
        row(
          tr("Avg $ / %", "$ moyen / %"), dollars,
          detail: quotaTokensPerUnitLabel(rates?.tokensPerDollar, unit: "$"),
          help:
            tr(
              "API-equivalent spend this cycle divided by used quota percent. Tokens / $ uses logged tokens for the same days, or the last 30 days of model usage when cycle tokens are missing.",
              "Dépense équivalente API de ce cycle divisée par la part de quota utilisée. Tokens / $ prend les tokens journalisés des mêmes jours, ou les 30 derniers jours d'usage des modèles si ceux du cycle manquent."
            )
        )
      } else if let tokensPer = quotaTokensPerUnitLabel(rates?.tokensPerDollar, unit: "$") {
        row(
          tr("Avg tokens / $", "Tokens moyens / $"), tokensPer,
          help: tr(
            "Logged tokens divided by API-equivalent spend.",
            "Tokens journalisés divisés par la dépense équivalente API."))
      }
      if let available = availableResets {
        row(
          "Resets", "\(available)",
          detail: tr("banked", "en stock"),
          help: tr(
            "Codex rate-limit resets you can redeem now.",
            "Resets de limite Codex utilisables maintenant."))
      }
    }
    .padding(.horizontal, 10).padding(.vertical, 9)
    .background(BurnTheme.hover, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
  }

  private var remainingBar: some View {
    ShareBar(value: forecast.remaining / 100, tint: paceColor, height: 5)
  }

  private func row(_ title: String, _ value: String, detail: String? = nil, help: String)
    -> some View
  {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Text(title).foregroundStyle(muted).lineLimit(1).fixedSize()
      Spacer(minLength: 6)
      Text(value)
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
      if let detail {
        Text(detail)
          .font(.system(size: 11))
          .foregroundStyle(muted)
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .allowsTightening(true)
      }
    }
    .font(.system(size: 12))
    .burnTip(help)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(title)
    .accessibilityValue(detail.map { "\(value). \($0)" } ?? value)
  }
}

struct DailySpendChart: View {
  let title: String
  let days: [DailyUsage]
  var color = BurnTheme.accent
  var scope: Binding<CursorModelScope>? = nil
  var domain: ClosedRange<Date>? = nil
  var showsGranularity = true
  @State private var selected: Date?
  @State private var granularityOverride: SpendGranularity?
  @State private var plotWidth: CGFloat = 0
  private var points: [(date: Date, usage: DailyUsage)] {
    days.compactMap { usage in
      guard let date = usageDayDate(usage.date) else { return nil }
      return (date, usage)
    }
  }
  private var scale: ClosedRange<Date> {
    if let domain { return domain }
    if let first = points.first?.date, let last = points.last?.date, first <= last {
      return first...last
    }
    let today = Calendar(identifier: .gregorian).startOfDay(for: .now)
    return today...today
  }
  private var plotDomain: ClosedRange<Date> {
    spendPlotDomain(scale, granularity: effective, calendar: spendCalendar())
  }
  private var barWidth: MarkDimension {
    let slots = spendSlotCount(plotDomain, granularity: effective, calendar: spendCalendar())
    return chartBarWidth(plotWidth: plotWidth, slots: slots).map { .fixed($0) } ?? .automatic
  }
  private var spanDays: Int { spendSpanDays(lower: scale.lowerBound, upper: scale.upperBound) }
  private var effective: SpendGranularity {
    guard showsGranularity else { return .daily }
    return granularityOverride ?? spendGranularityAuto(spanDays: spanDays)
  }
  private var granularityBinding: Binding<SpendGranularity> {
    Binding(get: { effective }, set: { granularityOverride = $0 })
  }
  private var buckets: [(date: Date, end: Date, usage: DailyUsage)] {
    let calendar = spendCalendar()
    return bucketDailyUsage(days, granularity: effective, calendar: calendar).compactMap { usage in
      guard let start = usageDayDate(usage.date) else { return nil }
      return (
        start, spendBucketEnd(start: start, granularity: effective, calendar: calendar), usage
      )
    }
  }
  private var headerTitle: String { showsGranularity ? tr("Spend", "Dépense") : title }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        SectionLabel(title: headerTitle, detail: tr("API-equivalent USD", "USD équivalent API"))
        Spacer()
        if showsGranularity {
          Picker(tr("Granularity", "Granularité"), selection: granularityBinding) {
            ForEach(SpendGranularity.allCases) { option in
              Text(option.label).tag(option)
            }
          }
          .pickerStyle(.segmented)
          .frame(width: 220)
          .labelsHidden()
          .accessibilityLabel(tr("Spend granularity", "Granularité de la dépense"))
        }
        if let scope {
          Picker(tr("Models", "Modèles"), selection: scope) {
            ForEach(CursorModelScope.allCases) { option in
              Text(option.label).tag(option)
            }
          }
          .pickerStyle(.segmented)
          .frame(maxWidth: 240)
          .labelsHidden()
          .accessibilityLabel(tr("Daily spend models", "Modèles de la dépense quotidienne"))
        }
      }
      Chart {
        ForEach(buckets, id: \.usage.id) { bucket in
          BarMark(
            x: .value("Day", bucket.date, unit: effective.unit, calendar: spendCalendar()),
            y: .value("Usage", bucket.usage.cost),
            width: barWidth
          )
          .foregroundStyle(color).cornerRadius(3)
          .accessibilityLabel(bucket.usage.date).accessibilityValue(currency(bucket.usage.cost))
        }
        if let selected {
          RuleMark(x: .value("Day", selected)).foregroundStyle(.secondary.opacity(0.4))
        }
      }
      .chartXSelection(value: $selected)
      .chartXScale(domain: plotDomain)
      .readingPlotWidth(
        $plotWidth,
        axisLabels: spendAxisLabels(
          in: plotDomain, granularity: effective, calendar: spendCalendar()
        ).map { ($0.middle, $0.text(effective)) }, labelColor: BurnTheme.muted
      )
      .chartYAxis {
        AxisMarks(position: .leading) { _ in
          AxisGridLine().foregroundStyle(BurnTheme.line)
          AxisValueLabel().foregroundStyle(BurnTheme.muted)
        }
      }
      .chartXAxis {
        // Keeps the row of the labels, which `readingPlotWidth` draws centred on their bars.
        AxisMarks(values: [plotDomain.lowerBound]) { _ in
          AxisValueLabel { Text("0").foregroundStyle(.clear).accessibilityHidden(true) }
        }
      }
      .frame(height: 150)
      .id(
        "\(showsGranularity)-\(effective.rawValue)-\(scale.lowerBound.formatted())-\(scale.upperBound.formatted())"
      )
    }
  }
}

struct HarnessSpendDetails: View {
  let report: HarnessReport
  var body: some View {
    VStack(alignment: .leading, spacing: 26) {
      if !report.daily.isEmpty {
        DailySpendChart(
          title: tr("Daily usage · current cycle", "Usage quotidien · cycle en cours"),
          days: report.daily,
          color: BurnTheme.color(for: report.agent))
      }
      if let mix = report.spendMix, !mix.isEmpty {
        VStack(alignment: .leading, spacing: 14) {
          SectionLabel(
            title: tr("Spend by token type", "Dépense par type de token"),
            detail: tr("Past 30 days", "30 derniers jours"))
          ForEach(mix) { category in
            HStack {
              Text(category.label.capitalized).frame(maxWidth: .infinity, alignment: .leading)
              Text(tokens(category.tokens)).foregroundStyle(BurnTheme.muted).frame(
                width: 85, alignment: .trailing)
              Text(
                "\(percentText(category.costPercent.formatted(.appNumber.precision(.fractionLength(1)))))"
              )
              .foregroundStyle(BurnTheme.muted).frame(width: 60, alignment: .trailing)
              Text(currency(category.costUSD)).frame(width: 90, alignment: .trailing)
            }.font(.system(size: 12)).monospacedDigit()
          }
        }
      }
      if let trend = report.weeklyTrend, !trend.isEmpty {
        DailySpendChart(
          title: tr("Weekly trend", "Tendance hebdomadaire"),
          days: trend.map { DailyUsage(date: $0.weekStart, cost: $0.cost) },
          color: BurnTheme.color(for: report.agent), showsGranularity: false)
      }
      if let estimate = report.estimate {
        VStack(alignment: .leading, spacing: 14) {
          SectionLabel(
            title: tr("Quota value estimate", "Estimation de la valeur du quota"),
            detail: tr("Based on current cycle", "D'après le cycle en cours"))
          detail(
            tr("Full quota value", "Valeur du quota complet"), currency(estimate.fullQuotaValue))
          if let dollars = quotaDollarsPerPercentLabel(estimate.fullQuotaValue / 100) {
            detail(tr("Average $ / %", "Moyenne $ / %"), dollars)
          }
          detail(
            tr("Monthly quota value", "Valeur mensuelle du quota"), currency(estimate.monthlyValue))
          detail(
            tr("Projected quota consumption", "Consommation projetée du quota"),
            "\(percentText(estimate.projectedUsePercent.formatted(.appNumber.precision(.fractionLength(0)))))"
          )
          if let multiple = estimate.valueMultiple {
            detail(
              tr("Quota value / plan price", "Valeur du quota / prix du forfait"),
              "\(multiple.formatted(.appNumber.precision(.fractionLength(1))))×")
          }
        }
      }
      if let images = report.imageGenerations, report.agent == "codex" {
        VStack(alignment: .leading, spacing: 14) {
          SectionLabel(
            title: tr("Image generations", "Générations d'images"),
            detail: tr("Past 30 days", "30 derniers jours"))
          detail(tr("Generated images", "Images générées"), images.count.formatted(.appNumber))
          detail(
            tr("Estimated image cost", "Coût estimé des images"), currency(images.estimatedCost))
          Text(
            tr(
              "\(currency(images.pricePerImageEstimate)) per image estimate. Separate from token usage.",
              "Estimation : \(currency(images.pricePerImageEstimate)) par image. Compté à part des tokens."
            )
          )
          .font(.system(size: 11)).foregroundStyle(BurnTheme.muted)
        }
      }
    }
  }

  private func detail(_ title: String, _ value: String) -> some View {
    HStack {
      Text(title).foregroundStyle(BurnTheme.muted)
      Spacer()
      Text(value)
    }
    .font(.system(size: 12)).monospacedDigit()
  }
}

struct SourceUsageView: View {
  @Environment(UsageStore.self) private var store
  let agent: String
  var compact = false
  @State private var cursorScope = CursorModelScope.allModels
  private var usage: AgentUsage? { store.ownSummary?.agents.first { $0.agent == agent } }
  private var subscription: SubscriptionAgent? {
    store.ownSummary?.subscription?.agents.first { $0.agent == agent }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        HarnessIcon(agent: agent, size: 28)
        VStack(alignment: .leading, spacing: 2) {
          Text(harnessName(agent)).font(.system(size: 15, weight: .semibold))
          Text(subscription?.plan ?? tr("Harness usage", "Usage du harness")).font(
            .system(size: 11)
          ).foregroundStyle(
            BurnTheme.quotaMuted)
        }
        Spacer()
        PeriodPicker(width: 130).controlSize(.small)
      }
      .padding(.horizontal, 4)
      if let error = store.errors["summary"] { ReportNotice(message: error) }
      if let usage {
        if agent == "cursor", cursorHasPromotionalCredits(store.ownSummary?.cursorAccount),
          let forecast = store.forecast(for: "cursor")
        {
          VStack(alignment: .leading, spacing: 14) {
            QuotaSummary(
              forecast: forecast,
              samples: store.samples(
                for: "cursor", range: store.cursorQuotaChartRange, now: store.quotaCheckDate),
              now: store.quotaCheckDate,
              stale: !forecast.isFresh(at: store.quotaCheckDate)
                || store.quotaError(for: "cursor") != nil,
              staleHelp: store.quotaError(for: "cursor")
                ?? lastKnownReadingText,
              compact: compact,
              rates: store.blendRates(for: "cursor"),
              style: .promotionalCredits)
            QuotaChart(
              forecast: forecast,
              samples: store.samples(
                for: "cursor", range: store.cursorQuotaChartRange, now: store.quotaCheckDate),
              color: compact
                ? BurnTheme.quotaColor(for: "cursor") : BurnTheme.color(for: "cursor"),
              compact: compact, range: store.cursorQuotaChartRange, now: store.quotaCheckDate,
              resetLabel: QuotaMeterStyle.promotionalCredits.chartResetLabel)
          }
          .burnCard(padding: 14, radius: 12)
        } else if agent == "cursor" {
          CursorAccountView(account: store.ownSummary?.cursorAccount, plan: subscription)
        } else if agent == "claude" {
          ClaudeAccountView(account: store.ownSummary?.claudeAccount)
        }
        HStack(spacing: 10) {
          MetricTile(
            title: tr("Spend", "Dépense"), value: currency(usage.totalCost),
            detail: store.effectivePeriod.label + " · " + tr("API-equivalent", "équivalent API"),
            symbol: "spend",
            compact: true
          )
          .burnCard(padding: 12, radius: 12)
          MetricTile(
            title: "Tokens", value: tokens(usage.totalTokens),
            detail: tr("Input, output and cache", "Entrée, sortie et cache"),
            symbol: "tokens", tint: BurnTheme.tokens, compact: true
          )
          .burnCard(padding: 12, radius: 12)
          if !compact, let price = subscription?.pricePerMonth {
            MetricTile(
              title: tr("Monthly plan", "Forfait mensuel"), value: currency(price),
              detail: subscription?.plan ?? "",
              symbol: "subscription", tint: BurnTheme.subscription, compact: true
            )
            .burnCard(padding: 12, radius: 12)
          }
        }
        if let daily = usage.daily, !daily.isEmpty,
          !(compact && cursorHasPromotionalCredits(store.ownSummary?.cursorAccount))
        {
          DailySpendChart(
            title: tr("Daily usage", "Usage quotidien"),
            days: agent == "cursor" && !cursorHasPromotionalCredits(store.ownSummary?.cursorAccount)
              ? dailyUsage(daily, scope: cursorScope) : daily,
            color: BurnTheme.color(for: agent),
            scope: agent == "cursor"
              && !cursorHasPromotionalCredits(store.ownSummary?.cursorAccount)
              ? $cursorScope : nil,
            domain: store.ownChartDomain
          )
          .burnCard(padding: 14, radius: 12)
        }
        if let models = usage.models, !models.isEmpty {
          let shown =
            agent == "cursor" && !cursorHasPromotionalCredits(store.ownSummary?.cursorAccount)
            ? modelUsage(models, scope: cursorScope) : models
          VStack(alignment: .leading, spacing: 14) {
            SectionLabel(
              title: tr("Model breakdown", "Répartition par modèle"),
              detail: store.effectivePeriod.label)
            ForEach(Array(shown.prefix(compact ? 3 : shown.count))) { model in
              HStack {
                Text(model.model).lineLimit(1).burnTip(model.model)
                Spacer()
                Text(tokens(model.totalTokens)).foregroundStyle(BurnTheme.muted)
                Text(currency(model.totalCost)).frame(width: 90, alignment: .trailing)
              }.font(.system(size: 12)).monospacedDigit()
            }
          }
          .burnCard(padding: 14, radius: 12)
        }
        if !compact, let breakdown = usage.tokenBreakdown {
          VStack(alignment: .leading, spacing: 14) {
            SectionLabel(
              title: tr("Token breakdown", "Répartition des tokens"),
              detail: store.effectivePeriod.label)
            ForEach(
              [
                ("input", tr("Input", "Entrée")), ("output", tr("Output", "Sortie")),
                ("cacheWrite", tr("Cache write", "Écriture cache")),
                ("cacheRead", tr("Cache read", "Lecture cache")),
              ], id: \.0
            ) { key, label in
              HStack {
                Text(label).foregroundStyle(BurnTheme.muted)
                Spacer()
                Text(tokens(breakdown[key] ?? 0))
              }
              .font(.system(size: 12)).monospacedDigit()
            }
          }
          .burnCard(padding: 14, radius: 12)
        }
      } else {
        ReportNotice(
          message: store.isLoading
            ? tr("Reading harness usage…", "Lecture de l'usage du harness…")
            : agent == "cursor" && store.offline
              ? tr(
                "Cursor usage requires its dashboard connection. Turn off cached mode in Settings to load it.",
                "L'usage de Cursor demande la connexion à son tableau de bord. Désactivez le mode hors ligne dans les Réglages pour le charger."
              )
              : tr(
                "No usage found for this period. Choose a longer range and check that the harness is signed in.",
                "Aucun usage trouvé sur cette période. Choisissez une période plus longue et vérifiez que le harness est connecté."
              )
        )
      }
    }
  }
}

struct PeriodPicker: View {
  @Environment(UsageStore.self) private var store
  var width: CGFloat = 160
  var body: some View {
    @Bindable var store = store
    Picker(tr("Period", "Période"), selection: $store.period) {
      ForEach(UsagePeriod.allCases) { period in Text(period.label).tag(period) }
    }
    // Wider in French: "Depuis le jour du reset" is longer than any English period.
    .labelsHidden().frame(width: Lang.current == .fr ? width + 45 : width)
  }
}

struct QuotaChartRangePicker: View {
  @Binding var range: QuotaChartRange
  var width: CGFloat = 132
  var body: some View {
    Picker(tr("Quota chart range", "Plage du graphique de quota"), selection: $range) {
      ForEach(QuotaChartRange.allCases) { range in Text(range.label).tag(range) }
    }
    .labelsHidden()
    .pickerStyle(.menu)
    .controlSize(.small)
    // Wider in French: "Du reset à aujourd'hui" is longer than any English range.
    .frame(width: Lang.current == .fr ? width + 30 : width)
    .burnTip(
      tr(
        "Changes only the quota chart. Spend period stays independent.",
        "Ne change que le graphique de quota. La période des dépenses reste indépendante.")
    )
    .accessibilityLabel(tr("Quota chart range", "Plage du graphique de quota"))
  }
}

import Charts
import SwiftUI

/// The "Subscription economics, token costs and weekly trends" block of the Codex and Claude Code
/// pages, left unfinished upstream and not in the Windows app: hidden until it is redone.
private let showsSubscriptionEconomics = false

struct NativeUsageView: View {
  @Environment(UsageStore.self) private var store
  let agent: String?
  @State private var modelSearch = ""
  @State private var cursorScope = CursorModelScope.allModels
  private var own: AgentUsage? { store.summary?.agents.first { $0.agent == agent } }
  private var hasCursorCredits: Bool { cursorHasPromotionalCredits(store.summary?.cursorAccount) }
  private var models: [ModelUsage] {
    let all = agent == nil ? store.summary?.models ?? [] : own?.models ?? []
    return agent == "cursor" && !hasCursorCredits ? modelUsage(all, scope: cursorScope) : all
  }
  private var days: [DailyUsage] {
    let all = agent == nil ? store.summary?.daily ?? [] : own?.daily ?? []
    return agent == "cursor" && !hasCursorCredits ? dailyUsage(all, scope: cursorScope) : all
  }
  /// The harnesses the spend chart stacks. A harness page draws its own, as on Windows, so its
  /// bars have the same bubble and legend as the overview's; its days keep the Cursor model scope.
  private var chartSeries: [AgentUsage] {
    guard let agent else { return store.summary?.agents ?? [] }
    guard let own else { return [] }
    return [
      AgentUsage(
        agent: agent, totalCost: own.totalCost, totalTokens: own.totalTokens, models: nil,
        daily: days, tokenBreakdown: nil)
    ]
  }
  private var cost: Double {
    agent == nil ? store.summary?.totals.totalCost ?? 0 : own?.totalCost ?? 0
  }
  private var tokenCount: UInt64 {
    agent == nil ? store.summary?.totals.totalTokens ?? 0 : own?.totalTokens ?? 0
  }
  /// The detected plans: on the overview, Codex and Claude Code when used in the period (the
  /// CLI lists only harnesses with usage); on a harness page, its own.
  private var subscriptionRows: [(agent: String, plan: PlanProfile)] {
    (store.summary?.subscription?.agents ?? []).compactMap { entry in
      guard agent == nil ? ["codex", "claude"].contains(entry.agent) : entry.agent == agent
      else { return nil }
      if entry.agent == "claude", store.forecast(for: "claude") == nil { return nil }
      if let plan = planProfile(agent: entry.agent, plan: entry.plan, price: entry.pricePerMonth) {
        return (entry.agent, plan)
      }
      // A price set in the CLI's config without a plan name, shown as Windows does.
      return entry.pricePerMonth.map {
        (entry.agent, PlanProfile(label: tr("Unknown plan", "Forfait inconnu"), price: $0))
      }
    }
  }
  private var planInAccountHeader: Bool {
    switch agent {
    // Claude and Codex have their subscription card, Cursor its plan in the account header.
    case "claude", "codex", "cursor": true
    default: false
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      DeviceNotices(agent: agent)
      // As on Windows: the sign-in to renew at the top of its harness page, whatever the reading.
      if let agent, !store.deviceChoice.deviceOnly, let alert = store.shownSignInAlert(for: agent) {
        SignInNotice(alert: alert, now: store.quotaCheckDate)
      }
      if store.summary == nil, let error = store.errors["summary"] {
        ReportNotice(message: error)
      }
      if store.summary != nil {
        // Another device alone: costs and tokens only, no quota nor subscription.
        if !store.deviceChoice.deviceOnly { meters }
        statStrip
        if agent == nil, store.shownParts.count > 1 { DeviceSplit(parts: store.shownParts) }
        HStack(alignment: .top, spacing: 14) {
          ActivityChart(
            days: days, color: agent.map(BurnTheme.color) ?? BurnTheme.chart1,
            domain: store.chartDomain,
            scope: agent == "cursor" && !hasCursorCredits ? $cursorScope : nil,
            series: chartSeries
          )
          .frame(maxHeight: .infinity, alignment: .top)
          .burnCard()
          .frame(maxWidth: .infinity)
          // As on Windows, By harness never makes the row taller than the chart beside it: past
          // that, its list scrolls inside the card. The clear column takes the row's height.
          if agent == nil {
            Color.clear.frame(width: 290).frame(maxHeight: .infinity).overlay { harnessList }
          }
        }
        .fixedSize(horizontal: false, vertical: true)
        if store.hasPeriodDetails, let breakdown { tokenBreakdown(breakdown) }
        // Another computer's copy only holds its last full scan: no per-model detail of a period.
        if !store.shownDeviceSources.isEmpty, store.effectivePeriod != .all {
          Label(
            tr(
              "Models and token types of a period: the copies of another computer only keep its last full report.",
              "Modèles et types de tokens d'une période : les copies d'un autre ordinateur ne gardent que son dernier rapport complet."
            ),
            systemImage: "info.circle"
          )
          .font(.caption).foregroundStyle(.secondary)
        }
        if store.hasPeriodDetails { modelSection }
        // The model history recovered from this Mac's Cursor account, not another device's.
        if agent == "cursor", store.effectivePeriod == .all, !store.deviceChoice.deviceOnly,
          let recovered = store.recoveredCursor,
          let models = recovered.models
        {
          let snapshot =
            "\(recovered.daily?.first.map { dayKeyText($0.date) } ?? "") – \(recovered.daily?.last.map { dayKeyText($0.date) } ?? "")"
          DisclosureGroup(
            tr(
              "Recovered model history · \(modelCountText(models.count))",
              "Historique des modèles récupéré · \(modelCountText(models.count))")
          ) {
            VStack(alignment: .leading, spacing: 10) {
              Text(
                tr(
                  "Snapshot: \(snapshot). Current-cycle model data is shown above.",
                  "Instantané : \(snapshot). Les modèles du cycle en cours sont affichés plus haut."
                )
              )
              .font(.caption).foregroundStyle(.secondary)
              ModelUsageTable(
                models: models, total: recovered.totalCost, pricing: store.summary?.pricing)
            }.padding(.top, 12)
          }
          .font(.system(size: 13, weight: .semibold))
          .burnCard()
        }
        if showsSubscriptionEconomics, let agent, let report = store.reports[agent] {
          Group {
            DisclosureGroup(
              tr(
                "Subscription economics, token costs and weekly trends",
                "Rentabilité de l'abonnement, coût des tokens et tendance hebdomadaire")
            ) {
              VStack(alignment: .leading, spacing: 20) {
                HStack {
                  SpendMetric(
                    title: tr("Past 30 days", "30 derniers jours"),
                    value: currency(report.apiEquivalentPerMonth))
                  SpendMetric(
                    title: tr("Monthly plan", "Forfait mensuel"),
                    value: report.pricePerMonth.map(currency) ?? tr("Unavailable", "Indisponible"))
                  SpendMetric(
                    title: tr("Subscription value", "Valeur de l'abonnement"),
                    value: report.economics.map {
                      $0.valueMultiple.formatted(.appNumber.precision(.fractionLength(2))) + "×"
                    } ?? tr("Unavailable", "Indisponible"))
                }
                HarnessSpendDetails(report: report)
              }.padding(.top, 18)
            }.font(.system(size: 13, weight: .semibold))
          }
          .burnCard()
        }
        if !planInAccountHeader, !subscriptionRows.isEmpty {
          VStack(alignment: .leading, spacing: 12) {
            CardHeader(
              title: tr("Subscriptions", "Abonnements"), symbol: "subscription",
              tint: BurnTheme.subscription
            ) {
              Text(tr("Monthly plan prices", "Prix mensuels des forfaits"))
            }
            HStack(spacing: 10) {
              ForEach(subscriptionRows, id: \.agent) { row in
                HStack(spacing: 10) {
                  HarnessIcon(agent: row.agent, size: 24)
                  VStack(alignment: .leading, spacing: 2) {
                    Text(harnessName(row.agent)).font(.system(size: 12, weight: .medium))
                    Text(row.plan.label).font(.system(size: 11))
                      .foregroundStyle(.secondary)
                  }
                  Spacer(minLength: 8)
                  // As on Windows, a free plan says so by its name, without a price of 0.
                  if let price = row.plan.price, price > 0 {
                    Text(currency(price) + tr("/mo", "/mois"))
                      .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                  }
                }
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(
                  BurnTheme.hover, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
              }
            }
          }
          .burnCard()
        }
        HStack {
          Label(
            tr(
              "Spend is API-equivalent usage, not your subscription bill.",
              "La dépense affichée est un équivalent API, pas votre facture d'abonnement."),
            systemImage: "info.circle"
          )
          Spacer()
          if let domain = store.chartDomain {
            Text(
              "\(domain.lowerBound.formatted(.app(date: .numeric, time: .omitted))) – \(domain.upperBound.formatted(.app(date: .numeric, time: .omitted)))"
            )
          }
        }.font(.caption).foregroundStyle(.secondary)
      } else {
        if let agent, ["codex", "claude"].contains(agent), !store.deviceChoice.deviceOnly {
          quotaSection(agent)
        }
        ContentUnavailableView {
          Label(
            store.isLoading
              ? tr("Loading usage history", "Chargement de l'historique d'usage")
              : tr("No report available", "Aucun rapport disponible"),
            systemImage: "chart.bar.xaxis")
        } description: {
          Text(
            tr(
              "Your usage will appear here when it is ready.",
              "Votre usage s'affichera ici dès qu'il sera prêt.")
          )
        }
        .frame(maxWidth: .infinity, minHeight: 380)
      }
    }
  }

  private var statStrip: some View {
    HStack(alignment: .top, spacing: 16) {
      MetricTile(
        title: tr("Total spend", "Dépense totale"), value: currency(cost),
        detail: tr("API-equivalent value", "Valeur équivalente API"),
        symbol: "spend"
      )
      Divider()
      MetricTile(
        title: "Tokens", value: tokens(tokenCount),
        detail: tr("Input, output and cache", "Entrée, sortie et cache"),
        symbol: "tokens", tint: BurnTheme.tokens
      )
      Divider()
      MetricTile(
        title: tr("Avg tokens / $", "Tokens moyens / $"),
        value: quotaTokensPerUnitLabel(
          quotaTokensPerDollar(tokens: tokenCount, cost: cost), unit: "$") ?? "—",
        detail: store.effectivePeriod.label, symbol: "rate", tint: BurnTheme.rate
      )
      Divider()
      MetricTile(
        title: tr("Models", "Modèles"),
        value: store.hasPeriodDetails ? models.count.formatted(.appNumber) : "—",
        detail: agent.map(harnessName) ?? tr("Across all harnesses", "Tous les harness"),
        symbol: "models",
        tint: BurnTheme.models
      )
    }
    .fixedSize(horizontal: false, vertical: true)
    .burnCard(padding: 16)
  }

  /// Same layout as the stat strip above: four large numbers split by dividers, each with its
  /// share, then the bar that shows the split at a glance.
  private func tokenBreakdown(_ breakdown: [String: UInt64]) -> some View {
    let parts: [(key: String, label: String, color: Color)] = [
      ("input", tr("Input", "Entrée"), .blue), ("output", tr("Output", "Sortie"), BurnTheme.warm),
      ("cacheWrite", tr("Cache write", "Écriture cache"), .purple),
      ("cacheRead", tr("Cache read", "Lecture cache"), .teal),
    ]
    let total = max(1, parts.reduce(UInt64(0)) { $0 + (breakdown[$1.key] ?? 0) })
    return VStack(alignment: .leading, spacing: 14) {
      CardHeader(
        title: tr("Token breakdown", "Répartition des tokens"), symbol: "breakdown",
        tint: BurnTheme.tokens
      ) {
        Text(tr("Available source data", "Données sources disponibles"))
      }
      HStack(alignment: .top, spacing: 16) {
        ForEach(Array(parts.enumerated()), id: \.element.key) { index, part in
          if index > 0 { Divider() }
          let value = breakdown[part.key] ?? 0
          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
              Circle().fill(part.color).frame(width: 8, height: 8)
              Text(part.label).font(.system(size: 12, weight: .medium))
                .foregroundStyle(BurnTheme.muted).lineLimit(1)
            }
            Text(tokens(value))
              .font(.system(size: 24, weight: .semibold, design: .rounded))
              .lineLimit(1).minimumScaleFactor(0.6)
            Text(
              (Double(value) / Double(total)).formatted(.appPercent.precision(.fractionLength(1)))
            )
            .font(.system(size: 11)).foregroundStyle(BurnTheme.muted)
          }
          .monospacedDigit()
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityElement(children: .combine)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      GeometryReader { geometry in
        HStack(spacing: 2) {
          ForEach(parts, id: \.key) { part in
            let share = Double(breakdown[part.key] ?? 0) / Double(total)
            if share > 0 {
              Rectangle().fill(part.color.gradient)
                .frame(width: max(2, geometry.size.width * share - 2))
            }
          }
        }
        .clipShape(Capsule())
      }
      .frame(height: 8)
      .accessibilityHidden(true)
    }
    .burnCard()
  }

  /// The split for this page: one harness, or all of them added up as on Windows.
  private var breakdown: [String: UInt64]? {
    if agent != nil { return own?.tokenBreakdown }
    return sumTokenBreakdowns(store.summary?.agents ?? [])
  }

  private var harnessList: some View {
    let agents = (store.summary?.agents ?? []).sorted { $0.totalCost > $1.totalCost }
    let top = max(agents.first?.totalCost ?? 0, 0.01)
    return VStack(alignment: .leading, spacing: 10) {
      CardHeader(title: tr("By harness", "Par harness"), symbol: "bot") {
        Text(tr("\(agents.count) active", "\(agents.count) actif" + (agents.count > 1 ? "s" : "")))
      }
      ThinScrollView {
        VStack(spacing: 2) {
          ForEach(agents) { usage in
            Button {
              store.selection = usage.agent
            } label: {
              HStack(spacing: 10) {
                HarnessIcon(agent: usage.agent, size: 26)
                VStack(alignment: .leading, spacing: 5) {
                  HStack(alignment: .firstTextBaseline) {
                    Text(harnessName(usage.agent)).font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(currency(usage.totalCost)).font(.system(size: 12, weight: .semibold))
                  }
                  ShareBar(
                    value: usage.totalCost / top, tint: BurnTheme.color(for: usage.agent),
                    height: 4)
                  Text(tokens(usage.totalTokens) + " tokens").font(.system(size: 10))
                    .foregroundStyle(.secondary)
                  // The side bar's quota pills, repeated beside the spend as on Windows.
                  if !store.deviceChoice.deviceOnly, let quota = store.quotaPills(for: usage.agent)
                  {
                    QuotaPillsRow(quota: quota).padding(.top, 1)
                  }
                }
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                  .foregroundStyle(.tertiary)
              }
              .monospacedDigit()
            }
            .buttonStyle(.plain)
            .hoverRow()
            .burnTip(tr("Open \(harnessName(usage.agent))", "Ouvrir \(harnessName(usage.agent))"))
          }
        }
      }
      .padding(.horizontal, -8)
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .burnCard()
  }

  @ViewBuilder private var meters: some View {
    if agent == "cursor" {
      CursorAccountView(
        account: store.summary?.cursorAccount,
        plan: store.summary?.subscription?.agents.first { $0.agent == "cursor" })
    } else if agent == "claude" {
      if store.forecast(for: "claude") != nil {
        ClaudeAccountView(account: store.summary?.claudeAccount)
      } else {
        claudeQuotaMissing
      }
      SubscriptionCard(agent: "claude")
      if let days = store.readingLimitDays(for: "claude") {
        ReadingLimitChart(days: days, color: BurnTheme.color(for: "claude")).burnCard()
      }
    } else if agent == "codex" {
      // As on Windows: the 5-hour session and the week side by side once a quota was read.
      if store.forecast(for: "codex") != nil {
        ClaudeAccountView(account: nil, agent: "codex")
      } else {
        quotaSection("codex")
      }
      SubscriptionCard(agent: "codex")
      // On Codex Free the daily figures are not shares of the monthly quota, so Windows hides them.
      if store.quotasOn, let days = store.reports["codex"]?.limitUsageDaily,
        days.contains(where: { $0.usedPercent > 0 }),
        !(store.forecast(for: "codex").map { isMonthlyQuota($0.window.windowMinutes) } ?? false)
      {
        CodexLimitUsageChart(days: days).burnCard()
      }
    }
  }

  @ViewBuilder private var claudeQuotaMissing: some View {
    if let reason = store.quotaOffReason {
      PageNotice(tone: BurnTheme.muted, glyph: "alert", text: reason)
    } else if store.shownSignInAlert(for: "claude")?.state != .ended {
      if store.claudeSignInExpired {
        let verdict = claudeSignInExpiredVerdict()
        PageNotice(
          tone: BurnTheme.behind, glyph: "alert", title: verdict.headline, text: verdict.detail)
      } else {
        PageNotice(
          tone: BurnTheme.muted, glyph: "alert",
          title: tr("Claude Code quota not read on this Mac.", "Quota Claude Code non lu sur ce Mac."),
          text: tr(
            "No readable sign-in, or the service is not responding. Sign in with the claude command; an API key has no quota. "
              + "If your Claude subscription is no longer active, the quota may also be unavailable.",
            "Pas de connexion lisible, ou le service ne répond pas. Connectez-vous avec la commande claude ; une clé API n'a pas de quota. "
              + "Si votre abonnement Claude n’est plus actif, le quota peut aussi être indisponible."))
      }
    }
  }

  private var modelSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      CardHeader(title: tr("Models", "Modèles"), symbol: "models", tint: BurnTheme.models) {
        HStack(spacing: 10) {
          Text(
            tr(
              "\(models.count) · available source data",
              "\(models.count) · données sources disponibles"))
          HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(.tertiary)
            TextField(tr("Filter models", "Filtrer les modèles"), text: $modelSearch)
              .textFieldStyle(.plain)
              .font(.system(size: 12))
          }
          .padding(.horizontal, 9).padding(.vertical, 5)
          .frame(width: 200)
          .background(BurnTheme.track, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
      }
      if models.isEmpty {
        Label(
          tr(
            "No model usage recorded in this period.",
            "Aucun usage de modèle enregistré sur cette période."),
          systemImage: "cpu"
        )
        .font(.system(size: 12)).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 60)
      } else {
        ModelUsageTable(
          models: models.filter {
            modelSearch.isEmpty || $0.model.localizedCaseInsensitiveContains(modelSearch)
          },
          total: agent == "cursor" && !hasCursorCredits && cursorScope == .cursorModels
            ? models.reduce(0) { $0 + $1.totalCost } : cost,
          pricing: store.summary?.pricing
        )
      }
    }
    .burnCard()
  }

  @ViewBuilder private func quotaSection(
    _ agent: String, style: QuotaMeterStyle = .weekly
  ) -> some View {
    @Bindable var store = store
    let range = store.chartRange(for: agent)
    if let error = store.errors[agent] { ReportNotice(message: error) }
    if let error = store.errors["quotaService"] { ReportNotice(message: error) }
    if let forecast = store.forecast(for: agent) {
      let style = style == .weekly ? QuotaMeterStyle.longQuota(forecast) : style
      let plan = store.summary?.subscription?.agents.first { $0.agent == agent }
      VStack(alignment: .leading, spacing: 16) {
        CardHeader(
          title: plan?.plan.map { harnessName(agent) + " " + $0 }
            ?? tr(harnessName(agent) + " account", "Compte " + harnessName(agent)),
          symbol: "rate", tint: BurnTheme.color(for: agent)
        ) {
          HStack(spacing: 12) {
            if let price = plan?.pricePerMonth {
              Text(currency(price) + tr(" / month", " / mois")).monospacedDigit()
            }
            QuotaChartRangePicker(
              range: agent == "cursor" ? $store.cursorQuotaChartRange : $store.quotaChartRange)
          }
        }
        HStack(alignment: .top, spacing: 24) {
          QuotaSummary(
            forecast: forecast,
            samples: store.samples(
              for: agent, range: range, now: store.quotaCheckDate),
            now: store.quotaCheckDate,
            stale: !forecast.isFresh(at: store.quotaCheckDate)
              || store.quotaError(for: agent) != nil,
            staleHelp: store.quotaError(for: agent)
              ?? lastKnownReadingText,
            availableResets: style != .promotionalCredits
              ? store.reports[agent]?.resetCreditsAvailable : nil,
            rates: store.blendRates(for: agent),
            style: style
          )
          .frame(width: 236, alignment: .leading)
          QuotaChart(
            forecast: forecast,
            samples: store.samples(
              for: agent, range: range, now: store.quotaCheckDate),
            color: BurnTheme.color(for: agent),
            range: range, now: store.quotaCheckDate,
            resetLabel: style.chartResetLabel
          )
          .id(range)
        }
      }
      .burnCard(padding: 18)
      if style == .promotionalCredits,
        (store.summary?.cursorAccount?.includedPercentUsed ?? 0) == 0
      {
        Text(
          tr(
            "Included allowance is unused while promotional credits remain.",
            "L'allocation incluse n'est pas entamée tant qu'il reste des crédits promotionnels.")
        )
        .font(.caption).foregroundStyle(.secondary)
      }
    } else {
      // An ended sign-in, said at the top of the page, is why the quota is missing: the generic
      // notice is left out.
      if store.signInAlert(for: agent)?.state != .ended {
        Label(
          store.quotaOffReason
            ?? tr(
              "Quota unavailable. Spend and token history are still shown above.",
              "Quota indisponible. L'historique des dépenses et des tokens reste affiché plus haut."
            ),
          systemImage: "info.circle"
        )
        .font(.caption).foregroundStyle(.secondary)
      }
    }
  }
}

enum ModelSortKey: CaseIterable, Sendable {
  case model, tokens, spend, share
  var title: String {
    switch self {
    case .model: tr("Model", "Modèle")
    case .tokens: "Tokens"
    case .spend: tr("Spend", "Dépense")
    case .share: tr("Share", "Part")
    }
  }
  var numeric: Bool { self != .model }
}

/// The order of the Windows models table: by the chosen column, then by name.
func sortModelRows(_ rows: [ModelUsage], by key: ModelSortKey, descending: Bool) -> [ModelUsage] {
  rows.sorted { a, b in
    let order: ComparisonResult
    switch key {
    case .model: order = a.model.localizedStandardCompare(b.model)
    case .tokens:
      order =
        a.totalTokens == b.totalTokens
        ? .orderedSame : (a.totalTokens < b.totalTokens ? .orderedAscending : .orderedDescending)
    case .spend, .share:
      order =
        a.totalCost == b.totalCost
        ? .orderedSame : (a.totalCost < b.totalCost ? .orderedAscending : .orderedDescending)
    }
    if order == .orderedSame {
      return a.model.localizedStandardCompare(b.model) == .orderedAscending
    }
    return descending ? order == .orderedDescending : order == .orderedAscending
  }
}

/// Every model on its own row, as in the Windows app: no inner scrolling, no cut-off row.
private struct ModelUsageTable: View {
  let models: [ModelUsage]
  let total: Double
  /// Reference rates by model; `nil` hides the rate badges.
  var pricing: [String: ModelPricing]? = nil
  @State private var sortKey = ModelSortKey.spend
  @State private var descending = true
  private let numberWidth: CGFloat = 100
  private let shareWidth: CGFloat = 120

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        header(.model).frame(maxWidth: .infinity, alignment: .leading)
        header(.tokens).frame(width: numberWidth, alignment: .trailing)
        header(.spend).frame(width: numberWidth, alignment: .trailing)
        header(.share).frame(width: shareWidth, alignment: .trailing)
      }
      .padding(.horizontal, 10).padding(.vertical, 7)
      Divider()
      ForEach(
        Array(sortModelRows(models, by: sortKey, descending: descending).enumerated()),
        id: \.element.id
      ) { index, model in
        row(model)
          .padding(.horizontal, 10).padding(.vertical, 6)
          .background(index.isMultiple(of: 2) ? Color.clear : BurnTheme.track.opacity(0.5))
      }
    }
    .background(
      BurnTheme.track.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous)
    )
    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
  }

  /// The same column flips the order; another starts with names A to Z and numbers largest first.
  private func header(_ key: ModelSortKey) -> some View {
    Button {
      if sortKey == key {
        descending.toggle()
      } else {
        sortKey = key
        descending = key.numeric
      }
    } label: {
      HStack(spacing: 3) {
        Text(key.title)
        if sortKey == key {
          Image(systemName: descending ? "chevron.down" : "chevron.up").imageScale(.small)
        }
      }
      .font(.system(size: 11, weight: sortKey == key ? .semibold : .medium))
      .foregroundStyle(sortKey == key ? .primary : .secondary)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(tr("Sort by \(key.title)", "Trier par \(key.title)"))
  }

  private func row(_ model: ModelUsage) -> some View {
    let share = total > 0 ? max(0, min(1, model.totalCost / total)) : 0
    return HStack(spacing: 12) {
      HStack(spacing: 7) {
        if let pricing {
          PricingBadge(tip: modelPricingTip(pricing[model.model], model: model.model))
        }
        Text(modelDisplayName(model.model)).lineLimit(1).truncationMode(.middle).burnTip(
          model.model)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Text(tokens(model.totalTokens)).foregroundStyle(.secondary)
        .frame(width: numberWidth, alignment: .trailing)
      Text(currency(model.totalCost))
        .frame(width: numberWidth, alignment: .trailing)
      HStack(spacing: 8) {
        Capsule().fill(BurnTheme.track).frame(width: 44, height: 4)
          .overlay(alignment: .leading) {
            Capsule().fill(BurnTheme.radar).frame(width: max(2, 44 * share), height: 4)
          }
          .accessibilityHidden(true)
        // A fixed width up to "100,0 %", so every bar starts at the same place whatever its figure.
        Text(total > 0 ? share.formatted(.appPercent.precision(.fractionLength(1))) : "—")
          .foregroundStyle(.secondary)
          .frame(width: 52, alignment: .trailing)
      }
      .frame(width: shareWidth, alignment: .trailing)
    }
    .font(.system(size: 12)).monospacedDigit()
  }
}

/// The rate badge of the Windows app: the spend glyph, greyed when no rate is known. Its rates
/// show in a bubble on hover (or click), which a plain help tag inside a table did not do reliably.
private struct PricingBadge: View {
  let tip: (text: String, muted: Bool)

  var body: some View {
    // The app bubble, as on every other control.
    IconBadge(symbol: "spend", tint: tip.muted ? BurnTheme.muted : BurnTheme.pricingTone, size: 18)
      .contentShape(Rectangle())
      .burnTip(tip.text)
      .accessibilityElement()
      .accessibilityLabel(tr("Model rates", "Tarifs du modèle"))
      .accessibilityValue(tip.text)
  }
}

private struct ActivityChart: View {
  let days: [DailyUsage]
  let color: Color
  var domain: ClosedRange<Date>? = nil
  var scope: Binding<CursorModelScope>? = nil
  var series: [AgentUsage] = []
  @State private var selected: Date?
  @State private var granularityOverride: SpendGranularity?
  @State private var plotWidth: CGFloat = 0
  @State private var metric = ChartMetric.cost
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
    granularityOverride ?? spendGranularityAuto(spanDays: spanDays)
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
  // Largest harness first so it sits at the bottom of every stacked bar.
  private var stacked: [SpendSegment] {
    let calendar = spendCalendar()
    return series.sorted { $0.totalCost > $1.totalCost }.flatMap { agent in
      bucketDailyUsage(agent.daily ?? [], granularity: effective, calendar: calendar)
        .compactMap { usage -> SpendSegment? in
          let value = metric.value(usage)
          guard value > 0, let date = usageDayDate(usage.date) else { return nil }
          return SpendSegment(date: date, agent: agent.agent, value: value)
        }
    }
  }
  var body: some View {
    // Worked out once a drawing: every bar asked for the selection, which went over every day
    // again, and a long range (all the devices) lagged under the pointer.
    let effective = self.effective
    let plotDomain = self.plotDomain
    let barWidth = self.barWidth
    let buckets = self.buckets
    let stacked = self.stacked
    let selectedBucket = selected.flatMap { selected in
      buckets.first { selected >= $0.date && selected <= $0.end }
    }
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        // The title takes the theme colour on every page, as on Windows; the bars the harness's.
        IconBadge(symbol: "chart", tint: BurnTheme.titleAccent)
        Text(metric.title).font(.system(size: 13, weight: .semibold)).fixedSize()
        Picker(tr("Granularity", "Granularité"), selection: granularityBinding) {
          ForEach(SpendGranularity.allCases) { option in
            Text(option.label).tag(option)
          }
        }
        .pickerStyle(.segmented)
        .controlSize(.small)
        .fixedSize()
        .labelsHidden()
        .accessibilityLabel(tr("Spend granularity", "Granularité de la dépense"))
        if let scope {
          Picker(tr("Models", "Modèles"), selection: scope) {
            ForEach(CursorModelScope.allCases) { option in
              Text(option.label).tag(option)
            }
          }
          .pickerStyle(.segmented)
          .frame(maxWidth: 260)
          .labelsHidden()
          .accessibilityLabel(tr("Daily spend models", "Modèles de la dépense quotidienne"))
        }
        Spacer()
        Picker(tr("Metric", "Mesure"), selection: $metric) {
          ForEach(ChartMetric.allCases) { option in
            Text(option.label).tag(option)
          }
        }
        .pickerStyle(.segmented)
        .controlSize(.small)
        .fixedSize()
        .labelsHidden()
        .accessibilityLabel(tr("Chart metric", "Mesure du graphique"))
      }
      Chart {
        if stacked.isEmpty {
          ForEach(buckets, id: \.usage.id) { bucket in
            BarMark(
              x: .value("Day", bucket.date, unit: effective.unit, calendar: spendCalendar()),
              y: .value("Spend", metric.value(bucket.usage)),
              width: barWidth
            )
            .foregroundStyle(color.gradient).cornerRadius(3)
            .opacity(
              selectedBucket == nil || selectedBucket?.usage.id == bucket.usage.id ? 1 : 0.35
            )
            .accessibilityLabel(bucket.usage.date)
            .accessibilityValue(metric.format(metric.value(bucket.usage)))
          }
        } else {
          ForEach(stacked) { segment in
            BarMark(
              x: .value("Day", segment.date, unit: effective.unit, calendar: spendCalendar()),
              y: .value("Spend", segment.value),
              width: barWidth
            )
            .foregroundStyle(BurnTheme.color(for: segment.agent).gradient)
            .opacity(selectedBucket == nil || selectedBucket?.date == segment.date ? 1 : 0.35)
            .accessibilityLabel("\(harnessName(segment.agent)) \(quotaDayKey(segment.date))")
            .accessibilityValue(metric.format(segment.value))
          }
        }
        if let bucket = selectedBucket {
          RuleMark(x: .value("Day", bucket.date, unit: effective.unit, calendar: spendCalendar()))
            .foregroundStyle(color.opacity(0.25))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .annotation(
              position: .top, spacing: 4,
              overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
            ) {
              let parts = stacked.filter { $0.date == bucket.date }.sorted { $0.value > $1.value }
              let label = spendBucketLabel(start: bucket.date, granularity: effective)
              if parts.isEmpty {
                Text(label + " · " + metric.format(metric.value(bucket.usage)))
                  .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                  .padding(.horizontal, 8).padding(.vertical, 4)
                  .background(.regularMaterial, in: Capsule())
                  .overlay(Capsule().strokeBorder(BurnTheme.cardStroke, lineWidth: 1))
              } else {
                VStack(alignment: .leading, spacing: 4) {
                  Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
                  Text(metric.format(metric.value(bucket.usage)))
                    .font(.system(size: 12, weight: .semibold))
                  ForEach(parts.prefix(4)) { part in
                    HStack(spacing: 6) {
                      Circle().fill(BurnTheme.color(for: part.agent)).frame(width: 6, height: 6)
                      Text(harnessName(part.agent)).foregroundStyle(.secondary)
                      Spacer(minLength: 10)
                      Text(metric.format(part.value))
                    }
                    .font(.system(size: 10))
                  }
                }
                .monospacedDigit()
                .frame(width: 170)
                .padding(9)
                .background(
                  .regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(BurnTheme.cardStroke, lineWidth: 1))
              }
            }
        }
      }
      .animation(.easeOut(duration: 0.15), value: selectedBucket?.usage.id)
      .chartXSelection(value: $selected)
      .chartXScale(domain: plotDomain)
      .readingPlotWidth(
        $plotWidth,
        axisLabels: spendAxisLabels(
          in: plotDomain, granularity: effective, calendar: spendCalendar()
        ).map { ($0.middle, $0.text(effective)) }
      )
      .chartYAxis {
        AxisMarks(position: .leading) { value in
          AxisGridLine()
          if metric == .tokens, let amount = value.as(Double.self) {
            AxisValueLabel { Text(metric.format(amount)) }
          } else {
            AxisValueLabel()
          }
        }
      }
      .chartXAxis {
        // Keeps the row of the labels, which `readingPlotWidth` draws centred on their bars.
        AxisMarks(values: [plotDomain.lowerBound]) { _ in
          AxisValueLabel { Text("0").foregroundStyle(.clear).accessibilityHidden(true) }
        }
      }
      .frame(height: 182)
      .overlay {
        if buckets.allSatisfy({ metric.value($0.usage) <= 0 }) {
          VStack(spacing: 6) {
            Image(systemName: "chart.bar.xaxis").font(.system(size: 22))
              .foregroundStyle(.tertiary)
            Text(
              metric == .cost
                ? tr("No spend in this period", "Aucune dépense sur cette période")
                : tr("No tokens in this period", "Aucun token sur cette période")
            )
            .font(.system(size: 13, weight: .medium))
            Text(
              tr(
                "Choose a longer range or run a session with this agent.",
                "Choisissez une période plus longue ou lancez une session avec cet agent.")
            )
            .font(.system(size: 11)).foregroundStyle(.secondary)
          }
          .padding(.horizontal, 16).padding(.vertical, 12)
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
      }
      .id(effective.rawValue + scale.lowerBound.formatted() + scale.upperBound.formatted())
      if !stacked.isEmpty { legend }
    }
  }

  private var legend: some View {
    // The harnesses the bars show for the chosen metric: tokens without priced spend count too.
    let total = { (agent: AgentUsage) in
      metric == .cost ? agent.totalCost : Double(agent.totalTokens)
    }
    let agents = series.filter { total($0) > 0 && !($0.daily ?? []).isEmpty }
      .sorted { total($0) > total($1) }
    // Every harness, on as many rows as needed, as the Windows legend wraps.
    return LegendFlow {
      ForEach(agents) { agent in
        HStack(spacing: 5) {
          Circle().fill(BurnTheme.color(for: agent.agent)).frame(width: 7, height: 7)
          Text(harnessName(agent.agent)).lineLimit(1).truncationMode(.tail)
        }
        .burnTip(harnessName(agent.agent))
      }
    }
    .font(.system(size: 11)).foregroundStyle(.secondary)
    .accessibilityElement(children: .combine)
  }
}

private struct SpendSegment: Identifiable {
  let date: Date
  let agent: String
  let value: Double
  var id: String { agent + "|" + date.timeIntervalSince1970.description }
}

/// A scroll view with the Windows app's thin scroll bar (6 pt, the muted colour at 45 %), shown
/// whenever its content is taller than it: the bar macOS draws is a window's, far too wide for a
/// card. It runs in a 10 pt gutter beside the rows; the content scrolls with the wheel or trackpad.
struct ThinScrollView<Content: View>: View {
  @ViewBuilder let content: Content
  @State private var contentFrame = CGRect.zero
  @State private var height: CGFloat = 0
  private let space = "thin-scroll"

  var body: some View {
    ScrollView {
      content
        .padding(.trailing, 10)
        .background(
          GeometryReader { proxy in
            Color.clear.onChange(of: proxy.frame(in: .named(space)), initial: true) { _, frame in
              contentFrame = frame
            }
          })
    }
    .scrollIndicators(.never)
    .coordinateSpace(.named(space))
    .background(
      GeometryReader { proxy in
        Color.clear.onChange(of: proxy.size.height, initial: true) { _, value in height = value }
      }
    )
    .overlay(alignment: .topTrailing) {
      if let knob = thinScrollKnob(
        visible: height, content: contentFrame.height, offset: -contentFrame.minY)
      {
        Capsule().fill(BurnTheme.muted.opacity(0.45))
          .frame(width: 6, height: knob.length)
          .offset(y: knob.position)
          .allowsHitTesting(false)
      }
    }
  }
}

/// The knob of a thin scroll bar: its length and where it starts, or nil when all is shown.
func thinScrollKnob(visible: CGFloat, content: CGFloat, offset: CGFloat)
  -> (length: CGFloat, position: CGFloat)?
{
  guard visible > 0, content > visible + 1 else { return nil }
  let length = max(24, visible * visible / content)
  let progress = min(1, max(0, offset / (content - visible)))
  return (length, (visible - length) * progress)
}

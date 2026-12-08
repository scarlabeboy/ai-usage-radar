import SwiftUI

/// Under 10% of the window passed and of the quota used, a projection says nothing yet, as in the
/// Windows app (`projectable` in quota.ts).
func quotaProjectable(_ window: QuotaWindow) -> Bool {
  window.usedPercent > 0 && window.elapsedPercent >= 1
    && (window.elapsedPercent >= 10 || window.usedPercent >= 10)
}

/// The share of the quota used by the reset at the current pace.
func quotaProjectedUse(_ window: QuotaWindow) -> Double {
  min(999, window.usedPercent * 100 / max(window.elapsedPercent, 1))
}

/// What can still be spent to last until the reset: a daily rate while a day or more is left, the
/// whole remaining share after (52% for the last 1 h 30 would read as 830%/day), as `budget` in
/// the Windows app. Worked out at the reading, so a last reading keeps the pace it had.
func advisedPace(_ forecast: Forecast) -> (percent: Double, perDay: Bool) {
  let days = forecast.reset.timeIntervalSince(forecast.observedAt) / 86_400
  return days >= 1 ? (forecast.remaining / days, true) : (forecast.remaining, false)
}

/// Plan, price and value of one subscription, as the Windows app's subscription card: what the
/// quota is worth against the price, its monthly API value, the projected use and the pace that
/// lasts until the reset.
struct SubscriptionCard: View {
  @Environment(UsageStore.self) private var store
  let agent: String
  private var now: Date { store.quotaCheckDate }
  private var plan: SubscriptionAgent? {
    store.ownSummary?.subscription?.agents.first { $0.agent == agent }
  }
  private var forecast: Forecast? { store.forecast(for: agent) }
  /// The projection and pace come from the quota reading: once it is no longer live they are the
  /// last reading's, greyed and said so.
  private var stale: Bool { forecast.map { !$0.isFresh(at: now) } ?? false }

  var body: some View {
    // With a quota read but no subscription entry, Windows shows no card at all.
    if forecast == nil || plan != nil { card }
  }

  private var card: some View {
    VStack(alignment: .leading, spacing: 14) {
      CardHeader(title: tr("Subscription", "Abonnement"), symbol: "subscription", tint: BurnTheme.subscription) {
        Text(chip)
          .monospacedDigit().foregroundStyle(BurnTheme.ink)
          .padding(.horizontal, 10).padding(.vertical, 4)
          .overlay(Capsule().strokeBorder(BurnTheme.cardStroke))
      }
      if forecast == nil {
        note(tr("Figures are hidden while the quota is not read.", "Chiffres masqués tant que le quota n'est pas lu."))
      } else {
        if agent == "claude", !known {
          note(
            tr(
              "The plan could not be detected: it is read from the Claude Code sign-in (claude command) of this Mac.",
              "Le forfait n'a pas pu être détecté : il est lu dans la connexion de Claude Code (commande claude) de ce Mac."
            )
          )
        }
        if let plan, plan.estimate == nil {
          note(
            (forecast?.window.usedPercent ?? 0) > 0
              ? tr(
                "Value is unavailable for now: it comes back with the next scan.",
                "Valeur indisponible pour l'instant : elle revient au prochain scan.")
              : tr(
                "Value is worked out once the quota starts being used.",
                "Valeur calculée dès que le quota commence à être utilisé."))
        }
        stats
      }
      note(
        tr(
          "The spend shown is an API equivalent, not your subscription bill.",
          "La dépense affichée est un équivalent API, pas votre facture d'abonnement."))
    }
    .burnCard(padding: 16)
  }

  /// The CLI names the plans as the Windows app does, and its price is the one the value uses.
  private var known: Bool { !(plan?.plan ?? "").isEmpty }

  /// "Codex · Plus · $20.00/month"; a free plan says so by its name, without a price of 0.
  private var chip: String {
    guard forecast != nil else { return harnessName(agent) + tr(" · plan not read", " · forfait non lu") }
    return [
      harnessName(agent), known ? plan?.plan : tr("unknown plan", "forfait inconnu"),
      plan?.pricePerMonth.flatMap { $0 > 0 ? currency($0) + tr("/month", "/mois") : nil },
    ].compactMap { $0 }.joined(separator: " · ")
  }

  private var stats: some View {
    HStack(alignment: .top, spacing: 16) {
      if let estimate = plan?.estimate {
        MetricTile(
          title: tr("Value / plan price", "Valeur / prix du forfait"), value: valueText(estimate),
          detail: tr("Estimated monthly usage ÷ price", "Usage mensuel estimé ÷ prix"), detailLines: 2)
        Divider()
        MetricTile(
          title: tr("Estimated monthly value", "Valeur mensuelle estimée"),
          value: currency(estimate.monthlyValue),
          detail: tr("API equivalent", "Équivalent API"), detailLines: 2)
        Divider()
      }
      if let forecast, quotaProjectable(forecast.window) {
        MetricTile(
          title: tr("Projected use", "Consommation projetée"),
          value: percentText(
            quotaProjectedUse(forecast.window).formatted(.appNumber.precision(.fractionLength(0)))),
          detail: stale ? tr("Last reading", "Dernier relevé") : tr("Of the quota, at the current pace", "Du quota, au rythme actuel"),
          detailLines: 2
        )
        .opacity(stale ? 0.55 : 1)
        Divider()
      } else if plan?.estimate != nil {
        MetricTile(
          title: tr("Projected use", "Consommation projetée"), value: tr("too early", "trop tôt"),
          detail: tr(
            "Projected once \(percentText("10")) of the window has passed or \(percentText("10")) of the quota is used",
            "Projetée quand \(percentText("10")) de la fenêtre est écoulée ou \(percentText("10")) du quota utilisé"
          ),
          detailLines: 3)
        Divider()
      }
      paceTile
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  private var paceTile: some View {
    let pace = forecast.map { advisedPace($0) }
    let value =
      pace.map {
        $0.perDay
          ? percentText($0.percent.formatted(.appNumber.precision(.fractionLength(1)))) + tr("/day", "/j")
          : percentText($0.percent.formatted(.appNumber.precision(.fractionLength(0))))
      } ?? tr("n/a", "n.d.")
    let detail =
      stale
      ? tr("Last reading", "Dernier relevé")
      : pace.map { !$0.perDay } == true
        ? tr(
          "Until the reset (in \(quotaDurationLabel(forecast!.reset.timeIntervalSince(now))))",
          "D'ici le reset (dans \(quotaDurationLabel(forecast!.reset.timeIntervalSince(now))))")
        : tr("To last until the reset", "Pour tenir jusqu'au reset")
    return MetricTile(
      title: tr("Advised pace", "Rythme conseillé"), value: value, detail: detail, detailLines: 2)
      .opacity(stale && pace != nil ? 0.55 : 1)
  }

  private func valueText(_ estimate: QuotaEstimate) -> String {
    if let multiple = estimate.valueMultiple {
      return multiple.formatted(.appNumber.precision(.fractionLength(1))) + "×"
    }
    return plan?.pricePerMonth == 0 ? tr("Free", "Gratuit") : tr("unknown price", "prix inconnu")
  }

  private func note(_ text: String) -> some View {
    Text(text).font(.system(size: 11)).foregroundStyle(BurnTheme.muted)
      .fixedSize(horizontal: false, vertical: true)
  }
}

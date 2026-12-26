import SwiftUI

struct CompactHarnessView: View {
  @Environment(UsageStore.self) private var store
  let agent: String
  @State private var showsDetails = false
  /// Whether the notice at the top says how to recover the sign-in (ended, or refused).
  private var signInSaid: Bool {
    store.signInAlert(for: agent)?.state == .ended
      || (agent == "claude" && store.claudeSignInExpired)
  }

  private var plan: (name: String?, price: Double?) {
    guard agent != "claude" || store.forecast(for: agent) != nil else { return (nil, nil) }
    return popoverPlan(agent: agent, known: store.knownPlan(for: agent), report: store.reports[agent])
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      // As on the dashboard page: the sign-in to renew first. The popover is always this Mac's.
      if let alert = store.shownSignInAlert(for: agent) {
        SignInNotice(alert: alert, now: store.quotaCheckDate)
      } else if agent == "claude", store.claudeSignInExpired,
        store.signInAlert(for: agent)?.state != .ended
      {
        // A sign-in refused before its end: said as on the dashboard's quota card, as a notice
        // of its own so it is not cut at the popover's width.
        let verdict = claudeSignInExpiredVerdict()
        PageNotice(
          tone: BurnTheme.behind, glyph: "alert", title: verdict.headline, text: verdict.detail)
      }
      if let forecast = store.forecast(for: agent) {
        let range = store.chartRange(for: agent)
        VStack(alignment: .leading, spacing: 14) {
          header
          QuotaSummary(
            forecast: forecast,
            samples: store.samples(
              for: agent, range: range, now: store.quotaCheckDate),
            now: store.quotaCheckDate,
            stale: !forecast.isFresh(at: store.quotaCheckDate)
              || store.quotaError(for: agent) != nil,
            staleHelp: store.quotaError(for: agent)
              ?? lastKnownReadingText,
            compact: true,
            availableResets: store.reports[agent]?.resetCreditsAvailable,
            rates: store.blendRates(for: agent),
            style: .longQuota(forecast)
          )
          QuotaChart(
            forecast: forecast,
            samples: store.samples(
              for: agent, range: range, now: store.quotaCheckDate),
            color: BurnTheme.quotaColor(for: agent), compact: true,
            range: range, now: store.quotaCheckDate)

          // No 5-hour limit beside a monthly quota, as the quota pills and the menu bar: a period's
          // report read before Codex moved to Free still has Plus's.
          if !isMonthlyQuota(forecast.window.windowMinutes),
            let short = store.ownSummary?.subscription?.agents.first(where: { $0.agent == agent })?
              .shortWindow
          {
            detail(
              tr("\(short.label) limit", frenchLimitTitle(short.label)),
              percentText(
                max(0, 100 - short.usedPercent).formatted(.appNumber.precision(.fractionLength(0))))
                + tr(" remaining", " restants")
            )
          }
        }
        .burnCard(padding: 14, radius: 12)
      } else {
        VStack(alignment: .leading, spacing: 10) {
          header
          Spacer(minLength: 4)
          Text(
            store.isLoading
              ? tr("Reading usage…", "Lecture de l'usage…")
              : tr("Quota unavailable", "Quota indisponible")
          )
          .font(.system(size: 20, weight: .semibold))
          // A sign-in notice above already says what to do: no second instruction.
          if store.isLoading || store.quotaOffReason != nil || !signInSaid {
            Text(
              store.isLoading
                ? tr(
                  "Loading your subscription limits.", "Chargement des limites de votre abonnement."
                )
                : store.quotaOffReason
                  ?? tr(
                    "Sign in to \(harnessName(agent)) and run a session, then refresh.",
                    "Connectez-vous à \(harnessName(agent)) et lancez une session, puis actualisez."
                  )
            )
            .font(.system(size: 12)).foregroundStyle(BurnTheme.quotaMuted)
            .fixedSize(horizontal: false, vertical: true)
          }
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .burnCard(padding: 14, radius: 12)
      }

      if let error = store.errors[agent] { ReportNotice(message: error) }
      if let error = store.errors["quotaService"] { ReportNotice(message: error) }
      if let error = store.errors["history"] { ReportNotice(message: error) }

      if let report = store.reports[agent] {
        let rates = store.blendRates(for: agent)
        DisclosureGroup(tr("Usage details", "Détail de l'usage"), isExpanded: $showsDetails) {
          VStack(alignment: .leading, spacing: 12) {
            detail(
              tr("API-equivalent · 30 days", "Équivalent API · 30\u{00A0}j"),
              currency(report.apiEquivalentPerMonth))
            if let price = plan.price {
              detail(tr("Monthly plan", "Forfait mensuel"), currency(price))
            }
            if let forecast = store.forecast(for: agent) {
              detail(
                tr("Suggested daily pace", "Rythme quotidien conseillé"),
                percentText(
                  forecast.dailyAllowance.formatted(.appNumber.precision(.fractionLength(1))))
                  + tr("\u{00A0}/ day", "\u{00A0}/ jour")
              )
            }
            if let dollars = quotaDollarsPerPercentLabel(rates?.dollarsPerPercent) {
              detail(tr("Avg $ / %", "$ moyen / %"), dollars)
            }
            if let tokensPer = quotaTokensPerUnitLabel(rates?.tokensPerDollar, unit: "$") {
              detail(tr("Avg tokens / $", "Tokens moyens / $"), tokensPer)
            }
            ForEach(Array(report.topModels.prefix(2))) { model in
              detail(model.model, currency(model.cost))
            }
          }.padding(.top, 12)
        }
        .font(.system(size: 12, weight: .medium)).tint(BurnTheme.quotaMuted)
        .burnCard(padding: 12, radius: 12)
      }
    }
  }

  private var header: some View {
    HStack(spacing: 8) {
      HarnessIcon(agent: agent, size: 22)
      Text(harnessName(agent)).font(.system(size: 13, weight: .semibold))
      Spacer()
      Text(
        plan.name ?? tr("Subscription", "Abonnement")
      )
      .font(.system(size: 11, weight: .medium)).foregroundStyle(BurnTheme.quotaMuted)
      .lineLimit(1)
      .padding(.horizontal, 8).padding(.vertical, 3)
      .background(BurnTheme.track, in: Capsule())
    }
  }

  /// The CLI's window label ("5h", "2d", "30m", "daily", "weekly") as a French limit title.
  private func frenchLimitTitle(_ label: String) -> String {
    switch label {
    case "daily": return "Limite quotidienne"
    case "weekly": return "Limite hebdomadaire"
    default:
      let units = ["h": "h", "d": "j", "m": "min"]
      guard let unit = label.last.flatMap({ units[String($0)] }),
        let count = Int(label.dropLast())
      else { return "Limite " + label }
      return "Limite de \(count)\u{00A0}\(unit)"
    }
  }

  private func detail(_ title: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Text(title).foregroundStyle(BurnTheme.quotaMuted).lineLimit(1)
      Spacer(minLength: 12)
      Text(value).monospacedDigit().lineLimit(1)
    }.font(.system(size: 12))
  }
}

/// The popover's plan and monthly price: the newest plan named, not the harness report kept,
/// which may be older (Codex Plus after a move to Free). Named as on the overview; a price of 0
/// (Codex Free) is not shown, as on Windows.
func popoverPlan(agent: String, known: SubscriptionAgent?, report: HarnessReport?) -> (
  name: String?, price: Double?
) {
  let plan = known?.plan ?? report?.plan
  let price = known != nil ? known?.pricePerMonth : report?.pricePerMonth
  return (
    planProfile(agent: agent, plan: plan, price: price)?.label ?? plan,
    price.flatMap { $0 > 0 ? $0 : nil }
  )
}

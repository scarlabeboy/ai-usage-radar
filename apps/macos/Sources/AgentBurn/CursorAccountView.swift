import SwiftUI

struct CursorAccount: Codable, Sendable {
  let billingCycleStartMs: Double?
  let billingCycleEndMs: Double?
  let includedLimitUSD: Double?
  let includedRemainingUSD: Double?
  let includedPercentUsed: Double?
  let includedSpendUSD: Double?
  let bonusSpendUSD: Double?
  let planSpendUSD: Double?
  let onDemandSpentUSD: Double?
  let onDemandLimitUSD: Double?
  let activeLimitUSD: Double?
  let activeRemainingUSD: Double?
  let activePercentUsed: Double?
  let grants: [CursorCreditGrant]
}

struct CursorCreditGrant: Codable, Sendable {
  let kind: String?
  let totalUSD: Double?
  let remainingUSD: Double?
  let expiresAtMs: Double?
}

struct CursorAccountView: View {
  @Environment(UsageStore.self) private var store
  let account: CursorAccount?
  let plan: SubscriptionAgent?
  @State private var range = QuotaChartRange.rtd
  private var promoForecast: Forecast? {
    cursorMeterForecast(
      account: account, now: store.quotaCheckDate, stored: store.forecast(for: "cursor"))
  }

  var body: some View {
    Group {
      VStack(alignment: .leading, spacing: 18) {
        CardHeader(
          title: plan?.plan.map { "Cursor " + $0 } ?? tr("Cursor account", "Compte Cursor"), symbol: "subscription", tint: BurnTheme.subscription
        ) {
          HStack(spacing: 12) {
            if let price = plan?.pricePerMonth {
              Text(currency(price) + tr(" / month", " / mois")).monospacedDigit()
            }
            if promoForecast != nil, let account, cursorHasPromotionalCredits(account) {
              QuotaChartRangePicker(range: $range)
            }
          }
        }
        if let account {
          if let forecast = promoForecast, cursorHasPromotionalCredits(account) {
            promoMeter(forecast, account: account)
          } else {
            allowanceAndBilling(account)
            grantBars(account)
          }
          Text(
            tr(
              "Plan allowance, promotional credits and API-equivalent usage are different balances. Missing billing amounts are not treated as zero.",
              "L'allocation du forfait, les crédits promotionnels et l'usage équivalent API sont des soldes distincts. Un montant de facturation absent n'est pas compté comme zéro."
            )
          )
          .font(.caption).foregroundStyle(.secondary)
        } else {
          Text(
            store.quotaOffReason
              ?? tr(
                "Account balances unavailable. Refresh with live data enabled to retrieve Cursor’s allowance, credits and billing cycle.",
                "Soldes du compte indisponibles. Actualisez avec la lecture en ligne activée pour récupérer l'allocation, les crédits et le cycle de facturation de Cursor."
              )
          )
          .font(.caption).foregroundStyle(.secondary)
        }
      }
    }
    .burnCard(padding: 18)
  }

  @ViewBuilder private func promoMeter(_ forecast: Forecast, account: CursorAccount) -> some View {
    HStack(alignment: .top, spacing: 24) {
      QuotaSummary(
        forecast: forecast,
        samples: store.samples(for: "cursor", range: range, now: store.quotaCheckDate),
        now: store.quotaCheckDate,
        stale: !forecast.isFresh(at: store.quotaCheckDate)
          || store.quotaError(for: "cursor") != nil,
        staleHelp: store.quotaError(for: "cursor")
          ?? lastKnownReadingText,
        rates: store.blendRates(for: "cursor"),
        style: .promotionalCredits
      )
      .frame(width: 236, alignment: .leading)
      QuotaChart(
        forecast: forecast,
        samples: store.samples(for: "cursor", range: range, now: store.quotaCheckDate),
        color: BurnTheme.color(for: "cursor"),
        range: range, now: store.quotaCheckDate,
        resetLabel: QuotaMeterStyle.promotionalCredits.chartResetLabel
      )
      .id(range)
    }
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 4) {
        Text(tr("Promotional credits", "Crédits promotionnels")).font(.subheadline.weight(.medium))
        Text(expiryText(account.grants.first { $0.kind == "promo" }?.expiresAtMs))
          .font(.caption).foregroundStyle(.secondary)
      }
      Spacer()
      VStack(alignment: .trailing, spacing: 4) {
        Text(account.activeRemainingUSD.map(currency) ?? tr("Unavailable", "Indisponible"))
          .font(.title2.weight(.semibold)).monospacedDigit()
        Text(tr("remaining of ", "restants sur ") + (account.activeLimitUSD.map(currency) ?? tr("unknown", "inconnu")))
          .font(.caption).foregroundStyle(.secondary)
      }
    }
    if unusedIncludedWhileCreditsRemain(account) {
      Text(
        tr(
          "Included allowance is unused while promotional credits remain.",
          "L'allocation incluse n'est pas entamée tant qu'il reste des crédits promotionnels."))
        .font(.caption).foregroundStyle(.secondary)
    }
  }

  private func allowanceAndBilling(_ account: CursorAccount) -> some View {
    HStack(alignment: .top, spacing: 28) {
      VStack(alignment: .leading, spacing: 8) {
        Text(tr("Included allowance", "Allocation incluse")).font(.subheadline.weight(.medium))
        Text(account.includedRemainingUSD.map(currency) ?? tr("Unavailable", "Indisponible"))
          .font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit()
        Text(tr("remaining of ", "restants sur ") + (account.includedLimitUSD.map(currency) ?? tr("unknown", "inconnu")))
          .font(.caption).foregroundStyle(.secondary)
        if let used = account.includedPercentUsed {
          ShareBar(value: used / 100, tint: .purple, height: 6)
          Text(
            percentText(used.formatted(.appNumber.precision(.fractionLength(1))))
              + tr(" used · reported by Cursor", " utilisés · selon Cursor")
          )
          .font(.caption).foregroundStyle(.secondary)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
      Divider()
      VStack(alignment: .leading, spacing: 8) {
        Text(tr("Billing cycle", "Cycle de facturation")).font(.subheadline.weight(.medium))
        Text(
          dated(
            account.billingCycleEndMs, "Renews ", "Renouvellement le ",
            unknown: "Date de renouvellement inconnue")).font(.subheadline)
        Text(
          dated(
            account.billingCycleStartMs, "Started ", "Commencé le ", unknown: "Date de début inconnue"))
          .font(.caption).foregroundStyle(.secondary)
        Text(
          tr("On-demand spend: ", "Dépense à la demande : ")
            + (account.onDemandSpentUSD.map(currency) ?? tr("Not reported", "Non communiquée")))
          .font(.caption).foregroundStyle(.secondary)
        Text(
          tr("On-demand limit: ", "Limite à la demande : ")
            + (account.onDemandLimitUSD.map(currency) ?? tr("Not reported", "Non communiquée")))
          .font(.caption).foregroundStyle(.secondary)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }.fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private func grantBars(_ account: CursorAccount) -> some View {
    ForEach(Array(account.grants.enumerated()), id: \.offset) { _, grant in
      Divider()
      HStack {
        VStack(alignment: .leading, spacing: 6) {
          Text(
            grant.kind == "promo"
              ? tr("Promotional credits", "Crédits promotionnels")
              : tr("Account credits", "Crédits du compte"))
            .font(.subheadline.weight(.medium))
          Text(expiryText(grant.expiresAtMs)).font(.caption).foregroundStyle(
            .secondary)
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 6) {
          Text(grant.remainingUSD.map(currency) ?? tr("Unavailable", "Indisponible"))
            .font(.title2.weight(.semibold)).monospacedDigit()
          Text(tr("remaining of ", "restants sur ") + (grant.totalUSD.map(currency) ?? tr("unknown", "inconnu")))
            .font(.caption).foregroundStyle(.secondary)
          if let used = grantUsedPercent(grant) {
            ShareBar(value: used / 100, tint: .purple, height: 6)
            Text(
              percentText(used.formatted(.appNumber.precision(.fractionLength(1))))
                + tr(" used", " utilisés")
            )
            .font(.caption).foregroundStyle(.secondary)
          }
        }
      }
    }
  }

  /// "Renews Dec 8"; without a date, the French says which one is unknown.
  private func dated(_ milliseconds: Double?, _ en: String, _ fr: String, unknown: String) -> String {
    guard let milliseconds else { return tr(en + "Unavailable", unknown) }
    return tr(en, fr)
      + Date(timeIntervalSince1970: milliseconds / 1000).formatted(
        .app(date: .abbreviated, time: .omitted))
  }

  private func expiryText(_ milliseconds: Double?) -> String {
    dated(milliseconds, "Expires ", "Expire le ", unknown: "Date d'expiration inconnue")
  }
}

private func unusedIncludedWhileCreditsRemain(_ account: CursorAccount) -> Bool {
  (account.includedPercentUsed ?? 0) == 0
    && account.grants.contains { ($0.remainingUSD ?? 0) > 0 }
}

private func grantUsedPercent(_ grant: CursorCreditGrant) -> Double? {
  guard let remaining = grant.remainingUSD, let total = grant.totalUSD, total > 0 else {
    return nil
  }
  return max(0, min(100, (total - remaining) / total * 100))
}

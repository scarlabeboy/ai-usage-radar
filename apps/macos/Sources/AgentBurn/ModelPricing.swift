import Foundation

/// Reference rates of a model in US$ per million tokens, from `summary --json`'s `pricing`.
struct ModelPricing: Codable, Equatable, Sendable {
  let input: Double
  let output: Double
  let cacheWrite: Double
  let cacheRead: Double
  var inputAbove200k: Double? = nil
  var outputAbove200k: Double? = nil
  var cacheWriteAbove200k: Double? = nil
  var cacheReadAbove200k: Double? = nil
  var fastMultiplier: Double? = nil
}

private let autoReviewPrefix = "codex-auto-review@"

/// The CLI names Codex Auto-review usage `codex-auto-review@<model it is priced as>`.
func autoReviewPricedAs(_ model: String) -> String? {
  guard model.hasPrefix(autoReviewPrefix) else { return nil }
  let pricedAs = String(model.dropFirst(autoReviewPrefix.count))
  return pricedAs.isEmpty ? nil : pricedAs
}

/// The model name shown in the app: Auto-review keeps Codex's own name.
func modelDisplayName(_ model: String) -> String {
  autoReviewPricedAs(model) == nil ? model : "codex-auto-review"
}

private func rateText(_ rate: Double) -> String {
  rate.formatted(.appNumber.precision(.fractionLength(0...4)))
}

/// The rate badge of one model, as in the Windows app (`pricingTip` in pricingFormat.ts): its
/// help text, and whether it is greyed out because the rate is unknown or every rate is zero.
func modelPricingTip(_ pricing: ModelPricing?, model: String) -> (text: String, muted: Bool) {
  let intro =
    autoReviewPricedAs(model).map {
      [
        "Codex Auto-review: it checks the agent's actions before allowing them. It has no rate of its own, so it is estimated at the rate of \($0), the model OpenAI announced for these reviews.",
        "",
      ]
    } ?? []
  func tip(_ body: String, muted: Bool) -> (text: String, muted: Bool) {
    ((intro + [body]).joined(separator: "\n"), muted)
  }
  guard let pricing else { return tip("Unknown rate for this model.", muted: true) }
  let rates: [(label: String, rate: Double, above: Double?)] = [
    ("Input", pricing.input, pricing.inputAbove200k),
    ("Output", pricing.output, pricing.outputAbove200k),
    ("Cache write", pricing.cacheWrite, pricing.cacheWriteAbove200k),
    ("Cache read", pricing.cacheRead, pricing.cacheReadAbove200k),
  ]
  if rates.allSatisfy({ $0.rate == 0 && ($0.above ?? 0) == 0 }) {
    return tip("Rate of 0: free model or no rate listed.", muted: true)
  }
  var lines = ["Reference rate:"] + rates.map { "\($0.label): \(rateText($0.rate)) US$ / M tokens" }
  let above = rates.compactMap { rate in
    rate.above.map { "\(rate.label): \(rateText($0)) US$ / M tokens" }
  }
  if !above.isEmpty { lines += ["Above 200k tokens:"] + above }
  if let fast = pricing.fastMultiplier { lines.append("Fast mode: ×\(rateText(fast))") }
  lines += ["", "(may differ from the displayed cost)"]
  return tip(lines.joined(separator: "\n"), muted: false)
}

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

/// The rates downloaded by the last online scans, by model, kept for the next launch apart from
/// the period reports (`model-rates.json`), as Windows keeps them with its cached reports
/// (`cachedPricing`): offline mode and a failed download never write here, and a damaged rate is
/// skipped alone.
struct ModelRatesFile {
  let directory: URL
  var url: URL { directory.appendingPathComponent("model-rates.json") }

  /// One saved rate, nil when it lacks a base rate or holds something other than numbers.
  private struct Entry: Decodable {
    let rates: ModelPricing?
    init(from decoder: Decoder) throws { rates = try? ModelPricing(from: decoder) }
  }

  /// nil without a readable file.
  func load() -> [String: ModelPricing]? {
    guard let data = try? Data(contentsOf: url),
      let entries = try? JSONDecoder().decode([String: Entry].self, from: data)
    else { return nil }
    return entries.compactMapValues(\.rates)
  }

  func save(_ rates: [String: ModelPricing]) throws {
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(rates).write(to: url, options: .atomic)
  }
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
        tr(
          "Codex Auto-review: it checks the agent's actions before allowing them. It has no rate of its own, so it is estimated at the rate of \($0), the model OpenAI announced for these reviews.",
          "Revue automatique de Codex : elle vérifie les actions de l'agent avant de les autoriser. Sans tarif propre, elle est estimée au tarif de \($0), le modèle annoncé par OpenAI pour ces revues."
        ),
        "",
      ]
    } ?? []
  func tip(_ body: String, muted: Bool) -> (text: String, muted: Bool) {
    ((intro + [body]).joined(separator: "\n"), muted)
  }
  guard let pricing else {
    return tip(tr("Unknown rate for this model.", "Tarif inconnu pour ce modèle."), muted: true)
  }
  let rates: [(label: String, rate: Double, above: Double?)] = [
    (tr("Input", "Entrée"), pricing.input, pricing.inputAbove200k),
    (tr("Output", "Sortie"), pricing.output, pricing.outputAbove200k),
    (tr("Cache write", "Écriture cache"), pricing.cacheWrite, pricing.cacheWriteAbove200k),
    (tr("Cache read", "Lecture cache"), pricing.cacheRead, pricing.cacheReadAbove200k),
  ]
  if rates.allSatisfy({ $0.rate == 0 && ($0.above ?? 0) == 0 }) {
    return tip(
      tr("Rate of 0: free model or no rate listed.", "Tarif à 0 : modèle gratuit ou non tarifé."),
      muted: true)
  }
  func rateLine(_ label: String, _ rate: Double) -> String {
    tr("\(label): \(rateText(rate)) US$ / M tokens", "\(label) : \(rateText(rate)) $US / M tokens")
  }
  var lines =
    [tr("Reference rate:", "Tarif de référence :")] + rates.map { rateLine($0.label, $0.rate) }
  let above = rates.compactMap { rate in rate.above.map { rateLine(rate.label, $0) } }
  if !above.isEmpty {
    lines += [tr("Above 200k tokens:", "Au-delà de 200\u{00A0}000 tokens :")] + above
  }
  if let fast = pricing.fastMultiplier {
    lines.append(tr("Fast mode: ×\(rateText(fast))", "Mode rapide : ×\(rateText(fast))"))
  }
  lines += [
    "", tr("(may differ from the displayed cost)", "(pas forcément celui du coût affiché)"),
  ]
  return tip(lines.joined(separator: "\n"), muted: false)
}

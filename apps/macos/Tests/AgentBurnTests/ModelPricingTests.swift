import Foundation
import Testing

@testable import AgentBurn

@Test func summaryDecodesModelPricing() throws {
  let report = try JSONDecoder().decode(
    SummaryReport.self,
    from: Data(
      #"""
      {"totals":{"totalCost":1,"totalTokens":2},"agents":[],"models":[],
       "pricing":{"m":{"input":3,"output":15,"cacheWrite":3.75,"cacheRead":0.3,"inputAbove200k":6}}}
      """#.utf8))
  #expect(report.pricing?["m"]?.inputAbove200k == 6)
}

@Test func pricingTipListsTheRatesAsTheWindowsAppDoes() {
  let pricing = ModelPricing(
    input: 3, output: 15, cacheWrite: 3.75, cacheRead: 0.3, inputAbove200k: 6, fastMultiplier: 2)
  let tip = modelPricingTip(pricing, model: "m")
  #expect(!tip.muted)
  let lines = tip.text.components(separatedBy: "\n")
  #expect(lines.first == "Reference rate:")
  #expect(lines.contains("Input: 3 US$ / M tokens"))
  #expect(lines.contains("Above 200k tokens:"))
  #expect(lines.contains("Fast mode: ×2"))
  #expect(lines.last == "(may differ from the displayed cost)")
}

@Test func pricingTipGreysUnknownAndFreeModels() {
  #expect(modelPricingTip(nil, model: "m") == ("Unknown rate for this model.", true))
  let free = ModelPricing(input: 0, output: 0, cacheWrite: 0, cacheRead: 0)
  #expect(modelPricingTip(free, model: "m").muted)
}

@Test func autoReviewKeepsCodexNameAndSaysHowItIsPriced() {
  #expect(modelDisplayName("codex-auto-review@gpt-5") == "codex-auto-review")
  #expect(modelDisplayName("gpt-5") == "gpt-5")
  #expect(modelPricingTip(nil, model: "codex-auto-review@gpt-5").text.contains("rate of gpt-5"))
}

@Test func modelRowsSortLikeTheWindowsTable() {
  let rows = [
    ModelUsage(model: "b", totalCost: 2, totalTokens: 50),
    ModelUsage(model: "a", totalCost: 2, totalTokens: 10),
    ModelUsage(model: "c", totalCost: 9, totalTokens: 5),
  ]
  #expect(sortModelRows(rows, by: .spend, descending: true).map(\.model) == ["c", "a", "b"])
  #expect(sortModelRows(rows, by: .tokens, descending: true).map(\.model) == ["b", "a", "c"])
  #expect(sortModelRows(rows, by: .model, descending: false).map(\.model) == ["a", "b", "c"])
  #expect(sortModelRows(rows, by: .model, descending: true).map(\.model) == ["c", "b", "a"])
}

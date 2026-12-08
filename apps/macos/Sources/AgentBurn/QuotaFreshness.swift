import Foundation

extension UsageStore {
  func quotaIsStale(at date: Date) -> Bool {
    guard remainingPercent != nil, let shownQuotaSource else { return false }
    return quotaIsStale(shownQuotaSource, at: date)
  }

  /// The harness's quota is not from a reading of the last minute and a half, or its last read
  /// failed.
  func quotaIsStale(_ source: QuotaSource, at date: Date) -> Bool {
    if source == .cursor {
      if let forecast = forecast(for: "cursor"), forecast.isLive {
        return !forecast.isFresh(at: date) || quotaError(for: "cursor") != nil
      }
      guard let updated = updated["summary"] else { return true }
      return date.timeIntervalSince(updated) > 90 || errors["summary"] != nil
    }
    return forecast(for: source.rawValue)?.isFresh(at: date) != true
      || quotaError(for: source.rawValue) != nil
  }
}

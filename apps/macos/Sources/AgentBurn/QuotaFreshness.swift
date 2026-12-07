import Foundation

extension UsageStore {
  func quotaIsStale(at date: Date) -> Bool {
    guard remainingPercent != nil, let shownQuotaSource else { return false }
    if shownQuotaSource == .cursor {
      if let forecast = forecast(for: "cursor"), forecast.isLive {
        return !forecast.isFresh(at: date) || quotaError(for: "cursor") != nil
      }
      guard let updated = updated["summary"] else { return true }
      return date.timeIntervalSince(updated) > 90 || errors["summary"] != nil
    }
    return forecast(for: shownQuotaSource.rawValue)?.isFresh(at: date) != true
      || quotaError(for: shownQuotaSource.rawValue) != nil
  }
}

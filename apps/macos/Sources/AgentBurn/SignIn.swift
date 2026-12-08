import Foundation

/// The sign-in warnings of the Windows app (`apps/windows/src/signIn.ts`), from the dates the
/// collector keeps beside the quota readings.
/// `ended`: the quota is lost. `over` (Claude Code only): no longer renewable, the last access
/// still reads the quota for a few hours. `soon`: ends within the warning time.
enum SignInState: Equatable { case ended, over, soon }

struct SignInAlert: Equatable {
  let agent: String
  let endsAt: Date
  let state: SignInState
}

/// The Windows app's warning times: a Claude Code sign-in 3 days before it stops being
/// renewable; a Codex access token 2 days before it expires (Codex renews it when it starts,
/// but only once its last renewal is eight days old).
func signInWarning(for agent: String) -> TimeInterval {
  (agent == "codex" ? 2 : 3) * 86_400
}

func signInAlert(agent: String, end: SignInEnd?, now: Date) -> SignInAlert? {
  guard let end, end.endsAt.isFinite, end.endsAt > 0 else { return nil }
  let date = Date(timeIntervalSince1970: end.endsAt / 1000)
  if end.ended { return SignInAlert(agent: agent, endsAt: date, state: .ended) }
  guard date.timeIntervalSince(now) <= signInWarning(for: agent) else { return nil }
  if date > now { return SignInAlert(agent: agent, endsAt: date, state: .soon) }
  // A Codex token past its end no longer reads the quota: the next read says so.
  return agent == "claude" ? SignInAlert(agent: agent, endsAt: date, state: .over) : nil
}

/// The verdict and what to do, in the Windows app's words: yellow before the quota is lost, red
/// once it is, as Windows' notices.
func signInVerdict(_ alert: SignInAlert, now: Date) -> ClaudeVerdict {
  let date = alert.endsAt.formatted(
    .appDateTime.weekday(.abbreviated).day(.twoDigits).month(.twoDigits).hour().minute())
  let left = quotaDurationLabel(alert.endsAt.timeIntervalSince(now))
  if alert.agent == "codex" {
    if alert.state == .ended {
      return ClaudeVerdict(
        atRisk: true, headline: "Codex sign-in expired.",
        detail:
          "It expired on \(date), so the quota is not read. Run codex in Terminal to renew it, or codex login if that is not enough."
      )
    }
    return ClaudeVerdict(
      atRisk: true, headline: "Codex sign-in expiring soon.",
      detail:
        "It expires in \(left) (\(date)) unless Codex is started by then. Run codex in Terminal to renew it.",
      warning: true)
  }
  switch alert.state {
  case .ended:
    return ClaudeVerdict(
      atRisk: true, headline: "Claude Code sign-in expired.",
      detail:
        "It stopped being renewable on \(date), so the quota is not read. Run claude, then /login in Terminal."
    )
  case .over:
    return ClaudeVerdict(
      atRisk: true, headline: "Claude Code sign-in expiring soon.",
      detail:
        "It stopped being renewable on \(date): the quota will stop within a few hours. Run claude, then /login in Terminal.",
      warning: true)
  case .soon:
    return ClaudeVerdict(
      atRisk: true, headline: "Claude Code sign-in expiring soon.",
      detail:
        "It expires in \(left) (\(date)). Run claude, then /login in Terminal to extend it.",
      warning: true)
  }
}

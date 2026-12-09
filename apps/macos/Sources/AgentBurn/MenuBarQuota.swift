import SwiftUI

/// What the menu bar shows beside the logo, as `trayIcon` on Windows: nothing, the lowest quota
/// of every harness read, or one harness's quota.
enum MenuBarIcon: String, CaseIterable, Identifiable {
  case logo, all, claude, codex, cursor
  var id: String { rawValue }
  var label: String {
    switch self {
    case .logo: tr("Logo only", "Logo seul")
    case .all: tr("All harnesses", "Tous les harness")
    default: harnessName(rawValue)
    }
  }
}

/// The quota shown, as `trayWindow` on Windows.
enum MenuBarWindow: String, CaseIterable, Identifiable {
  case tightest, session, weekly
  var id: String { rawValue }
  var label: String {
    switch self {
    case .tightest: tr("Lowest", "Le plus bas")
    case .session: tr("5-hour session", "Session 5 h")
    case .weekly: tr("Week or month", "Semaine ou mois")
    }
  }
  var hint: String {
    switch self {
    case .tightest:
      tr(
        "The lower of the two, 5-hour session or week (or month): the menu bar switches between them by itself.",
        "Le plus bas des deux, session 5 h ou semaine (ou mois) : la barre des menus passe de l'un à l'autre toute seule."
      )
    case .session:
      tr(
        "A session not started yet has all of its quota: the menu bar then shows the logo alone. Cursor has no session and shows its own quota.",
        "Une session pas encore commencée a tout son quota : la barre des menus montre alors le logo seul. Cursor n'a pas de session et montre son propre quota."
      )
    case .weekly:
      tr(
        "The quota of the week, or of the month for Codex Free, whatever the session.",
        "Le quota de la semaine, ou du mois pour Codex en gratuit, quelle que soit la session.")
    }
  }
}

/// What is left of one harness now, for the menu bar, and whether each reading is old.
struct MenuBarReading: Equatable {
  let weekly: Double
  let session: Double
  let stale: Bool
  var sessionStale: Bool? = nil
}

/// The figure beside the logo, and whether its reading is old.
struct MenuBarFigure: Equatable {
  let value: Int
  let stale: Bool
}

/// What is left of a window now, as `remainingNow` on Windows: all of it with no reading (a
/// session not under way) or once the window has reset since its reading.
func remainingNow(_ forecast: Forecast?, at now: Date) -> Double {
  guard let forecast, now < forecast.reset else { return 100 }
  return forecast.remaining
}

/// The lowest of the readings for the window chosen, as `trayPercent` on Windows (of equal ones,
/// a fresh one); none when nothing is read or when all of the quota is left, so the logo shows
/// alone.
func menuBarFigure(_ readings: [MenuBarReading], window: MenuBarWindow) -> MenuBarFigure? {
  var shown: (value: Double, stale: Bool)?
  for reading in readings {
    let session = (reading.session, reading.sessionStale ?? reading.stale)
    let weekly = (reading.weekly, reading.stale)
    let (value, stale) =
      switch window {
      case .session: session
      case .weekly: weekly
      case .tightest: reading.session < reading.weekly ? session : weekly
      }
    if let current = shown, value > current.value || (value == current.value && stale) {
      continue
    }
    shown = (value, stale)
  }
  guard let shown else { return nil }
  let value = Int(shown.value.rounded())
  return value >= 100 ? nil : MenuBarFigure(value: value, stale: shown.stale)
}

extension UsageStore {
  /// The menu bar's figure now; nil shows the logo alone.
  var menuBarFigure: MenuBarFigure? {
    let sources: [QuotaSource] =
      switch menuBarIcon {
      case .logo: []
      case .all: QuotaSource.allCases
      default: QuotaSource(rawValue: menuBarIcon.rawValue).map { [$0] } ?? []
      }
    let readings = sources.filter { !disabledHarnesses.contains($0.rawValue) }.compactMap {
      menuBarReading(for: $0, at: quotaCheckDate)
    }
    return AgentBurn.menuBarFigure(readings, window: menuBarWindow)
  }

  func menuBarReading(for source: QuotaSource, at now: Date) -> MenuBarReading? {
    // This Mac's own quotas, whatever device the window shows.
    let forecast = forecast(for: source.rawValue)
    // As on Windows, a reading whose read keeps failing goes after five minutes, so it cannot
    // hold the lowest figure until its cycle ends; the session's reading as well.
    let failing = quotaError(for: source.rawValue) != nil
    func kept(_ reading: Forecast?) -> Forecast? {
      reading.flatMap { !failing || now.timeIntervalSince($0.observedAt) < 300 ? $0 : nil }
    }
    if failing, kept(forecast) == nil { return nil }
    guard
      let weekly = forecast.map({ remainingNow($0, at: now) })
        ?? remainingQuota(
          for: source, forecast: nil, cursorAccount: ownSummary?.cursorAccount,
          claudeAccount: ownSummary?.claudeAccount)
    else { return nil }
    let stale = quotaIsStale(source, at: now)
    // Cursor has no session: its own quota stands for both.
    guard source != .cursor else {
      return MenuBarReading(weekly: weekly, session: weekly, stale: stale)
    }
    // As the quota pills: no session beside a monthly quota, and the session's own reading says
    // whether it is old.
    let monthly = forecast.map { isMonthlyQuota($0.window.windowMinutes) } ?? false
    let session = monthly ? nil : kept(self.forecast(for: sessionQuotaAgent(source.rawValue)))
    return MenuBarReading(
      weekly: weekly, session: remainingNow(session, at: now), stale: stale,
      sessionStale: stale || session.map { !$0.isFresh(at: now) } ?? false)
  }
}

/// The logo, and the quota left beside it in the menu bar's own colour, dimmed when its reading
/// is old.
struct MenuBarLabel: View {
  let figure: MenuBarFigure?
  var body: some View {
    HStack(spacing: 4) {
      Image(nsImage: AppLogo.menuBar())
        .resizable()
        .renderingMode(.original)
        .frame(width: 18, height: 18)
      if let figure {
        // "28%" in both languages: the menu bar has little room beside the notch.
        Text("\(figure.value)%").monospacedDigit().opacity(figure.stale ? 0.45 : 1)
      }
    }
    .accessibilityLabel(
      "AI Usage Radar"
        + (figure.map {
          " " + percentText("\($0.value)") + tr(" left", " restant")
            + ($0.stale ? tr(", last reading", ", dernier relevé") : "")
        } ?? ""))
  }
}

/// The menu bar settings, as the notification-area icon on Windows, in the Startup card.
struct MenuBarSettings: View {
  @Environment(UsageStore.self) private var store
  var body: some View {
    @Bindable var store = store
    VStack(spacing: 0) {
      SettingRow(
        tr("Menu bar icon", "Icône de la barre des menus"),
        tr(
          "Shows what is left of a harness quota, or the lowest of all of them. The logo shows alone when all of it is left, and the figure turns gray when the reading is old.",
          "Affiche le reste du quota d'un harness, ou le plus bas de tous. Le logo s'affiche seul quand tout le quota reste, et le chiffre passe en gris quand la lecture est ancienne."
        )
      ) {
        Picker(tr("Menu bar icon", "Icône de la barre des menus"), selection: $store.menuBarIcon) {
          ForEach(MenuBarIcon.allCases) { Text($0.label).tag($0) }
        }
        .labelsHidden().fixedSize()
      }
      if store.menuBarIcon != .logo {
        SettingRow(tr("Quota shown", "Quota affiché"), store.menuBarWindow.hint) {
          Picker(tr("Quota shown", "Quota affiché"), selection: $store.menuBarWindow) {
            ForEach(MenuBarWindow.allCases) { Text($0.label).tag($0) }
          }
          .labelsHidden().fixedSize()
        }
      }
    }
  }
}

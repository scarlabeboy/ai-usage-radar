import SwiftUI

enum BurnTheme {
  static let background = Color(nsColor: .windowBackgroundColor)
  static let surface = Color(nsColor: .controlBackgroundColor)
  static let elevated = Color(nsColor: .quaternaryLabelColor).opacity(0.12)
  static let ink = Color.primary
  static let muted = Color.secondary
  static let accent = Color.accentColor
  static let green = Color.green
  static let line = Color(nsColor: .separatorColor).opacity(0.5)
  static let grid = Color(nsColor: .separatorColor)
  /// The accent of the colour theme chosen in Settings (`--accent` on Windows), Aquamarine by
  /// default. The palette colours are read at each draw: the windows are rebuilt when it changes.
  static var radar: Color { Palette.current.colors.accent.color }
  /// Text on the accent (`--on-accent`): dark on the light grey of Graphite in dark mode.
  static var onAccent: Color { Palette.current.colors.onAccent.color }
  /// The card title icons that follow the theme (`--title-accent`).
  static var titleAccent: Color { Palette.current.colors.titleAccent.color }
  /// The models' pricing badges (`--pricing-tone`).
  static var pricingTone: Color { Palette.current.colors.pricingTone.color }
  /// The first series of a chart (`--chart-1`).
  static var chart1: Color { Palette.current.colors.chart1.color }
  /// The page chosen in the side bar (`--nav-selected`): a darker shade of the accent.
  static var navSelected: Color { Palette.current.colors.navSelected.color }
  /// The title of the current device's frame: the title accent, its darker shade in light mode.
  static var frameTitle: Color {
    let colors = Palette.current.colors
    return Palette.Tone(colors.titleAccent.dark, colors.navSelected.light).color
  }
  /// The tints of the Windows app's card pictograms (`TONES` in apps/windows/src/TitleIcons.tsx).
  static let tokens = Color(red: 0x4f / 255, green: 0x7c / 255, blue: 0xff / 255)
  static let rate = Color(red: 0x2e / 255, green: 0xd5 / 255, blue: 0x73 / 255)
  static let models = Color(red: 0xc4 / 255, green: 0x4d / 255, blue: 0xff / 255)
  static let subscription = Color(red: 0xf4 / 255, green: 0xd3 / 255, blue: 0x5e / 255)
  static let monitor = Color(red: 0x2e / 255, green: 0xc4 / 255, blue: 0xb6 / 255)
  /// The contrasting series of a chart (`--chart-4`): orange, or teal beside Amber's orange.
  static var warm: Color { Palette.current.colors.chart4.color }
  static let card = adaptiveQuotaColor(
    light: NSColor(white: 1, alpha: 0.9), dark: NSColor(white: 1, alpha: 0.055))
  static let cardStroke = adaptiveQuotaColor(
    light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.08))
  static let track = adaptiveQuotaColor(
    light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.1))
  static let hover = adaptiveQuotaColor(
    light: NSColor(white: 0, alpha: 0.04), dark: NSColor(white: 1, alpha: 0.05))
  /// Recessed panels inside a card.
  static let inset = adaptiveQuotaColor(
    light: NSColor(white: 0, alpha: 0.025), dark: NSColor(white: 0, alpha: 0.16))
  // Pace status: recorded remaining above the ideal line is ahead, below is behind.
  static let ahead = Color.green
  static let behind = Color.red
  /// A warning before something is lost, as `--pill-mid-text` in the Windows app (`notice warn`).
  static let warn = adaptiveQuotaColor(
    light: NSColor(red: 0x7a / 255, green: 0x45 / 255, blue: 0, alpha: 1),
    dark: NSColor(red: 0xf4 / 255, green: 0xb7 / 255, blue: 0x40 / 255, alpha: 1))

  /// Windows' `--ok`, `--warn` and `--danger`, for a tone of `scopedLimitTone`.
  static func quotaTone(_ tone: QuotaPillTone) -> Color {
    switch tone {
    case .ok: adaptiveQuotaColor(light: rgb(0x1f9d55), dark: rgb(0x2ed573))
    case .mid: warnBar
    case .bad, .stale: adaptiveQuotaColor(light: rgb(0xd63447), dark: rgb(0xff5d6c))
    }
  }
  /// Windows' `--warn`: an orange bar or a late notice, where `warn` is a text colour.
  static let warnBar = adaptiveQuotaColor(light: rgb(0xb7791f), dark: rgb(0xe3a23c))

  /// The quota pills of the Windows side bar (`--pill-*` in styles.css): text and tint per tone,
  /// and the solid colour they take on the selected row.
  static func pill(_ tone: QuotaPillTone) -> (text: Color, tint: Color, solid: Color) {
    switch tone {
    case .ok:
      (
        adaptiveQuotaColor(light: rgb(0x075a2a), dark: rgb(0x2ed573)),
        adaptiveQuotaColor(light: rgb(0x1f9d55, 0.36), dark: rgb(0x2ed573, 0.28)),
        Color(nsColor: rgb(0x1f9d55))
      )
    case .mid:
      (
        warn, adaptiveQuotaColor(light: rgb(0xeb9614, 0.42), dark: rgb(0xf4b740, 0.28)),
        Color(nsColor: rgb(0xb7791f))
      )
    case .bad:
      (
        adaptiveQuotaColor(light: rgb(0x920d1c), dark: rgb(0xff5d6c)),
        adaptiveQuotaColor(light: rgb(0xe12d41, 0.32), dark: rgb(0xff5d6c, 0.28)),
        Color(nsColor: rgb(0xd63447))
      )
    case .stale:
      (
        adaptiveQuotaColor(light: rgb(0x55555f), dark: rgb(0xc4c4cb)),
        adaptiveQuotaColor(light: rgb(0x6b6b76, 0.22), dark: rgb(0x9a9aa2, 0.28)),
        Color(nsColor: rgb(0x6b6b76))
      )
    }
  }

  private static func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
      red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
      blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
  }

  // Compact quota text and chart strokes must stay legible on menu material in both appearances.
  static let quotaMuted = adaptiveQuotaColor(
    light: NSColor(white: 0.38, alpha: 1), dark: NSColor(white: 0.68, alpha: 1))
  private static let quotaClaude = adaptiveQuotaColor(
    light: NSColor(red: 0.55, green: 0.26, blue: 0.02, alpha: 1), dark: .systemOrange)

  static func quotaColor(for agent: String) -> Color {
    agent == "claude"
      ? quotaClaude
      : adaptiveQuotaColor(
        light: NSColor(red: 0.04, green: 0.43, blue: 0.18, alpha: 1), dark: .systemGreen)
  }

  private static func adaptiveQuotaColor(light: NSColor, dark: NSColor) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
      })
  }

  static func color(for agent: String) -> Color {
    switch agent {
    case "codex": green
    case "claude": .orange
    case "cursor": .purple
    case "opencode": .indigo
    case "openclaw": .red
    case "droid": .teal
    case "gemini": .blue
    case "pi": .yellow
    case "kimi": .cyan
    case "amp": .pink
    default: .gray
    }
  }
}

struct HarnessIcon: View {
  let agent: String
  var size: CGFloat = 32
  var body: some View {
    Group {
      if let image = BrandImages.images[agent] {
        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
      } else {
        Text(String(harnessName(agent).prefix(2))).font(
          .system(size: size * 0.4, weight: .semibold)
        )
        .foregroundStyle(.secondary)
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

struct StatusBadge: View {
  let text: String
  var color: Color = BurnTheme.green
  var body: some View {
    HStack(spacing: 5) {
      Circle().fill(color).frame(width: 5, height: 5)
      Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1).fixedSize()
    }
    .foregroundStyle(color)
    .padding(.horizontal, 9).padding(.vertical, 5)
    .background(color.opacity(0.09), in: Capsule())
  }
}

struct SectionLabel: View {
  let title: String
  var detail: String = ""
  var body: some View {
    HStack {
      Text(title).font(.system(size: 14, weight: .semibold))
      Spacer()
      if !detail.isEmpty { Text(detail).font(.system(size: 11)).foregroundStyle(BurnTheme.muted) }
    }
  }
}

/// Bottom bar, as the Windows `StatusBar`: a dot for the state of the reading, when usage was last
/// read and when it is read next (or the failed read, in red), offline mode, and the version.
/// One state for the whole app, as Windows has one bar: the popover shows the same, and having
/// no toolbar it keeps its ⟳ here.
struct RefreshFooter: View {
  @Environment(UsageStore.self) private var store
  @ObservedObject private var updater = AppUpdater.shared
  var compact = false
  var body: some View {
    // Drawn again every 15 seconds, as on Windows; the clock is read now, not at the tick, which
    // would say "in 31 min" right after choosing 30.
    TimelineView(.periodic(from: .now, by: 15)) { _ in
      HStack(spacing: 8) {
        let error = store.scanError
        Circle()
          .fill(
            footerDot(
              loading: store.isLoading, failed: error != nil, updated: store.updated["summary"],
              autoRefresh: store.refreshMinutes > 0
            ).color
          )
          .frame(width: 7, height: 7)
        if !store.isLoading, let error {
          let text = tr(
            "This Mac: could not be read (\(error))",
            "Ce Mac : lecture impossible (\(errorText(error)))")
          Text(text).foregroundStyle(BurnTheme.behind).lineLimit(1).truncationMode(.tail)
            .burnTip(text)
        } else {
          // Cut with "…" when the popover is too narrow, whole in the tooltip.
          let text = footerStatusText(
            loading: store.isLoading, updated: store.updated["summary"], next: store.nextRefresh,
            autoRefresh: store.refreshMinutes > 0, now: .now)
          Text(text).lineLimit(1).truncationMode(.tail).burnTip(text)
        }
        Spacer(minLength: 8)
        if store.usesBuiltInPrices {
          Text(tr("Built-in prices", "Tarifs intégrés")).fixedSize().fontWeight(.semibold)
            .foregroundStyle(BurnTheme.ink)
            .padding(.horizontal, 8)
            .overlay(Capsule().strokeBorder(BurnTheme.line))
            .burnTip(
              tr(
                "The current prices could not be downloaded: costs use the prices built into this version (recent models may show $0). The app tries again at the next read.",
                "Les tarifs du jour n'ont pas pu être téléchargés : les coûts utilisent les tarifs intégrés à cette version (les modèles récents peuvent afficher 0 $). Nouvel essai à la prochaine lecture."
              ))
        }
        if store.offline {
          Text(tr("Offline", "Hors ligne")).fixedSize().fontWeight(.semibold).foregroundStyle(
            BurnTheme.ink
          )
          .padding(.horizontal, 8)
          .overlay(Capsule().strokeBorder(BurnTheme.line))
          .burnTip(
            tr(
              "No network call: quotas and updates paused (Settings › Sources)",
              "Aucun appel réseau : quotas et mises à jour suspendus (Réglages › Sources)"))
        }
        // A version found, as on Windows: its button opens Sparkle's window.
        if let version = updater.found, !store.offline {
          Button(tr("Version \(version) available · See", "Version \(version) disponible · Voir")) {
            updater.check()
          }
          .buttonStyle(.plain).fixedSize().fontWeight(.semibold).foregroundStyle(BurnTheme.radar)
          .disabled(!updater.canCheck)
          .burnTip(tr("See what's new before installing", "Voir les nouveautés avant d'installer"))
        }
        Text(bundleVersionText())
          .monospacedDigit().fixedSize()
          .accessibilityLabel(tr("App version", "Version de l'app"))
        if compact {
          Button {
            Task { await store.refreshAll(hard: true) }
          } label: {
            if store.isLoading { Text("…") } else { Image(systemName: "arrow.clockwise") }
          }
          .buttonStyle(.plain).disabled(store.isLoading)
          .burnTip(refreshHelp).accessibilityLabel(tr("Refresh usage", "Actualiser l'usage"))
        }
      }
    }
    .font(.system(size: 11)).foregroundStyle(compact ? BurnTheme.quotaMuted : BurnTheme.muted)
  }
}

/// The dot of the status bar, as `.statusbar .dot` on Windows.
enum FooterDot: Equatable {
  /// Never read.
  case none
  case busy, failed, ok
  /// Read, but the automatic refresh is off.
  case idle

  var color: Color {
    switch self {
    case .none: BurnTheme.muted
    case .busy: BurnTheme.radar
    case .failed: BurnTheme.behind
    case .ok: BurnTheme.green
    case .idle: BurnTheme.ink
    }
  }
}

func footerDot(loading: Bool, failed: Bool, updated: Date?, autoRefresh: Bool) -> FooterDot {
  if loading { return .busy }
  if failed { return .failed }
  guard updated != nil else { return .none }
  return autoRefresh ? .ok : .idle
}

/// The text of the status bar, as on Windows: "Updated at 14:32:05 · 3 min ago (next in 7 min)".
/// The next time is rounded up, never "in 0 min", and is left out once it is due.
func footerStatusText(loading: Bool, updated: Date?, next: Date?, autoRefresh: Bool, now: Date)
  -> String
{
  if loading { return tr("Updating…", "Mise à jour…") }
  guard let updated else { return tr("Not read yet", "Pas encore lu") }
  let clock = updated.formatted(.app(date: .omitted, time: .standard))
  let age = formatAge(now.timeIntervalSince(updated))
  var text = tr("Updated at \(clock) · \(age) ago", "Mis à jour à \(clock) · il y a \(age)")
  if !autoRefresh {
    text += tr(" (automatic refresh off)", " (actualisation auto désactivée)")
  } else if let next {
    let minutes = Int((next.timeIntervalSince(now) / 60).rounded(.up))
    if minutes > 0 { text += tr(" (next in \(minutes) min)", " (prochaine dans \(minutes) min)") }
  }
  return text
}

/// An age as the Windows `formatAge`: under a minute, minutes, hours, then days.
func formatAge(_ seconds: TimeInterval) -> String {
  let minutes = Int(max(0, seconds) / 60)
  if minutes < 1 { return tr("less than a minute", "moins d'une minute") }
  if minutes < 60 { return "\(minutes) min" }
  let hours = minutes / 60
  if hours < 24 { return "\(hours) h" }
  let days = hours / 24
  return tr("\(days) \(days > 1 ? "days" : "day")", "\(days) j")
}

/// Same text as the Windows refresh button; ⇧⌘R stays in the Usage menu.
var refreshHelp: String {
  tr("Refresh: ⌘R · Quotas only: ⇧⌘R", "Actualiser : ⌘R · Quotas seuls : ⇧⌘R")
}

struct ReportNotice: View {
  let message: String
  var body: some View { PageNotice(tone: BurnTheme.behind, text: errorText(message)) }
}

/// A notice at the top of a page, as `notice notice-flag` in the Windows app: on the ground of
/// the cards, outlined and written in its tone (yellow before something is lost, red once it
/// is), its title in bold. A read error, as `notice error`, has no icon. Only the verdicts of the
/// quota cards are filled.
struct PageNotice: View {
  let tone: Color
  var glyph: String? = nil
  var title: String? = nil
  let text: String
  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      if let glyph, let image = TitleGlyphs.images[glyph] {
        Image(nsImage: image).renderingMode(.template).resizable()
          .frame(width: 16, height: 16).padding(.top, 1)
      }
      (title.map { Text($0 + " ").fontWeight(.semibold) } ?? Text("")) + Text(text)
    }
    .font(.system(size: 13)).foregroundStyle(tone)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, 18).padding(.vertical, 14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(BurnTheme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tone.opacity(0.4))
    )
    .accessibilityElement(children: .combine)
  }
}

/// A sign-in to renew, at the top of its harness page as Windows' `SignInNotices`: in red once
/// the quota is lost, in yellow before.
struct SignInNotice: View {
  let alert: SignInAlert
  let now: Date
  var body: some View {
    let verdict = signInVerdict(alert, now: now)
    let ended = alert.state == .ended
    PageNotice(
      tone: ended ? BurnTheme.behind : BurnTheme.warn, glyph: ended ? "alert" : "clock",
      title: verdict.headline, text: verdict.detail)
  }
}

struct BurnCardModifier: ViewModifier {
  var padding: CGFloat = 16
  var radius: CGFloat = 14
  func body(content: Content) -> some View {
    content
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(BurnTheme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .strokeBorder(BurnTheme.cardStroke, lineWidth: 1)
      )
      .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
  }
}

extension View {
  func burnCard(padding: CGFloat = 16, radius: CGFloat = 14) -> some View {
    modifier(BurnCardModifier(padding: padding, radius: radius))
  }
}

struct IconBadge: View {
  let symbol: String
  var tint: Color = BurnTheme.titleAccent
  var size: CGFloat = 22
  /// A harness whose logo stands in for the glyph, as the quota cards' `QuotaIcon` on Windows.
  var brand: String? = nil
  var body: some View {
    glyph
      .foregroundStyle(tint)
      .frame(width: size, height: size)
      .background(
        tint.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
      )
      .accessibilityHidden(true)
  }

  @ViewBuilder private var glyph: some View {
    if let brand {
      HarnessIcon(agent: brand, size: size * 2 / 3)
        .clipShape(RoundedRectangle(cornerRadius: size / 6, style: .continuous))
    } else if let image = TitleGlyphs.images[symbol] {
      Image(nsImage: image).renderingMode(.template).resizable()
        .frame(width: size * 0.6, height: size * 0.6)
    } else {
      Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold))
    }
  }
}

struct CardHeader<Trailing: View>: View {
  let title: String
  var symbol: String? = nil
  var tint: Color = BurnTheme.titleAccent
  var brand: String? = nil
  @ViewBuilder var trailing: Trailing
  var body: some View {
    HStack(spacing: 8) {
      if let symbol { IconBadge(symbol: symbol, tint: tint, brand: brand) }
      Text(title).font(.system(size: 13, weight: .semibold))
      Spacer(minLength: 8)
      trailing.font(.system(size: 11)).foregroundStyle(BurnTheme.muted)
    }
  }
}

extension CardHeader where Trailing == EmptyView {
  init(title: String, symbol: String? = nil, tint: Color = BurnTheme.titleAccent) {
    self.init(title: title, symbol: symbol, tint: tint) { EmptyView() }
  }
}

struct MetricTile: View {
  let title: String
  let value: String
  var detail = ""
  var symbol: String? = nil
  var tint: Color = BurnTheme.titleAccent
  var compact = false
  var detailLines = 1
  var body: some View {
    VStack(alignment: .leading, spacing: compact ? 6 : 8) {
      HStack(spacing: 7) {
        if let symbol { IconBadge(symbol: symbol, tint: tint, size: compact ? 18 : 20) }
        // Shrinks a little rather than cut a longer French title ("Valeur mensuelle estimée").
        Text(title).font(.system(size: compact ? 11 : 12, weight: .medium))
          .foregroundStyle(compact ? BurnTheme.quotaMuted : BurnTheme.muted).lineLimit(1)
          .minimumScaleFactor(0.85)
      }
      Text(value)
        .font(.system(size: compact ? 21 : 24, weight: .semibold, design: .rounded))
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        .contentTransition(.numericText())
        .animation(.snappy, value: value)
      if !detail.isEmpty {
        Text(detail).font(.system(size: compact ? 10 : 11))
          .foregroundStyle(compact ? BurnTheme.quotaMuted : BurnTheme.muted)
          .lineLimit(detailLines).fixedSize(horizontal: false, vertical: detailLines > 1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

struct ShareBar: View {
  let value: Double
  var tint: Color = BurnTheme.radar
  var height: CGFloat = 5
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(BurnTheme.track)
        Capsule().fill(tint.gradient)
          .frame(width: max(height, geometry.size.width * clamped))
          .opacity(clamped > 0 ? 1 : 0)
      }
    }
    .frame(height: height)
    .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: clamped)
    .accessibilityHidden(true)
  }
  private var clamped: Double { max(0, min(1, value)) }
}

struct HoverRow: ViewModifier {
  @State private var hovering = false
  func body(content: Content) -> some View {
    content
      .padding(.horizontal, 8).padding(.vertical, 6)
      .background(
        hovering ? BurnTheme.hover : .clear,
        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
      )
      .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
      .onHover { hovering = $0 }
      .animation(.easeOut(duration: 0.12), value: hovering)
  }
}

extension View {
  func hoverRow() -> some View { modifier(HoverRow()) }
}

/// A quota pill's colour, as `pillClass` in the Windows app: under 20% left red, under 50% orange,
/// green above, grey when the reading is not live.
enum QuotaPillTone: Equatable {
  case ok, mid, bad, stale
}

func quotaPillTone(remaining: Double, stale: Bool) -> QuotaPillTone {
  if stale { return .stale }
  return remaining < 20 ? .bad : remaining < 50 ? .mid : .ok
}

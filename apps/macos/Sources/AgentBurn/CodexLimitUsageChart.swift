import Charts
import SwiftUI

struct LimitUsageDay: Codable, Sendable, Identifiable {
  let date: String
  let usedPercent: Double
  let surfaces: [LimitUsageSurface]
  let models: [LimitUsageModel]
  var id: String { date }
}

struct LimitUsageSurface: Codable, Sendable {
  let surface: String
  let usedPercent: Double
}

struct LimitUsageModel: Codable, Sendable {
  let model: String
  let speed: String?
  let usedPercent: Double
}

enum LimitUsageGrouping: String, CaseIterable, Identifiable {
  case surface, model
  var id: String { rawValue }
  var label: String { self == .surface ? "Surface" : tr("Model", "Modèle") }
}

struct LimitUsageSegment: Identifiable, Equatable {
  let date: Date
  let day: String
  let series: String
  let usedPercent: Double
  var id: String { day + series }
}

private let limitUsageSeriesLimit = 5
let limitUsageOtherSeries = "Other"

/// A series as shown: the surfaces keep their English names as keys, as on Windows the French
/// names some of them (`limit.surfaces` in fr.ts).
func limitUsageSeriesName(_ series: String) -> String {
  guard Lang.current == .fr else { return series }
  switch series {
  case limitUsageOtherSeries: return "Autres"
  case "Desktop app": return "Application de bureau"
  case "Desktop app (work)": return "Application de bureau (Work)"
  case "IDE extension": return "Extension IDE"
  case "Code review": return "Revue de code"
  case "Agent identity": return "Identité d'agent"
  case "Cloud (work)": return "Cloud (Work)"
  case "Mobile (work)": return "Mobile (Work)"
  default: return series
  }
}

func limitUsageSurfaceLabel(_ surface: String) -> String {
  switch surface {
  case "cli": "CLI"
  case "exec": "Exec"
  case "desktop_app": "Desktop app"
  case "work_desktop": "Desktop app (work)"
  case "vscode": "IDE extension"
  case "jetbrains": "JetBrains"
  case "web": "Cloud"
  case "work_web": "Cloud (work)"
  case "mobile": "Mobile"
  case "work_mobile": "Mobile (work)"
  case "github": "GitHub"
  case "github_code_review": "Code review"
  case "slack": "Slack"
  case "linear": "Linear"
  case "sdk": "SDK"
  case "agent_identity": "Agent identity"
  default: limitUsageOtherSeries
  }
}

func limitUsageModelLabel(_ model: LimitUsageModel) -> String {
  model.speed == "fast" ? model.model + " fast" : model.model
}

/// Stacked segments per day, keeping the largest series over the period and
/// folding the tail into "Other" so the legend stays readable.
func limitUsageSegments(_ days: [LimitUsageDay], grouping: LimitUsageGrouping)
  -> [LimitUsageSegment]
{
  let perDay: [(LimitUsageDay, [(String, Double)])] = days.map { day in
    let values =
      grouping == .surface
      ? day.surfaces.map { (limitUsageSurfaceLabel($0.surface), $0.usedPercent) }
      : day.models.map { (limitUsageModelLabel($0), $0.usedPercent) }
    return (day, values)
  }
  var totals: [String: Double] = [:]
  for (_, values) in perDay {
    for (series, percent) in values { totals[series, default: 0] += percent }
  }
  let kept = Set(
    totals.filter { $0.key != limitUsageOtherSeries }
      .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
      .prefix(limitUsageSeriesLimit).map(\.key))
  return perDay.flatMap { day, values -> [LimitUsageSegment] in
    guard let date = usageDayDate(day.date) else { return [] }
    var grouped: [String: Double] = [:]
    for (series, percent) in values {
      grouped[kept.contains(series) ? series : limitUsageOtherSeries, default: 0] += percent
    }
    return grouped.filter { $0.value > 0 }.sorted { $0.key < $1.key }.map {
      LimitUsageSegment(date: date, day: day.date, series: $0.key, usedPercent: $0.value)
    }
  }
}

/// The colours of the Codex series, as the Windows chart: the theme colour first, the fourth one
/// the warm `--chart-4`, and grey for "Other".
/// Read at each draw: the first one follows the colour theme.
private var limitSeriesColors: [Color] {
  [
    BurnTheme.chart1, BurnTheme.tokens, BurnTheme.models, BurnTheme.warm, BurnTheme.subscription,
  ]
}
private let limitOtherColor = Color(red: 0x8d / 255, green: 0x99 / 255, blue: 0xae / 255)

/// The weekly Codex limit each day used, stacked by surface (CLI, desktop app, IDE…) or by model.
/// Percentages are shares of one weekly limit; the data covers the whole account.
struct CodexLimitUsageChart: View {
  let days: [LimitUsageDay]
  @State private var grouping = LimitUsageGrouping.surface
  @State private var selected: Date?
  @State private var plotWidth: CGFloat = 0

  private var segments: [LimitUsageSegment] {
    limitUsageSegments(days, grouping: grouping)
  }
  /// Series by total, biggest first, "Other" always last.
  private var series: [(name: String, total: Double)] {
    var totals: [String: Double] = [:]
    for segment in segments { totals[segment.series, default: 0] += segment.usedPercent }
    return totals.sorted { lhs, rhs in
      if lhs.key == limitUsageOtherSeries { return false }
      if rhs.key == limitUsageOtherSeries { return true }
      return lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
    }.map { ($0.key, $0.value) }
  }
  private func color(_ name: String) -> Color {
    guard name != limitUsageOtherSeries,
      let index = series.firstIndex(where: { $0.name == name })
    else { return limitOtherColor }
    let colors = limitSeriesColors
    return colors[index % colors.count]
  }
  private var selectedDay: (date: Date, day: LimitUsageDay)? {
    guard let selected else { return nil }
    let key = quotaDayKey(selected)
    guard let day = days.first(where: { $0.date == key }), let date = usageDayDate(day.date)
    else { return nil }
    return (date, day)
  }
  private var total: Double { days.reduce(0) { $0 + $1.usedPercent } }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      CardHeader(title: limitChartTitle, symbol: "calendar", tint: BurnTheme.rate) {
        Picker(tr("Group by", "Regrouper par"), selection: $grouping) {
          ForEach(LimitUsageGrouping.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented).controlSize(.small).fixedSize().labelsHidden()
        .accessibilityLabel(tr("Group weekly quota use by", "Regrouper l'usage du quota hebdomadaire par"))
      }
      if total <= 0 {
        Text(
          tr(
            "No use of the quota over the last \(days.count) days.",
            "Aucune consommation du quota sur les \(days.count) derniers jours."))
          .font(.system(size: 12)).foregroundStyle(.secondary)
      } else {
        chart
        LegendFlow {
          ForEach(series, id: \.name) { entry in
            LimitLegendItem(
              color: color(entry.name),
              name: limitUsageSeriesName(entry.name) + " · "
                + percentText("\(Int((entry.total / total * 100).rounded()))")
                + tr(" of total", " du total"))
          }
        }
      }
      Text(
        tr(
          "Each bar is the share of the weekly quota used that day, all devices included, from the ChatGPT dashboard · read from this Mac. The last day is often incomplete: the dashboard updates with a delay.",
          "Chaque barre est la part du quota hebdomadaire consommée ce jour-là, tous les appareils confondus, d'après le tableau de bord ChatGPT · lu sur ce Mac. Le dernier jour est souvent incomplet : le tableau de bord se met à jour avec du retard."
        )
      )
      .font(.system(size: 11)).foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var chart: some View {
    let domain = limitPlotDomain(days.compactMap { usageDayDate($0.date) })
    let order = series.map(\.name)
    return Chart {
      // Biggest series first, so it sits at the bottom of every bar.
      ForEach(segments.sorted { order.firstIndex(of: $0.series) ?? 0 < order.firstIndex(of: $1.series) ?? 0 }) {
        segment in
        BarMark(
          x: .value("Day", segment.date, unit: .day),
          y: .value("Weekly limit", segment.usedPercent),
          width: limitBarWidth(plotWidth, domain: domain)
        )
        .foregroundStyle(color(segment.series))
        .opacity(selectedDay == nil || selectedDay?.day.date == segment.day ? 1 : 0.35)
        .accessibilityLabel(segment.day + " " + limitUsageSeriesName(segment.series))
        .accessibilityValue(limitPercentText(segment.usedPercent))
      }
      if let selectedDay {
        RuleMark(x: .value("Day", selectedDay.date, unit: .day))
          .foregroundStyle(BurnTheme.radar.opacity(0.25))
          .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
          .annotation(
            position: .top, spacing: 4,
            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
          ) {
            let parts = segments.filter { $0.day == selectedDay.day.date }
              .sorted { order.firstIndex(of: $0.series) ?? 0 < order.firstIndex(of: $1.series) ?? 0 }
            LimitBubble(
              title: limitDayLabel(selectedDay.date),
              total: parts.reduce(0) { $0 + $1.usedPercent },
              rows: parts.map { (color($0.series), limitUsageSeriesName($0.series), $0.usedPercent) })
          }
      }
    }
    .limitChartStyle(domain: domain, plotWidth: $plotWidth, selected: $selected)
  }
}

extension View {
  /// Keeps `width` at the chart's plot width, to size its bars.
  /// Reads the plot's width and draws `axisLabels` under the plot, each centred on its date.
  func readingPlotWidth(
    _ width: Binding<CGFloat>, axisLabels: [(at: Date, text: String)] = [],
    labelColor: Color = .secondary
  ) -> some View {
    chartOverlay { proxy in
      GeometryReader { geometry in
        let frame = proxy.plotFrame.map { geometry[$0] }
        let plot = frame?.width ?? geometry.size.width
        Color.clear
          .onAppear { width.wrappedValue = plot }
          .onChange(of: plot) { _, value in width.wrappedValue = value }
        if let frame {
          ForEach(Array(axisLabels.enumerated()), id: \.offset) { _, label in
            if let x = proxy.position(forX: label.at) {
              Text(label.text).font(.caption).foregroundStyle(labelColor).fixedSize()
                .position(x: frame.minX + x, y: frame.maxY + 12)
            }
          }
        }
      }
      .allowsHitTesting(false)
    }
  }
}

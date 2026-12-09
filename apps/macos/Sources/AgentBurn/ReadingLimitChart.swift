import Charts
import SwiftUI

/// How much of a weekly limit one day used, worked out from the app's own quota readings, for a
/// harness whose provider gives no daily figures (Claude). Ported from `limitDays.ts` of the
/// Windows app: while the app is closed nothing is read, and what was used in the meantime is
/// counted on the day of the next reading, marked as approximate.
struct LimitDay: Equatable, Identifiable {
  /// `YYYY-MM-DD`, local time.
  let date: String
  /// Used between two readings of that same day.
  var measured: Double = 0
  /// Used since a reading of an earlier day, or since a reset of an earlier day.
  var approx: Double = 0
  /// At least one reading that day: a day without any is unknown, not unused.
  var read = false
  var id: String { date }
  var total: Double { measured + approx }
}

/// One weekly cycle of readings: when its window started, and its readings, oldest first, the
/// first one after a reset inside the cycle marked.
struct LimitCycle {
  let start: Date
  let samples: [(date: Date, used: Double, reset: Bool)]
}

/// The cycles of a harness's weekly readings: readings whose window starts within five minutes of
/// each other share a cycle, as `cycleConsistentReadings` groups them. A monthly window (Codex
/// Free) is not a weekly cycle, as `weeklyCycles` in the Windows app.
func limitCycles(_ readings: [QuotaReading]) -> [LimitCycle] {
  var cycles: [LimitCycle] = []
  for reading in readings
  where reading.window.windowMinutes >= 2 * 24 * 60 && !isMonthlyQuota(reading.window.windowMinutes)
  {
    let sample = (date: reading.date, used: reading.window.usedPercent, reset: reading.reset)
    if let last = cycles.last, abs(reading.windowStart.timeIntervalSince(last.start)) <= 300 {
      cycles[cycles.count - 1] = LimitCycle(start: last.start, samples: last.samples + [sample])
    } else {
      cycles.append(LimitCycle(start: reading.windowStart, samples: [sample]))
    }
  }
  return cycles
}

/// The last `days` days up to `now`, from the first day read.
func limitDays(_ cycles: [LimitCycle], now: Date, days: Int = 30) -> [LimitDay] {
  var byDay: [String: LimitDay] = [:]
  // `used` is the highest reading of the cycle so far: a reading may dip by a point (two sources
  // a point apart), and climbing back to that peak is no new use. After a reset inside the cycle,
  // the use counts again from 0.
  var previous: (date: Date, used: Double, cycle: Int)?
  for (index, cycle) in cycles.enumerated() {
    for sample in cycle.samples {
      let day = quotaDayKey(sample.date)
      byDay[day, default: LimitDay(date: day)].read = true
      let sameCycle = previous?.cycle == index
      let from = sameCycle ? previous!.date : cycle.start
      let since = sameCycle && !sample.reset ? previous!.used : 0
      let used = max(0, sample.used - since)
      // The first reading of all says nothing about when its usage happened, unless the cycle
      // started that same day: it is the starting point, not a day's use.
      if previous != nil || quotaDayKey(from) == day {
        if quotaDayKey(from) == day {
          byDay[day]!.measured += used
        } else {
          byDay[day]!.approx += used
        }
      }
      previous = (sample.date, max(since, sample.used), index)
    }
  }
  guard let firstRead = byDay.keys.min() else { return [] }
  let calendar = Calendar.current
  let today = calendar.startOfDay(for: now)
  return (0..<days).reversed().compactMap { offset in
    guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
    let key = quotaDayKey(date)
    return key < firstRead ? nil : byDay[key] ?? LimitDay(date: key)
  }
}

/// The weekly Claude limit each day used, from the app's own readings: no split, and a lighter
/// part for what was used while the app was closed, counted on the next day read.
struct ReadingLimitChart: View {
  let days: [LimitDay]
  let color: Color
  @State private var selected: Date?
  @State private var plotWidth: CGFloat = 0

  private var total: Double { days.reduce(0) { $0 + $1.total } }
  private var points: [(date: Date, day: LimitDay)] {
    days.compactMap { day in usageDayDate(day.date).map { ($0, day) } }
  }
  private var selectedPoint: (date: Date, day: LimitDay)? {
    guard let selected else { return nil }
    let key = quotaDayKey(selected)
    return points.first { $0.day.date == key }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      CardHeader(title: limitChartTitle, symbol: "calendar", tint: BurnTheme.rate)
      if total <= 0 {
        Text(
          tr(
            "Not enough readings yet to count a day’s use.",
            "Pas encore assez de relevés pour compter l'usage d'une journée.")
        )
        .font(.system(size: 12)).foregroundStyle(.secondary)
      } else {
        chart
        LegendFlow {
          LimitLegendItem(color: color, name: tr("Read during the day", "Relevé dans la journée"))
          LimitLegendItem(
            color: color.opacity(0.4),
            name: tr("Approximate (app closed)", "Approximatif (application fermée)"))
        }
      }
      Text(
        tr(
          "Worked out from the app’s readings, for the whole Claude account, without a split. While the app is closed, usage is counted on the day of the next reading.",
          "Calculé depuis les relevés de l'application, pour tout le compte Claude, sans répartition. Quand elle est fermée, l'usage est compté le jour du relevé suivant."
        )
      )
      .font(.system(size: 11)).foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var chart: some View {
    let domain = limitPlotDomain(points.map(\.date))
    return Chart {
      ForEach(points, id: \.day.id) { point in
        ForEach(limitReadingParts(point.day, color: color), id: \.name) { part in
          BarMark(
            x: .value("Day", point.date, unit: .day),
            y: .value("Weekly limit", part.value),
            width: limitBarWidth(plotWidth, domain: domain)
          )
          .foregroundStyle(part.color)
          .opacity(selectedPoint == nil || selectedPoint?.day.id == point.day.id ? 1 : 0.35)
          .accessibilityLabel(point.day.date + " " + part.name)
          .accessibilityValue(limitPercentText(part.value))
        }
      }
      if let point = selectedPoint {
        RuleMark(x: .value("Day", point.date, unit: .day))
          .foregroundStyle(color.opacity(0.25))
          .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
          .annotation(
            position: .top, spacing: 4,
            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
          ) {
            let label = limitDayLabel(point.date)
            if point.day.read {
              LimitBubble(
                title: label, total: point.day.total,
                rows: limitReadingParts(point.day, color: color).map {
                  ($0.color, $0.name, $0.value)
                })
            } else {
              LimitBubble(
                title: label + tr(" · no reading", " · aucun relevé"), total: nil, rows: [])
            }
          }
      }
    }
    .limitChartStyle(domain: domain, plotWidth: $plotWidth, selected: $selected)
  }
}

/// The parts of a day's bar, measured first, the parts at zero left out.
private func limitReadingParts(_ day: LimitDay, color: Color) -> [(
  name: String, value: Double, color: Color
)] {
  [
    (tr("Read during the day", "Relevé dans la journée"), day.measured, color),
    (
      tr("Approximate (app closed)", "Approximatif (application fermée)"), day.approx,
      color.opacity(0.4)
    ),
  ].filter { $0.1 > 0 }
}

var limitChartTitle: String {
  tr("Daily use of the weekly quota", "Utilisation quotidienne du quota hebdomadaire")
}

/// "12.5%", one decimal, as the Windows tooltip.
func limitPercentText(_ value: Double) -> String {
  percentText(value.formatted(.appNumber.precision(.fractionLength(1))))
}

func limitDayLabel(_ date: Date) -> String {
  date.formatted(.appDateTime.month(.abbreviated).day())
}

/// From the first day to the last, a day's margin on each side so the end bars are whole.
func limitPlotDomain(_ dates: [Date]) -> ClosedRange<Date> {
  let calendar = spendCalendar()
  let today = calendar.startOfDay(for: .now)
  let first = dates.min() ?? today
  let last = dates.max() ?? today
  return spendPlotDomain(first...last, granularity: .daily, calendar: calendar)
}

func limitBarWidth(_ plotWidth: CGFloat, domain: ClosedRange<Date>) -> MarkDimension {
  let slots = spendSlotCount(domain, granularity: .daily, calendar: spendCalendar())
  return chartBarWidth(plotWidth: plotWidth, slots: slots).map { .fixed($0) } ?? .automatic
}

/// Legend items in rows, wrapping to the next row when the card is too narrow, as the Windows
/// legend wraps: long model names would otherwise widen the whole page.
struct LegendFlow: Layout {
  var spacing: CGFloat = 14
  var rowSpacing: CGFloat = 6

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(subviews, width: proposal.width ?? .infinity)
    let height = rows.map(\.height).reduce(0, +) + rowSpacing * CGFloat(max(0, rows.count - 1))
    return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var y = bounds.minY
    for row in arrange(subviews, width: bounds.width) {
      var x = bounds.minX
      for index in row.items {
        let size = itemSize(subviews[index], width: bounds.width)
        subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
        x += size.width + spacing
      }
      y += row.height + rowSpacing
    }
  }

  /// An item as wide as it asks, never wider than the row: a name too long for the card is cut
  /// rather than drawn past its edge.
  private func itemSize(_ item: LayoutSubview, width: CGFloat) -> CGSize {
    let ideal = item.sizeThatFits(.unspecified)
    guard ideal.width > width, width > 0 else { return ideal }
    return item.sizeThatFits(ProposedViewSize(width: width, height: ideal.height))
  }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> [(
    items: [Int], width: CGFloat, height: CGFloat
  )] {
    var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
    for index in subviews.indices {
      let size = itemSize(subviews[index], width: width)
      if let last = rows.last, !last.items.isEmpty, last.width + spacing + size.width <= width {
        rows[rows.count - 1] = (
          last.items + [index], last.width + spacing + size.width, max(last.height, size.height)
        )
      } else {
        rows.append(([index], size.width, size.height))
      }
    }
    return rows
  }
}

struct LimitLegendItem: View {
  let color: Color
  let name: String
  var body: some View {
    HStack(spacing: 5) {
      Circle().fill(color).frame(width: 7, height: 7)
      Text(name)
    }
    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize()
  }
}

/// The hover bubble of a quota-per-day bar: the day, its total when it stacks several parts, then
/// each part, as the spend chart's bubble.
struct LimitBubble: View {
  let title: String
  let total: Double?
  let rows: [(color: Color, name: String, value: Double)]
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
      if let total, rows.count > 1 {
        Text(tr("Total: ", "Total : ") + limitPercentText(total)).font(
          .system(size: 12, weight: .semibold))
      }
      ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
        HStack(spacing: 6) {
          Circle().fill(row.color).frame(width: 6, height: 6)
          Text(row.name).foregroundStyle(.secondary)
          Spacer(minLength: 10)
          Text(limitPercentText(row.value))
        }
        .font(.system(size: 10))
      }
    }
    .monospacedDigit()
    .frame(minWidth: 150, alignment: .leading)
    .fixedSize()
    .padding(9)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 9, style: .continuous)
        .strokeBorder(BurnTheme.cardStroke, lineWidth: 1))
  }
}

extension View {
  /// The axes, selection and size shared by the quota-per-day charts: percentages on the left, one
  /// label per few days under the bars, as the spend chart.
  func limitChartStyle(
    domain: ClosedRange<Date>, plotWidth: Binding<CGFloat>, selected: Binding<Date?>
  ) -> some View {
    self
      .chartXSelection(value: selected)
      .chartXScale(domain: domain)
      .readingPlotWidth(
        plotWidth,
        axisLabels: spendAxisLabels(in: domain, granularity: .daily, calendar: spendCalendar())
          .map { ($0.middle, $0.text(.daily)) }
      )
      .chartYAxis {
        AxisMarks(position: .leading) { value in
          AxisGridLine()
          AxisValueLabel {
            if let percent = value.as(Double.self) {
              Text(percentText(percent.formatted(.appNumber.precision(.fractionLength(0)))))
            }
          }
        }
      }
      .chartXAxis {
        // Keeps the row of the labels, which `readingPlotWidth` draws centred on their bars.
        AxisMarks(values: [domain.lowerBound]) { _ in
          AxisValueLabel { Text("0").foregroundStyle(.clear).accessibilityHidden(true) }
        }
      }
      .frame(height: 200)
  }
}

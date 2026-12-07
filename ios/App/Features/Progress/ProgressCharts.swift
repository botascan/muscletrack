import Accessibility
import Charts
import GainCore
import GainUI
import SwiftUI

/// The weight chart (03 Progress): raw weigh-ins as faint points, the smoothed trend line on
/// top, day tags and target changes as small markers. Content layer: no glass.
struct WeightTrendChart: View {
  let report: ProgressReport
  let unitSystem: UnitSystem
  let calendar: Calendar
  let summary: String

  var body: some View {
    let domain = yDomain
    Chart {
      ForEach(report.weighIns, id: \.day) { point in
        PointMark(
          x: .value("Day", date(point.day), unit: .day),
          y: .value("Weigh-in", display(point.kg))
        )
        .foregroundStyle(Color.primary.opacity(0.3))
        .symbolSize(28)
      }
      ForEach(report.trend, id: \.day) { point in
        LineMark(
          x: .value("Day", date(point.day), unit: .day),
          y: .value("Trend", display(point.kg)),
          series: .value("Series", "trend")
        )
        .foregroundStyle(GainColor.accentFuel)
        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        .interpolationMethod(.monotone)
      }
      ForEach(report.targetChangeDays, id: \.self) { day in
        RuleMark(x: .value("Target change", date(day), unit: .day))
          .foregroundStyle(Color.primary.opacity(0.45))
          .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
          .annotation(position: .top, alignment: .center, spacing: 2) {
            Image(systemName: "flag.fill")
              .font(.caption2)
              .foregroundStyle(SubtleText.color)
          }
      }
      ForEach(report.tagMarkers) { marker in
        PointMark(
          x: .value("Day", date(marker.day), unit: .day),
          y: .value("Marker", domain.lowerBound)
        )
        .symbol {
          Image(systemName: ProgressCopy.tagSymbol(marker.kind))
            .font(.caption2)
            .foregroundStyle(SubtleText.color)
        }
      }
    }
    .chartYScale(domain: domain)
    .chartXScale(domain: date(report.chartStart)...date(report.today.adding(days: 1)))
    .chartLegend(.hidden)
    .modifier(ReadableDayAxis(spanDays: report.today.days(since: report.chartStart) + 1))
    .frame(height: 240)
    .accessibilityChartDescriptor(audioGraph)
    .accessibilityIdentifier("progress-weight-chart")
  }

  private var audioGraph: WeightAudioGraph {
    WeightAudioGraph(
      title: String(localized: "Weight trend", comment: "Audio graph title."),
      summary: summary,
      start: report.chartStart,
      days: report.today.days(since: report.chartStart),
      raw: report.weighIns.map { .init(day: $0.day, value: display($0.kg)) },
      trend: report.trend.map { .init(day: $0.day, value: display($0.kg)) },
      yRange: yDomain,
      unitSystem: unitSystem,
      calendar: calendar)
  }

  /// The weights with half a unit of air above and below (one unit for pounds).
  private var yDomain: ClosedRange<Double> {
    let values = (report.weighIns + report.trend).map { display($0.kg) }
    guard let low = values.min(), let high = values.max() else { return 0...1 }
    let pad = unitSystem == .metric ? 0.5 : 1.0
    return (low - pad).rounded(.down)...(high + pad).rounded(.up)
  }

  private func display(_ kg: Double) -> Double {
    GainFormat.displayWeight(kg: kg, unitSystem: unitSystem)
  }

  private func date(_ day: DayKey) -> Date {
    day.startDate(calendar: calendar, dayStartHour: 0)
  }
}

/// At accessibility text sizes the automatic date labels shrink to "1…": there, the x axis
/// shows two short numeric dates instead (for example "12/10"), which fit at the largest size.
private struct ReadableDayAxis: ViewModifier {
  let spanDays: Int
  @Environment(\.dynamicTypeSize) private var typeSize

  func body(content: Content) -> some View {
    if typeSize.isAccessibilitySize {
      content.chartXAxis {
        AxisMarks(values: .stride(by: .day, count: max(1, spanDays / 2))) { _ in
          AxisGridLine()
          AxisValueLabel(format: .dateTime.day().month(.defaultDigits))
        }
      }
    } else {
      content
    }
  }
}

/// Daily fuel for the last 30 days: a bar per logged day and the calorie range as a soft band.
/// Numbers-light mode shows the shapes against the range without calorie figures (06).
struct FuelHistoryChart: View {
  let report: ProgressReport
  let numbersLight: Bool
  let calendar: Calendar
  let summary: String

  var body: some View {
    let scale = self.scale
    Chart {
      ForEach(report.fuelDays) { day in
        if let range = day.range {
          RectangleMark(
            x: .value("Day", date(day.day), unit: .day),
            yStart: .value("Range low", range.lowerBound / scale(day)),
            yEnd: .value("Range high", range.upperBound / scale(day))
          )
          .foregroundStyle(GainColor.accentFuel.opacity(0.14))
          // Decorative: the range is in the audio graph and the text summary.
          .accessibilityHidden(true)
        }
      }
      ForEach(report.loggedFuelDays) { day in
        BarMark(
          x: .value("Day", date(day.day), unit: .day),
          y: .value("Fuel", (day.kcal ?? 0) / scale(day))
        )
        .foregroundStyle(GainColor.accentFuel)
        .cornerRadius(2)
      }
    }
    .chartXScale(
      domain: date(report.fuelDays.first?.day ?? report.today)...date(report.today.adding(days: 1))
    )
    .chartYAxis(numbersLight ? .hidden : .automatic)
    .chartLegend(.hidden)
    .modifier(ReadableDayAxis(spanDays: report.fuelDays.count))
    .frame(height: 180)
    .accessibilityChartDescriptor(audioGraph)
    .accessibilityIdentifier("progress-fuel-chart")
  }

  /// What a bar's height is divided by: 1 for kcal; in numbers-light mode the day's target
  /// (so 1 is the target), or the fullest day when there is no target (under 18).
  private var scale: (ProgressReport.FuelDay) -> Double {
    guard numbersLight else { return { _ in 1 } }
    let fullest = max(1, report.loggedFuelDays.compactMap(\.kcal).max() ?? 1)
    return { day in
      if let target = day.target, target > 0 { return target }
      return fullest
    }
  }

  private var audioGraph: FuelAudioGraph {
    let scale = self.scale
    let relative: FuelAudioGraph.Scale =
      !numbersLight ? .kcal : (report.targetsVisible ? .ofTarget : .ofFullestDay)
    let values = report.fuelDays.map { day in
      FuelAudioGraph.Point(day: day.day, value: day.kcal.map { $0 / scale(day) })
    }
    let maximum = values.compactMap(\.value).max() ?? 1
    return FuelAudioGraph(
      title: String(localized: "Daily fuel", comment: "Audio graph title."),
      summary: summary,
      start: report.fuelDays.first?.day ?? report.today,
      points: values,
      yRange: 0...max(maximum, relative == .kcal ? 1 : 1.2),
      scale: relative,
      calendar: calendar)
  }

  private func date(_ day: DayKey) -> Date {
    day.startDate(calendar: calendar, dayStartHour: 0)
  }
}

// MARK: Audio graphs

/// The weight chart for VoiceOver's audio graph: the trend as a continuous series and the
/// weigh-ins as points, with dates and weights spoken in the person's units.
nonisolated struct WeightAudioGraph: AXChartDescriptorRepresentable {
  struct Point: Sendable {
    let day: DayKey
    let value: Double
  }

  let title: String
  let summary: String
  let start: DayKey
  let days: Int
  let raw: [Point]
  let trend: [Point]
  let yRange: ClosedRange<Double>
  let unitSystem: UnitSystem
  let calendar: Calendar

  func makeChartDescriptor() -> AXChartDescriptor {
    let start = self.start
    let calendar = self.calendar
    let unitSystem = self.unitSystem
    let xAxis = AXNumericDataAxisDescriptor(
      title: String(localized: "Date", comment: "Audio graph axis."),
      range: 0...Double(max(days, 1)), gridlinePositions: []
    ) { value in
      AudioGraphText.date(start.adding(days: Int(value.rounded())), calendar: calendar)
    }
    let yAxis = AXNumericDataAxisDescriptor(
      title: String(localized: "Weight", comment: "Audio graph axis."), range: yRange,
      gridlinePositions: []
    ) { value in
      let kg = unitSystem == .metric ? value : Units.kg(fromPounds: value)
      return GainFormat.weightSpoken(kg: kg, unitSystem: unitSystem)
    }
    let trendSeries = AXDataSeriesDescriptor(
      name: String(localized: "Trend", comment: "Audio graph series: the smoothed weight."),
      isContinuous: true,
      dataPoints: trend.map { AXDataPoint(x: Double($0.day.days(since: start)), y: $0.value) })
    let rawSeries = AXDataSeriesDescriptor(
      name: String(localized: "Weigh-ins", comment: "Audio graph series: the raw weigh-ins."),
      isContinuous: false,
      dataPoints: raw.map { AXDataPoint(x: Double($0.day.days(since: start)), y: $0.value) })
    return AXChartDescriptor(
      title: title, summary: summary, xAxis: xAxis, yAxis: yAxis, additionalAxes: [],
      series: [trendSeries, rawSeries])
  }
}

/// The daily fuel chart for VoiceOver's audio graph.
nonisolated struct FuelAudioGraph: AXChartDescriptorRepresentable {
  enum Scale: Sendable {
    /// Values are kcal.
    case kcal
    /// Values are fractions of the day's calorie target (numbers-light).
    case ofTarget
    /// Values are fractions of the fullest logged day (numbers-light, no targets).
    case ofFullestDay
  }

  struct Point: Sendable {
    let day: DayKey
    let value: Double?
  }

  let title: String
  let summary: String
  let start: DayKey
  let points: [Point]
  let yRange: ClosedRange<Double>
  let scale: Scale
  let calendar: Calendar

  func makeChartDescriptor() -> AXChartDescriptor {
    let start = self.start
    let calendar = self.calendar
    let scale = self.scale
    let xAxis = AXNumericDataAxisDescriptor(
      title: String(localized: "Date", comment: "Audio graph axis."),
      range: 0...Double(max(points.count - 1, 1)), gridlinePositions: []
    ) { value in
      AudioGraphText.date(start.adding(days: Int(value.rounded())), calendar: calendar)
    }
    let yAxis = AXNumericDataAxisDescriptor(
      title: String(localized: "Fuel", comment: "Audio graph axis: energy eaten."),
      range: yRange, gridlinePositions: []
    ) { value in
      switch scale {
      case .kcal:
        GainFormat.kcalSpoken(value)
      case .ofTarget:
        String(
          localized: "\(GainFormat.percent(value)) of the target",
          comment: "Audio graph, numbers-light: a day's intake as a share of its target.")
      case .ofFullestDay:
        String(
          localized: "\(GainFormat.percent(value)) of the fullest day",
          comment: "Audio graph, numbers-light: a day's intake as a share of the fullest day.")
      }
    }
    let series = AXDataSeriesDescriptor(
      name: String(localized: "Fuel", comment: "Audio graph series: energy eaten per day."),
      isContinuous: false,
      dataPoints: points.map { AXDataPoint(x: Double($0.day.days(since: start)), y: $0.value) })
    return AXChartDescriptor(
      title: title, summary: summary, xAxis: xAxis, yAxis: yAxis, additionalAxes: [],
      series: [series])
  }
}

nonisolated enum AudioGraphText {
  static func date(_ day: DayKey, calendar: Calendar) -> String {
    let style = Date.FormatStyle(
      date: .complete, time: .omitted, calendar: calendar, timeZone: calendar.timeZone)
    return day.noon(calendar: calendar).formatted(style)
  }
}

import Foundation
import GainCore
import GainData

/// Everything the Progress tab shows (F11, 03 Progress), computed from plain values so it can
/// be tested without a store. Safety rules (06) are applied here: no rate for under-18s, no
/// targets for under-18s.
struct ProgressReport: Equatable {
  /// Days the weight chart covers, ending today.
  static let chartDays = 56
  /// Extra days of weigh-ins loaded before the chart, so the smoothed line has history.
  static let trendLeadDays = 56
  /// Days of daily fuel history.
  static let fuelDays = 30
  /// Weeks of weekly averages.
  static let weekCount = 8

  /// A target set, as the report needs it.
  struct TargetItem: Equatable, Identifiable {
    var id: UUID
    var effectiveDay: DayKey
    var createdAt: Date
    var values: TargetValues
    var source: TargetSource
    var reason: String
  }

  /// One week of averages over the days that were logged.
  struct WeekRow: Equatable, Identifiable {
    var start: DayKey
    var end: DayKey
    var isCurrent: Bool
    var loggedDays: Int
    var averageKcal: Double?
    var averageProtein: Double?
    var averageWeightKg: Double?
    /// The average kcal against the calorie range in force at the end of the week; nil when
    /// targets are hidden (under 18) or nothing was logged.
    var kcalStatus: RangeStatus?

    var id: DayKey { start }
  }

  /// One day of fuel history.
  struct FuelDay: Equatable, Identifiable {
    var day: DayKey
    /// Nil when nothing was logged.
    var kcal: Double?
    /// The calorie target and range in force that day; nil when targets are hidden.
    var target: Double?
    var range: ClosedRange<Double>?

    var id: DayKey { day }
  }

  /// A small marker under the weight chart: a day tag.
  struct TagMarker: Equatable, Identifiable, Hashable {
    var day: DayKey
    var kind: DayTagKind

    var id: String { "\(day.rawValue)-\(kind.rawValue)" }
  }

  var today: DayKey
  var chartStart: DayKey
  /// Weigh-ins in the chart window, by day.
  var weighIns: [WeightPoint]
  /// The display trend (02 §3.1) for the same days, smoothed over the lead days too.
  var trend: [WeightPoint]
  /// The early estimate, for adults only (06); nil when hidden or not available.
  var rate: RateEstimate?
  var rateVisible: Bool
  var targetsVisible: Bool
  var tagMarkers: [TagMarker]
  /// Days in the chart window on which a target change took effect.
  var targetChangeDays: [DayKey]
  /// Newest first.
  var weeks: [WeekRow]
  /// Oldest first, `fuelDays` days ending today.
  var fuelDays: [FuelDay]
  /// Newest first; empty when targets are hidden.
  var targetChanges: [TargetItem]
  /// The most recent weigh-in of all, for the empty state.
  var latestWeighIn: WeightPoint?

  /// The trend needs at least two weigh-ins in the window.
  var hasTrend: Bool { weighIns.count >= 2 }

  /// Days in the fuel history with anything logged.
  var loggedFuelDays: [FuelDay] { fuelDays.filter { $0.kcal != nil } }

  struct Input {
    var today: DayKey
    /// Weigh-ins from at least `today - chartDays - trendLeadDays + 1` through today.
    var weighIns: [WeightPoint]
    /// Day summaries from at least the start of the oldest week through today.
    var summaries: [DayKey: DaySummary]
    /// Every target set (any order).
    var targets: [TargetItem]
    var checkInWeekday: Int
    var safety: SafetyState
    var config: CoachConfig = .default
  }

  /// The first day whose weigh-ins and summaries `build` needs.
  static func firstDayNeeded(today: DayKey, checkInWeekday: Int) -> DayKey {
    let weekStart = Rhythm.week(containing: today, checkInWeekday: checkInWeekday).lowerBound
      .adding(days: -7 * (weekCount - 1))
    let trendStart = today.adding(days: -(chartDays + trendLeadDays - 1))
    return min(weekStart, trendStart)
  }

  static func build(_ input: Input) -> ProgressReport {
    let today = input.today
    let chartStart = today.adding(days: -(chartDays - 1))
    let points = input.weighIns.filter { $0.day <= today }.sorted { $0.day < $1.day }
    let trendAll = WeightMath.smoothedTrend(points, alpha: input.config.trendSmoothing)
    let targetsVisible = input.safety.targetsVisible
    let rateVisible = input.safety.weightRateVerdictsVisible
    let history = input.targets.sorted {
      ($0.effectiveDay, $0.createdAt) > ($1.effectiveDay, $1.createdAt)
    }

    func activeTarget(on day: DayKey) -> TargetItem? {
      history.first { $0.effectiveDay <= day }
    }

    // Weight chart
    let inWindow = points.filter { $0.day >= chartStart }
    let trend = trendAll.filter { $0.day >= chartStart }
    let tagMarkers = DayKey.range(from: chartStart, through: today).flatMap { day in
      (input.summaries[day]?.tags ?? []).sorted { $0.rawValue < $1.rawValue }
        .map { TagMarker(day: day, kind: $0) }
    }
    let firstEver = history.last
    let changeDays =
      targetsVisible
      ? Array(
        Set(
          history.filter { $0.id != firstEver?.id && $0.effectiveDay >= chartStart }
            .filter { $0.effectiveDay <= today }
            .map(\.effectiveDay))
      ).sorted()
      : []

    // Weekly averages
    let currentWeek = Rhythm.week(containing: today, checkInWeekday: input.checkInWeekday)
    let weeks = (0..<weekCount).map { index -> WeekRow in
      let start = currentWeek.lowerBound.adding(days: -7 * index)
      let end = currentWeek.upperBound.adding(days: -7 * index)
      let lastCounted = min(end, today)
      let logged = DayKey.range(from: start, through: lastCounted).compactMap { day in
        input.summaries[day].flatMap { $0.entryCount > 0 ? $0 : nil }
      }
      let kcal =
        logged.isEmpty ? nil : logged.map(\.macros.kcal).reduce(0, +) / Double(logged.count)
      let protein =
        logged.isEmpty ? nil : logged.map(\.macros.protein).reduce(0, +) / Double(logged.count)
      let weights = points.filter { $0.day >= start && $0.day <= end }.map(\.kg)
      let weight = weights.isEmpty ? nil : weights.reduce(0, +) / Double(weights.count)
      var status: RangeStatus?
      if targetsVisible, let kcal, let target = activeTarget(on: lastCounted) {
        status = Nutrition.rangeStatus(
          value: kcal, low: target.values.caloriesMin, high: target.values.caloriesMax,
          config: input.config)
      }
      return WeekRow(
        start: start, end: end, isCurrent: index == 0, loggedDays: logged.count,
        averageKcal: kcal, averageProtein: protein, averageWeightKg: weight, kcalStatus: status)
    }

    // Daily fuel
    let fuelStart = today.adding(days: -(fuelDays - 1))
    let fuel = DayKey.range(from: fuelStart, through: today).map { day -> FuelDay in
      let summary = input.summaries[day]
      let kcal = (summary?.entryCount ?? 0) > 0 ? summary?.macros.kcal : nil
      let target = targetsVisible ? activeTarget(on: day) : nil
      return FuelDay(
        day: day, kcal: kcal, target: target?.values.calories,
        range: target.map { t in
          let low = min(t.values.caloriesMin, t.values.caloriesMax)
          let high = max(t.values.caloriesMin, t.values.caloriesMax)
          return low...high
        })
    }

    return ProgressReport(
      today: today, chartStart: chartStart, weighIns: inWindow, trend: trend,
      rate: rateVisible
        ? WeightMath.earlyEstimate(points, today: today, config: input.config) : nil,
      rateVisible: rateVisible, targetsVisible: targetsVisible, tagMarkers: tagMarkers,
      targetChangeDays: changeDays, weeks: weeks, fuelDays: fuel,
      targetChanges: targetsVisible ? history : [], latestWeighIn: points.last)
  }
}

extension ProgressReport.TargetItem {
  init(_ set: TargetSet) {
    self.init(
      id: set.uuid,
      effectiveDay: DayKey(set.effectiveDayKey) ?? DayKey(year: 1970, month: 1, day: 1),
      createdAt: set.createdAt, values: set.values, source: set.source, reason: set.reason)
  }
}

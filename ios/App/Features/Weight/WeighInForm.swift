import Foundation
import GainCore
import GainData
import GainUI

/// The weigh-in sheet's rules (03 Weigh-in sheet, 02 §3.1), kept apart from the view so they
/// can be tested.
enum WeighInForm {
  /// How many days a weigh-in can be entered for: today and the six days before.
  static let selectableDayCount = 7

  /// The days the date picker offers, today first.
  static func selectableDays(today: DayKey) -> [DayKey] {
    (0..<selectableDayCount).map { today.adding(days: -$0) }
  }

  /// "Today", "Yesterday", or the weekday and date.
  static func dayLabel(
    _ day: DayKey, today: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent
  ) -> String {
    switch today.days(since: day) {
    case 0:
      return String(localized: "Today", comment: "Weigh-in date picker: today.")
    case 1:
      return String(localized: "Yesterday", comment: "Weigh-in date picker: yesterday.")
    default:
      var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
      style.calendar = calendar
      style.timeZone = calendar.timeZone
      return day.noon(calendar: calendar).formatted(style.locale(locale))
    }
  }

  /// The stored weight shown in the field: kg or lb with one decimal, no grouping.
  static func fieldText(kg: Double, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent)
    -> String
  {
    let value = GainFormat.displayWeight(kg: kg, unitSystem: unitSystem)
    guard value.isFinite else { return "" }
    let rounded = (value * 10).rounded(.toNearestOrAwayFromZero) / 10
    return rounded.formatted(
      .number.precision(.fractionLength(1)).grouping(.never).locale(locale))
  }

  /// The typed weight in kg (storage is metric), or nil if it is not a positive number.
  static func kg(from text: String, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent)
    -> Double?
  {
    guard let value = FoodDecimal.parse(text, locale: locale), value > 0 else { return nil }
    switch unitSystem {
    case .metric: return value
    case .imperial: return Units.kg(fromPounds: value)
    }
  }

  /// When the weigh-in happened: now for today; local noon for an earlier day, as the CLI
  /// import does for entries that carry only a date (04).
  static func measuredAt(day: DayKey, today: DayKey, now: Date, calendar: Calendar) -> Date {
    day == today ? now : day.noon(calendar: calendar)
  }

  /// The distance in kg from the recent weigh-ins when `newKg` on `day` would be queried as an
  /// outlier (02 §3.1, `WeightMath.suspiciousDays`), else nil. `recent` holds the weigh-ins
  /// around the day; any on `day` itself is ignored because the new value replaces it.
  static func outlierDistanceKg(
    newKg: Double, on day: DayKey, recent: [WeightPoint], config: CoachConfig = .default
  ) -> Double? {
    let others = recent.filter { $0.day != day }
    let points = others + [WeightPoint(day: day, kg: newKg)]
    guard WeightMath.suspiciousDays(points, config: config).contains(day) else { return nil }
    let window = config.outlierNeighbourWindowDays
    let side = max(0, config.outlierNeighboursEachSide)
    let before = others.filter { $0.day < day && day.days(since: $0.day) <= window }
      .sorted { $0.day < $1.day }.suffix(side)
    let after = others.filter { $0.day > day && $0.day.days(since: day) <= window }
      .sorted { $0.day < $1.day }.prefix(side)
    let neighbours = (before + after).map(\.kg).sorted()
    guard !neighbours.isEmpty else { return nil }
    let mid = neighbours.count / 2
    let median =
      neighbours.count % 2 == 1 ? neighbours[mid] : (neighbours[mid - 1] + neighbours[mid]) / 2
    return abs(newKg - median)
  }

  /// The days whose weigh-ins can be neighbours of `day` in the outlier check.
  static func neighbourRange(of day: DayKey, config: CoachConfig = .default) -> ClosedRange<DayKey>
  {
    day.adding(
      days: -config.outlierNeighbourWindowDays)...day.adding(
        days: config.outlierNeighbourWindowDays)
  }

  // MARK: Copy

  /// "Replaces 70.2 kg from 07:10." (03), the time in the person's locale.
  static func replacesText(
    kg: Double, measuredAt: Date, unitSystem: UnitSystem, calendar: Calendar,
    locale: Locale = .autoupdatingCurrent
  ) -> String {
    let weight = GainFormat.weight(kg: kg, unitSystem: unitSystem, locale: locale)
    var style = Date.FormatStyle(date: .omitted, time: .shortened)
    style.calendar = calendar
    style.timeZone = calendar.timeZone
    let time = measuredAt.formatted(style.locale(locale))
    return String(
      localized: "Replaces \(weight) from \(time).",
      comment:
        "Weigh-in sheet: the day already has a weigh-in. Arguments: its weight with unit, and the time it was taken."
    )
  }

  /// "That's 3.1 kg from your recent weigh-ins." (the outlier question's title).
  static func outlierTitle(
    distanceKg: Double, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent
  )
    -> String
  {
    let distance = GainFormat.weight(kg: distanceKg, unitSystem: unitSystem, locale: locale)
    return String(
      localized: "That's \(distance) from your recent weigh-ins.",
      comment:
        "Weigh-in sheet: the new weight is far from the recent ones. The argument is the distance with its unit."
    )
  }

  /// Shown when the typed weight is not a number in the accepted range.
  static func rangeMessage(unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent) -> String
  {
    let low = GainFormat.weight(
      kg: LogService.weightRangeKg.lowerBound, unitSystem: unitSystem, locale: locale)
    let high = GainFormat.weight(
      kg: LogService.weightRangeKg.upperBound, unitSystem: unitSystem, locale: locale)
    return String(
      localized: "Enter a weight between \(low) and \(high).",
      comment: "Weigh-in sheet: the weight is missing or outside the accepted range.")
  }
}

import Foundation
import GainCore
import GainData
import GainUI

/// Progress copy (02 §10): describe the situation, never judge it. Weight is a pace signal;
/// no verdict words, no appearance words. Numbers-light mode leaves out calorie figures (06).
enum ProgressCopy {
  // MARK: Weight

  /// "Rate over the last 14 days: +0.30 kg a week. Early estimate." (02 §3.1, §3.2)
  static func rateLine(
    _ rate: RateEstimate, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent
  ) -> String {
    let days = rate.windowEnd.days(since: rate.windowStart) + 1
    let perWeek = signedWeight(kg: rate.kgPerWeek, unitSystem: unitSystem, locale: locale)
    return String(
      localized: "Rate over the last \(days) days: \(perWeek) a week. Early estimate.",
      comment:
        "Progress: the early weight rate. Arguments: the window in days, and the signed rate with its unit, like +0.30 kg."
    )
  }

  /// A weight change with an explicit sign and two decimals: `+0.30 kg`, `-0.12 lb`.
  static func signedWeight(
    kg: Double, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent
  ) -> String {
    var value = GainFormat.displayWeight(kg: kg, unitSystem: unitSystem)
    if !value.isFinite { return "–" }
    value = (value * 100).rounded(.toNearestOrAwayFromZero) / 100
    if value == 0 { value = 0 }
    let unit: UnitMass = unitSystem == .metric ? .kilograms : .pounds
    let style = Measurement<UnitMass>.FormatStyle(
      width: .abbreviated, locale: locale, usage: .asProvided,
      numberFormatStyle: .number.precision(.fractionLength(2)).sign(
        strategy: .always(includingZero: true)))
    return Measurement(value: value, unit: unit).formatted(style)
  }

  /// The text summary under the weight chart.
  static func weightSummary(
    _ report: ProgressReport, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent
  ) -> String {
    let count = report.weighIns.count
    guard report.hasTrend, let first = report.trend.first, let last = report.trend.last else {
      return String(
        localized: "Weigh-ins in the last 8 weeks: \(count).",
        comment: "Progress: weigh-in count when there is no trend yet.")
    }
    let from = GainFormat.weight(kg: first.kg, unitSystem: unitSystem, locale: locale)
    let to = GainFormat.weight(kg: last.kg, unitSystem: unitSystem, locale: locale)
    // "weigh-in" has no automatic plural (grammar agreement leaves it singular), so the
    // count is given as a figure.
    return String(
      localized:
        "Weigh-ins in the last 8 weeks: \(count). The trend line went from \(from) to \(to).",
      comment:
        "Progress: weight chart summary. Arguments: weigh-in count, then the first and last trend values with units."
    )
  }

  // MARK: Fuel

  /// The text summary under the daily fuel chart.
  static func fuelSummary(
    _ report: ProgressReport, numbersLight: Bool, locale: Locale = .autoupdatingCurrent
  ) -> String {
    let logged = report.loggedFuelDays
    guard !logged.isEmpty else {
      return String(
        localized: "Nothing logged in the last 30 days yet. Logged meals show up here.",
        comment: "Progress: daily fuel summary with no logged days.")
    }
    let days = logged.count
    let average = logged.compactMap(\.kcal).reduce(0, +) / Double(days)
    let inRange = logged.filter { day in
      guard let kcal = day.kcal, let range = day.range else { return false }
      return range.contains(kcal)
    }.count
    let averageText = GainFormat.kcal(average, locale: locale)

    switch (report.targetsVisible, numbersLight) {
    case (true, false):
      return inflected(
        AttributedString(
          localized:
            "\(days) of the last 30 days logged, averaging \(averageText). ^[\(inRange) day](inflect: true) in your calorie range.",
          comment: "Progress: daily fuel summary with figures."))
    case (true, true):
      return inflected(
        AttributedString(
          localized:
            "\(days) of the last 30 days logged. ^[\(inRange) day](inflect: true) in your calorie range.",
          comment: "Progress: daily fuel summary in numbers-light mode."))
    case (false, false):
      return String(
        localized: "\(days) of the last 30 days logged, averaging \(averageText).",
        comment: "Progress: daily fuel summary without targets (under 18).")
    case (false, true):
      return String(
        localized: "\(days) of the last 30 days logged.",
        comment: "Progress: daily fuel summary without targets, in numbers-light mode.")
    }
  }

  // MARK: Weeks

  /// "This week", or the week's dates.
  static func weekTitle(
    _ row: ProgressReport.WeekRow, calendar: Calendar, locale: Locale = .autoupdatingCurrent
  ) -> String {
    if row.isCurrent {
      return String(localized: "This week", comment: "Progress: the current week's row.")
    }
    let style = Date.IntervalFormatStyle(
      date: .abbreviated, time: .omitted, locale: locale, calendar: calendar,
      timeZone: calendar.timeZone)
    let range = row.start.noon(calendar: calendar)..<row.end.noon(calendar: calendar)
    return range.formatted(style)
  }

  /// The lines under a week's title.
  static func weekLines(
    _ row: ProgressReport.WeekRow, numbersLight: Bool, unitSystem: UnitSystem,
    locale: Locale = .autoupdatingCurrent
  ) -> [String] {
    var lines: [String] = []
    if row.loggedDays == 0 {
      lines.append(String(localized: "No days logged", comment: "Progress: a week with no logs."))
    } else {
      let protein = GainFormat.grams(row.averageProtein ?? 0, locale: locale)
      if numbersLight {
        if let status = row.kcalStatus {
          lines.append(statusText(status))
        }
        lines.append(
          String(
            localized: "\(protein) protein a day",
            comment: "Progress, numbers-light: average protein per logged day."))
      } else {
        let kcal = GainFormat.kcal(row.averageKcal ?? 0, locale: locale)
        lines.append(
          String(
            localized: "\(kcal) and \(protein) protein a day",
            comment: "Progress: average energy and protein per logged day."))
      }
      lines.append(
        String(
          localized: "Days logged: \(row.loggedDays)",
          comment: "Progress: how many days of the week the averages use."))
    }
    if let weight = row.averageWeightKg {
      let text = GainFormat.weight(kg: weight, unitSystem: unitSystem, locale: locale)
      lines.append(
        String(localized: "Average weight \(text)", comment: "Progress: a week's average weight."))
    }
    return lines
  }

  /// A week's average kcal against the range, in words (numbers-light mode).
  static func statusText(_ status: RangeStatus) -> String {
    switch status {
    case .inRange:
      String(
        localized: "In your calorie range on average",
        comment: "Progress, numbers-light: the week's average is in range.")
    case .close:
      String(
        localized: "Close to your calorie range on average",
        comment: "Progress, numbers-light: the week's average is just outside the range.")
    case .below:
      String(
        localized: "Below your calorie range on average",
        comment: "Progress, numbers-light: the week's average is below the range.")
    case .above:
      String(
        localized: "Above your calorie range on average",
        comment: "Progress, numbers-light: the week's average is above the range.")
    }
  }

  // MARK: Targets

  static func sourceLabel(_ source: TargetSource) -> String {
    switch source {
    case .onboarding:
      String(localized: "Set up during onboarding", comment: "Target history: source.")
    case .manual:
      String(localized: "Changed by you", comment: "Target history: source.")
    case .coach:
      String(localized: "Coach suggestion you approved", comment: "Target history: source.")
    case .importCLI:
      String(localized: "Imported from the command-line app", comment: "Target history: source.")
    case .restore:
      String(localized: "Restored from a backup", comment: "Target history: source.")
    }
  }

  /// The stored reason to show, or nil when it only repeats the source. Known English values
  /// stored by GainData are display keys and get localized text here (DECISIONS: GainData).
  static func reasonText(_ reason: String, source: TargetSource) -> String? {
    let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty || trimmed == CLIImporter.targetReason { return nil }
    return SettingsTargetReason.display(trimmed)
  }

  /// "3,200 kcal (3,100–3,400) · 155 g protein · 95 g fat", without kcal in numbers-light mode.
  static func targetValues(
    _ values: TargetValues, numbersLight: Bool, locale: Locale = .autoupdatingCurrent
  )
    -> String
  {
    let protein = GainFormat.grams(values.protein, locale: locale)
    let fat = GainFormat.grams(values.fat, locale: locale)
    if numbersLight {
      return String(
        localized: "\(protein) protein · \(fat) fat",
        comment: "Target history, numbers-light: protein and fat targets.")
    }
    let kcal = GainFormat.kcal(values.calories, locale: locale)
    let low = GainFormat.number(values.caloriesMin, locale: locale)
    let high = GainFormat.number(values.caloriesMax, locale: locale)
    return String(
      localized: "\(kcal) (\(low)–\(high)) · \(protein) protein · \(fat) fat",
      comment: "Target history: calorie target with its range, then protein and fat targets.")
  }

  /// How the calorie target moved from the previous set, or nil if it did not.
  static func calorieChange(
    from previous: TargetValues?, to current: TargetValues, numbersLight: Bool,
    locale: Locale = .autoupdatingCurrent
  ) -> String? {
    guard let previous else { return nil }
    let delta = current.calories - previous.calories
    guard abs(delta) >= 0.5 else { return nil }
    if numbersLight {
      return delta > 0
        ? String(localized: "Calorie target raised", comment: "Target history, numbers-light.")
        : String(localized: "Calorie target lowered", comment: "Target history, numbers-light.")
    }
    let amount = GainFormat.kcal(abs(delta), locale: locale)
    return delta > 0
      ? String(localized: "Up \(amount)", comment: "Target history: calorie target raised by.")
      : String(localized: "Down \(amount)", comment: "Target history: calorie target lowered by.")
  }

  // MARK: Tags

  static func tagName(_ kind: DayTagKind) -> String {
    switch kind {
    case .sick: String(localized: "Sick day", comment: "Progress chart marker: a day tagged sick.")
    case .travelling:
      String(localized: "Travel day", comment: "Progress chart marker: a day tagged travelling.")
    case .unusualTraining:
      String(
        localized: "Unusual training", comment: "Progress chart marker: unusual training day.")
    case .routineChange:
      String(localized: "Routine change", comment: "Progress chart marker: a routine change.")
    }
  }

  static func tagSymbol(_ kind: DayTagKind) -> String {
    switch kind {
    case .sick: "bed.double.fill"
    case .travelling: "airplane"
    case .unusualTraining: "figure.strengthtraining.traditional"
    case .routineChange: "arrow.triangle.2.circlepath"
    }
  }

  // MARK: Helpers

  /// Resolves automatic grammar agreement (`^[3 day](inflect: true)`) into plain text.
  static func inflected(_ text: AttributedString) -> String {
    String(text.characters)
  }
}

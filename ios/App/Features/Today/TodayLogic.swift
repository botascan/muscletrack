import Foundation
import GainCore
import GainData
import GainUI

// Small, pure pieces of Today's logic, kept out of the views so they can be unit tested.

// MARK: - Backfill

/// Stepping back through recent days (02 §9: backfilling the last 7 days counts).
///
/// `viewed` is `AppModel.viewedDay`: nil means today.
enum Backfill {
  /// How many days before today can be viewed and logged to.
  static let days = 7

  /// The oldest day that can be viewed.
  static func earliest(today: DayKey) -> DayKey {
    today.adding(days: -days)
  }

  /// The day Today shows: `viewed` when it lies in the window, otherwise today.
  static func day(_ viewed: DayKey?, today: DayKey) -> DayKey {
    normalized(viewed, today: today) ?? today
  }

  /// `viewed` if it is a past day inside the window, otherwise nil (today).
  static func normalized(_ viewed: DayKey?, today: DayKey) -> DayKey? {
    guard let viewed, viewed < today, viewed >= earliest(today: today) else { return nil }
    return viewed
  }

  static func canGoBack(_ viewed: DayKey?, today: DayKey) -> Bool {
    day(viewed, today: today) > earliest(today: today)
  }

  static func canGoForward(_ viewed: DayKey?, today: DayKey) -> Bool {
    day(viewed, today: today) < today
  }

  /// The new `viewedDay` after moving by `offset` days, clamped to the window. Nil means today.
  static func moved(_ viewed: DayKey?, by offset: Int, today: DayKey) -> DayKey? {
    let target = day(viewed, today: today).adding(days: offset)
    let clamped = min(max(target, earliest(today: today)), today)
    return clamped == today ? nil : clamped
  }
}

// MARK: - Day titles

/// How a day is named on Today and in the Log sheet.
enum DayTitle {
  /// "Today", "Yesterday", or the weekday ("Friday").
  static func short(
    _ day: DayKey, today: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent
  ) -> String {
    if day == today {
      return String(localized: "Today", comment: "Title of the Today screen for the current day.")
    }
    if day == today.adding(days: -1) {
      return String(
        localized: "Yesterday", comment: "Title of the Today screen when viewing the day before.")
    }
    var style = Date.FormatStyle.dateTime.weekday(.wide)
    style.calendar = calendar
    style.timeZone = calendar.timeZone
    return day.noon(calendar: calendar).formatted(style.locale(locale))
  }

  /// The full date: "Friday 4 December" (order and punctuation follow the locale).
  static func long(_ day: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent)
    -> String
  {
    var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
    style.calendar = calendar
    style.timeZone = calendar.timeZone
    return day.noon(calendar: calendar).formatted(style.locale(locale))
  }
}

// MARK: - Targets over time

/// Which targets were in force on each day, resolved in memory from the target history
/// (the same rule as `TargetRepository.active(on:)`).
struct TargetTimeline {
  /// Newest first: by effective day, then by creation (`TargetRepository.history()` order).
  private let sets: [(day: DayKey, values: TargetValues)]

  init(_ sets: [(day: DayKey, values: TargetValues)]) {
    self.sets = sets
  }

  /// From `TargetRepository.history()`.
  init(history: [TargetSet]) {
    self.sets = history.compactMap { set in
      DayKey(set.effectiveDayKey).map { (day: $0, values: set.values) }
    }
  }

  /// The newest set effective on or before `day`.
  func values(on day: DayKey) -> TargetValues? {
    sets.first { $0.day <= day }?.values
  }
}

// MARK: - Fuel card

/// "About two meals to go" for numbers-light mode (03 Today, 06 Numbers-light mode).
enum MealsToGo: Hashable {
  case fuelled
  case aSnack
  case oneMeal
  case meals(Int)

  /// - Parameters:
  ///   - kcalToGo: what is left of the calorie target.
  ///   - averageMealKcal: the average size of a saved meal, if there are any.
  ///   - targetKcal: the day's calorie target. A "meal" is never counted smaller than a sixth
  ///     of it, so a tiny saved meal cannot turn the words into a long list of meals.
  static func make(kcalToGo: Double, averageMealKcal: Double?, targetKcal: Double) -> MealsToGo {
    guard kcalToGo > 0, kcalToGo.isFinite else { return .fuelled }
    let smallest = targetKcal > 0 ? targetKcal / 6 : 1
    let typical = averageMealKcal.flatMap { $0 > 0 && $0.isFinite ? $0 : nil } ?? targetKcal / 4
    let meal = max(typical, smallest)
    let count = kcalToGo / meal
    if count < 0.5 { return .aSnack }
    if count < 1.5 { return .oneMeal }
    return .meals(Int(count.rounded()))
  }

  var text: String {
    switch self {
    case .fuelled:
      return String(
        localized: "Fuelled for today", comment: "Fuel card headline once the target is reached.")
    case .aSnack:
      return String(
        localized: "About a snack to go",
        comment: "Numbers-light fuel card: what is left is less than half a meal.")
    case .oneMeal:
      return String(
        localized: "About one meal to go", comment: "Numbers-light fuel card: one meal is left.")
    case .meals(let count):
      let formatter = NumberFormatter()
      formatter.numberStyle = .spellOut
      let words = formatter.string(from: NSNumber(value: count)) ?? "\(count)"
      return String(
        localized: "About \(words) meals to go",
        comment:
          "Numbers-light fuel card. The argument is a spelled-out number of meals, like two.")
    }
  }
}

/// What the fuel card shows (03 Today, 06).
struct FuelCardModel: Hashable {
  enum Mode: Hashable {
    /// An adult with a target: figures, gauge and range verdicts.
    case targets(TargetValues, FuelStatus)
    /// Numbers-light with a target: the gauge and words, no calorie figures.
    case words(TargetValues, FuelStatus, MealsToGo)
    /// No target shown (under 18, or none set): what was logged, without verdicts.
    case totals
    /// No target shown and numbers-light: how many entries were logged.
    case count
  }

  var eaten: Macros
  var entryCount: Int
  var mode: Mode

  /// - Parameter targets: the targets in force on the day, or nil. Ignored unless
  ///   `targetsVisible` (adults only, 06).
  static func make(
    eaten: Macros, entryCount: Int, targets: TargetValues?, targetsVisible: Bool,
    numbersLight: Bool, averageMealKcal: Double?
  ) -> FuelCardModel {
    guard targetsVisible, let targets else {
      return FuelCardModel(
        eaten: eaten, entryCount: entryCount, mode: numbersLight ? .count : .totals)
    }
    let status = Fuel.status(eaten: eaten, targets: targets)
    if numbersLight {
      let words = MealsToGo.make(
        kcalToGo: status.kcalToGo, averageMealKcal: averageMealKcal,
        targetKcal: targets.calories)
      return FuelCardModel(
        eaten: eaten, entryCount: entryCount, mode: .words(targets, status, words))
    }
    return FuelCardModel(eaten: eaten, entryCount: entryCount, mode: .targets(targets, status))
  }

  /// Whether the target has been reached (the "Fuelled for today" moment).
  var reachedTarget: Bool {
    switch mode {
    case .targets(_, let status), .words(_, let status, _): status.reachedTarget
    case .totals, .count: false
    }
  }
}

// MARK: - Weekly rhythm

/// Maps GainCore's rhythm to GainUI's dots and keeps "weeks on rhythm" from going down.
enum RhythmDisplay {
  static func dotState(_ state: RhythmDayState) -> RhythmDotState {
    switch state {
    case .counted: .counted
    case .neutral: .neutral
    case .open: .open
    case .future: .future
    }
  }

  static func dots(_ week: RhythmWeek) -> [RhythmDotState] {
    week.days.map { dotState($0.state) }
  }

  /// The number shown: never lower than any number shown before (02 §9).
  static func weeksShown(computed: Int, highWater: Int) -> Int {
    max(computed, highWater, 0)
  }

  /// The value to store as the new high-water mark, or nil when it does not go up.
  static func newHighWater(computed: Int, stored: Int) -> Int? {
    computed > stored ? computed : nil
  }

  /// "4 weeks on rhythm so far", or nil before the first.
  static func weeksText(_ weeks: Int) -> String? {
    switch weeks {
    case ...0:
      return nil
    case 1:
      return String(
        localized: "1 week on rhythm so far",
        comment: "Cumulative weeks that reached the rhythm goal, when there is one.")
    default:
      return String(
        localized: "\(weeks) weeks on rhythm so far",
        comment: "Cumulative weeks that reached the rhythm goal. Never shown as a streak.")
    }
  }
}

// MARK: - Logged entries

/// A logged entry, as a value for display.
struct EntryItem: Identifiable, Hashable {
  let id: UUID
  /// The stored snapshot name. A quick add without a name stores `quickAddDefaultName`.
  let foodName: String
  let quantity: Double
  let unitName: String
  let macros: Macros
  let isEstimate: Bool
  let mealID: UUID?
  let mealName: String?
  let loggedAt: Date

  /// The name to show: the localised "Quick add" for an unnamed quick add (DECISIONS.md:
  /// stored English defaults are display keys).
  var displayName: String {
    EntryText.displayName(foodName: foodName, isEstimate: isEstimate)
  }
}

extension EntryItem {
  init(_ entry: LogEntry) {
    self.init(
      id: entry.uuid, foodName: entry.foodName, quantity: entry.quantity,
      unitName: entry.unitName, macros: entry.macros, isEstimate: entry.isEstimate,
      mealID: entry.mealID, mealName: entry.mealName, loggedAt: entry.loggedAt)
  }
}

/// Entries of one saved meal, or the entries logged without a meal ("Other").
struct EntryGroup: Identifiable, Hashable {
  enum Key: Hashable {
    case meal(UUID)
    case other
  }

  let key: Key
  let title: String
  let entries: [EntryItem]

  var id: Key { key }

  var totals: Macros {
    entries.map(\.macros).sum()
  }
}

enum EntryGrouping {
  /// Groups entries by saved meal, in the order each group was first logged. Entries without a
  /// meal go under "Other". Entries keep their order within a group.
  static func groups(_ entries: [EntryItem]) -> [EntryGroup] {
    let sorted = entries.enumerated().sorted { lhs, rhs in
      lhs.element.loggedAt != rhs.element.loggedAt
        ? lhs.element.loggedAt < rhs.element.loggedAt : lhs.offset < rhs.offset
    }.map(\.element)
    var order: [EntryGroup.Key] = []
    var members: [EntryGroup.Key: [EntryItem]] = [:]
    for entry in sorted {
      let key: EntryGroup.Key = entry.mealID.map { .meal($0) } ?? .other
      if members[key] == nil { order.append(key) }
      members[key, default: []].append(entry)
    }
    return order.map { key in
      let items = members[key] ?? []
      return EntryGroup(key: key, title: title(for: key, entries: items), entries: items)
    }
  }

  private static func title(for key: EntryGroup.Key, entries: [EntryItem]) -> String {
    switch key {
    case .other:
      return String(
        localized: "Other", comment: "Group of logged entries that do not belong to a saved meal.")
    case .meal:
      let name = entries.last?.mealName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      return name.isEmpty
        ? String(localized: "Meal", comment: "Group title for a logged meal without a name.")
        : name
    }
  }
}

/// Text for logged entries.
enum EntryText {
  static func displayName(foodName: String, isEstimate: Bool) -> String {
    if isEstimate && foodName == LogService.quickAddDefaultName {
      return String(localized: "Quick add", comment: "Name shown for a quick add without a name.")
    }
    return foodName
  }

  /// "150 g", "2 egg", or nil for an estimate (quick add).
  static func quantity(
    _ quantity: Double, unitName: String, locale: Locale = .autoupdatingCurrent
  ) -> String? {
    if unitName == LogService.estimateUnitName { return nil }
    if unitName == "g" { return GainFormat.grams(quantity, locale: locale) }
    let amount = QuantityText.editing(quantity, locale: locale)
    return String(
      localized: "\(amount) \(unitName)",
      comment: "A quantity of a unit food, like 2 egg. The second argument is the food's unit.")
  }

  /// "150 grams", "2 egg", or nil for an estimate.
  static func quantitySpoken(
    _ quantity: Double, unitName: String, locale: Locale = .autoupdatingCurrent
  ) -> String? {
    if unitName == "g" { return GainFormat.gramsSpoken(quantity, locale: locale) }
    return self.quantity(quantity, unitName: unitName, locale: locale)
  }
}

// MARK: - First day and return

/// The short note above the meals on the first day and after a break (03 Empty and first-week
/// states, 03 Voice).
enum TodayIntro: Hashable {
  case firstDay
  case welcomeBack

  /// Days in a row with nothing logged, before today, that count as "a while".
  static let absenceDays = 3

  /// - Parameters:
  ///   - lastLoggedDay: the latest day before today with any entry, or nil if there is none.
  static func make(
    viewingToday: Bool, todayHasEntries: Bool, lastLoggedDay: DayKey?, today: DayKey
  ) -> TodayIntro? {
    guard viewingToday, !todayHasEntries else { return nil }
    guard let lastLoggedDay else { return .firstDay }
    return today.days(since: lastLoggedDay) > absenceDays ? .welcomeBack : nil
  }
}

/// What the saved meals add up to, for the first day (03: "Day 1 shows what the starter meals
/// add up to against the target and the first thing to do").
enum FirstDaySummary {
  static func text(
    savedMealsKcal: Double, mealCount: Int, targets: TargetValues?, numbersLight: Bool,
    locale: Locale = .autoupdatingCurrent
  ) -> String {
    guard mealCount > 0, savedMealsKcal > 0 else {
      return String(
        localized: "Use Log food to add what you eat.",
        comment: "First day on Today when there are no saved meals yet.")
    }
    if numbersLight {
      guard let targets, targets.calories > 0 else {
        return String(
          localized: "Your saved meals are ready below.",
          comment: "First day, numbers-light mode without a target.")
      }
      let share = savedMealsKcal / targets.calories
      if share >= 0.95 {
        return String(
          localized: "Your saved meals cover today's fuel.",
          comment: "First day, numbers-light: the saved meals reach the target.")
      }
      if share >= 0.6 {
        return String(
          localized: "Your saved meals cover most of today's fuel.",
          comment: "First day, numbers-light: the saved meals reach most of the target.")
      }
      return String(
        localized: "Your saved meals cover part of today's fuel.",
        comment: "First day, numbers-light: the saved meals reach part of the target.")
    }
    let about = GainFormat.aboutKcal(savedMealsKcal, locale: locale)
    guard let targets, targets.calories > 0 else {
      return String(
        localized: "Your saved meals add up to \(about).",
        comment: "First day without a target. The argument is like: about 2,550 kcal.")
    }
    let target = GainFormat.kcal(targets.calories, locale: locale)
    return String(
      localized: "Your saved meals add up to \(about). Today's target is \(target).",
      comment:
        "First day on Today. Arguments: like 'about 2,550 kcal' and '3,200 kcal'. Neutral, no verdict."
    )
  }
}

// MARK: - Copy a day

enum CopyCandidates {
  /// How far back "Copy a day" looks.
  static let lookbackDays = 28

  /// Days with entries, newest first, other than the day being logged to and never after today.
  static func days(summaries: [DayKey: DaySummary], target: DayKey, today: DayKey)
    -> [DaySummary]
  {
    summaries.values
      .filter { $0.entryCount > 0 && $0.day != target && $0.day <= today }
      .sorted { $0.day > $1.day }
  }

  /// The day a date chosen under "Earlier day…" stands for (F05 "Copy any past day"): its
  /// calendar date in `calendar`, never after today.
  static func pickedDay(_ date: Date, calendar: Calendar, today: DayKey) -> DayKey {
    min(DayKey.containing(date, calendar: calendar, dayStartHour: 0), today)
  }

  /// Whether the chosen day can be copied: it has entries and is not the day copies go to.
  static func canCopy(_ summary: DaySummary?, target: DayKey) -> Bool {
    guard let summary else { return false }
    return summary.entryCount > 0 && summary.day != target
  }
}

// MARK: - Day tags

extension DayTagKind {
  /// The tag's name (02 §3.4).
  var title: String {
    switch self {
    case .sick:
      String(localized: "Sick", comment: "Day tag.")
    case .travelling:
      String(localized: "Travelling", comment: "Day tag.")
    case .unusualTraining:
      String(localized: "Unusual training", comment: "Day tag: deload, injury or competition.")
    case .routineChange:
      String(localized: "Routine change", comment: "Day tag: a new supplement or a diet change.")
    }
  }

  /// One line on what the tag means. Private context, never judged (02 §3.4, 06).
  var explanation: String {
    switch self {
    case .sick:
      String(
        localized: "Left out of intake averages. Neutral for your weekly rhythm.",
        comment: "Explains the sick day tag.")
    case .travelling:
      String(
        localized: "Left out of intake averages. Neutral for your weekly rhythm.",
        comment: "Explains the travelling day tag.")
    case .unusualTraining:
      String(
        localized: "A deload, an injury or a competition.",
        comment: "Explains the unusual training day tag.")
    case .routineChange:
      String(
        localized:
          "A new supplement or a big change in what you eat. The scale gets time to settle.",
        comment: "Explains the routine change day tag in one line. The app never comments on it.")
    }
  }

  var symbolName: String {
    switch self {
    case .sick: "bandage"
    case .travelling: "airplane"
    case .unusualTraining: "figure.strengthtraining.traditional"
    case .routineChange: "arrow.triangle.2.circlepath"
    }
  }
}

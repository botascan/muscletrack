import Foundation
import GainCore
import GainData
import SwiftData

/// Everything Today shows for the viewed day, read from the store in one place. Built in the
/// view's body after reading `model.storeRevision`, so it is rebuilt after every write.
struct TodaySnapshot {
  var today: DayKey
  var day: DayKey
  var entries: [EntryItem]
  var groups: [EntryGroup]
  var totals: Macros
  /// The day's targets, only when they may be shown (adults, 06).
  var targets: TargetValues?
  var isAdult: Bool
  var numbersLight: Bool
  var meals: [MealItem]
  var fuel: FuelCardModel
  var rhythm: RhythmWeek
  var weeksHighWater: Int
  var completion: DayCompletion
  var tags: Set<DayTagKind>
  var intro: TodayIntro?

  var isToday: Bool { day == today }

  /// Total kcal of one serving of every saved meal.
  var savedMealsKcal: Double {
    meals.map(\.macros.kcal).reduce(0, +)
  }

  @MainActor
  static func load(model: AppModel) -> TodaySnapshot {
    _ = model.storeRevision
    let context = model.context
    let today = model.today()
    let day = Backfill.day(model.viewedDay, today: today)
    let profile = ProfileRepository(context: context).current()
    let isAdult = Safety.isAdult(birthYear: profile?.birthYear ?? 0, today: today)
    let numbersLight = profile?.numbersLight ?? false
    let timeline = TargetTimeline(history: TargetRepository(context: context).history())
    let targets = isAdult ? timeline.values(on: day) : nil

    let journal = JournalRepository(context: context)
    let entries = journal.entries(on: day).map(EntryItem.init)
    let totals = journal.totals(on: day)
    let meals = MealItem.load(context: context, day: day)
    let fuel = FuelCardModel.make(
      eaten: totals, entryCount: entries.count, targets: targets, targetsVisible: isAdult,
      numbersLight: numbersLight, averageMealKcal: MealFigures.averageKcal(meals.map(\.macros)))

    let checkInWeekday = profile?.checkInWeekday ?? CoachConfig.default.checkInWeekdayDefault
    let goal = profile?.rhythmGoal ?? CoachConfig.default.rhythmGoalDefault
    let week = Rhythm.week(containing: today, checkInWeekday: checkInWeekday)
    let summaries = journal.summaries(from: week.lowerBound, through: week.upperBound)
    let rhythm = Rhythm.week(
      today: today, summaries: summaries,
      caloriesTarget: RhythmTargets.calories(timeline: timeline, isAdult: isAdult),
      goal: goal, checkInWeekday: checkInWeekday)

    let intro = TodayIntro.make(
      viewingToday: day == today, todayHasEntries: day == today ? !entries.isEmpty : true,
      lastLoggedDay: day == today ? lastLoggedDay(before: today, context: context) : nil,
      today: today)

    return TodaySnapshot(
      today: today, day: day, entries: entries, groups: EntryGrouping.groups(entries),
      totals: totals, targets: targets, isAdult: isAdult, numbersLight: numbersLight,
      meals: meals, fuel: fuel, rhythm: rhythm,
      weeksHighWater: profile?.rhythmWeeksHighWater ?? 0,
      completion: journal.completion(on: day), tags: journal.tags(on: day), intro: intro)
  }

  /// The latest day before `today` with any entry.
  @MainActor
  static func lastLoggedDay(before today: DayKey, context: ModelContext) -> DayKey? {
    let key = today.rawValue
    var descriptor = FetchDescriptor<LogEntry>(
      predicate: #Predicate { $0.dayKey < key },
      sortBy: [SortDescriptor(\.dayKey, order: .reverse)])
    descriptor.fetchLimit = 1
    let latest: String? = try? context.fetch(descriptor).first?.dayKey
    return latest.flatMap { DayKey($0) }
  }
}

/// The calorie target each day is judged against for "presumed complete" (02 §3.3).
enum RhythmTargets {
  /// Adults: the target in force that day (0 before the first one). Under 18 there are no
  /// targets (06), so a day counts when it is marked complete or has enough entries.
  static func calories(timeline: TargetTimeline, isAdult: Bool) -> (DayKey) -> Double {
    guard isAdult else { return { _ in 0 } }
    return { timeline.values(on: $0)?.calories ?? 0 }
  }
}

/// Cumulative "weeks on rhythm", kept as a high-water mark on the profile (02 §9: it only
/// ever goes up).
enum RhythmWeeks {
  /// Computes the count over the whole history and stores it when it is higher than the
  /// stored mark. Returns the number to show.
  @MainActor
  @discardableResult
  static func refresh(model: AppModel) -> Int {
    let context = model.context
    let today = model.today()
    guard let profile = ProfileRepository(context: context).current() else { return 0 }
    let isAdult = Safety.isAdult(birthYear: profile.birthYear, today: today)
    let timeline = TargetTimeline(history: TargetRepository(context: context).history())
    let start = earliestDay(context: context) ?? today
    let summaries = JournalRepository(context: context).summaries(from: start, through: today)
    let computed = Rhythm.weeksOnRhythm(
      through: today, summaries: summaries,
      caloriesTarget: RhythmTargets.calories(timeline: timeline, isAdult: isAdult),
      goal: profile.rhythmGoal, checkInWeekday: profile.checkInWeekday)
    if let higher = RhythmDisplay.newHighWater(
      computed: computed, stored: profile.rhythmWeeksHighWater)
    {
      profile.rhythmWeeksHighWater = higher
      do {
        try context.save()
      } catch {
        context.rollback()
      }
    }
    return RhythmDisplay.weeksShown(computed: computed, highWater: profile.rhythmWeeksHighWater)
  }

  /// The earliest day with an entry or a day status.
  @MainActor
  private static func earliestDay(context: ModelContext) -> DayKey? {
    var entries = FetchDescriptor<LogEntry>(sortBy: [SortDescriptor(\.dayKey)])
    entries.fetchLimit = 1
    var statuses = FetchDescriptor<DayStatus>(sortBy: [SortDescriptor(\.dayKey)])
    statuses.fetchLimit = 1
    let keys: [String?] = [
      try? context.fetch(entries).first?.dayKey,
      try? context.fetch(statuses).first?.dayKey,
    ]
    return keys.compactMap { key in key.flatMap { DayKey($0) } }.min()
  }
}

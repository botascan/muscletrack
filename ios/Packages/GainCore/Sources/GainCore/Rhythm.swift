import Foundation

public enum RhythmDayState: String, Sendable {
  /// A complete day without a sick or travelling tag. It need not reach the target.
  case counted
  /// Sick or travelling: neither counts nor counts against.
  case neutral
  /// Not (yet) complete. Shown as an empty dot, never as a failure.
  case open
  /// After today.
  case future
}

/// One dot of the week.
public struct RhythmDay: Sendable, Hashable {
  public var day: DayKey
  public var state: RhythmDayState

  public init(day: DayKey, state: RhythmDayState) {
    self.day = day
    self.state = state
  }
}

/// A rhythm week: 7 days ending on the check-in weekday (02 §9).
public struct RhythmWeek: Sendable, Hashable {
  public var start: DayKey
  public var end: DayKey
  /// 7 items, `start` through `end`.
  public var days: [RhythmDay]
  public var countedDays: Int
  /// The user's goal, clamped to `rhythmGoalMin...rhythmGoalMax`.
  public var goal: Int
  /// `min(goal, 7 - neutral days)`.
  public var effectiveGoal: Int
  /// Counted days reached a positive effective goal.
  public var reached: Bool

  public init(
    start: DayKey, end: DayKey, days: [RhythmDay], countedDays: Int, goal: Int,
    effectiveGoal: Int, reached: Bool
  ) {
    self.start = start
    self.end = end
    self.days = days
    self.countedDays = countedDays
    self.goal = goal
    self.effectiveGoal = effectiveGoal
    self.reached = reached
  }
}

/// Weekly rhythm (02 §9): filled and neutral dots, no streaks.
public enum Rhythm {
  /// The 7-day week that ends on the check-in weekday and contains `day`.
  /// `checkInWeekday` uses `Calendar` numbering (1 = Sunday ... 7 = Saturday); other values
  /// wrap around modulo 7.
  public static func week(containing day: DayKey, checkInWeekday: Int) -> ClosedRange<DayKey> {
    let weekday = ((checkInWeekday - 1) % 7 + 7) % 7 + 1
    let end = day.adding(days: (weekday - day.weekday + 7) % 7)
    return end.adding(days: -6)...end
  }

  /// The week containing `today`, with each day's state. Days after `today` are `future`.
  /// Backfilled days count like any other: only the stored summaries matter.
  public static func week(
    today: DayKey, summaries: [DayKey: DaySummary], caloriesTarget: (DayKey) -> Double,
    goal: Int, checkInWeekday: Int, config: CoachConfig = .default
  ) -> RhythmWeek {
    evaluate(
      week(containing: today, checkInWeekday: checkInWeekday), today: today,
      summaries: summaries, caloriesTarget: caloriesTarget, goal: goal, config: config)
  }

  /// Completed past weeks (ended before `today`) whose counted days reached the effective
  /// goal. The week containing `today` is never included. Callers keep a high-water mark so
  /// the number shown only goes up.
  public static func weeksOnRhythm(
    through today: DayKey, summaries: [DayKey: DaySummary], caloriesTarget: (DayKey) -> Double,
    goal: Int, checkInWeekday: Int, config: CoachConfig = .default
  ) -> Int {
    let current = week(containing: today, checkInWeekday: checkInWeekday)
    guard let earliest = summaries.keys.filter({ $0 <= today }).min() else { return 0 }
    var start = week(containing: earliest, checkInWeekday: checkInWeekday).lowerBound
    var count = 0
    while start < current.lowerBound {
      let range = start...start.adding(days: 6)
      let result = evaluate(
        range, today: today, summaries: summaries, caloriesTarget: caloriesTarget, goal: goal,
        config: config)
      if result.reached { count += 1 }
      start = start.adding(days: 7)
    }
    return count
  }

  private static func evaluate(
    _ range: ClosedRange<DayKey>, today: DayKey, summaries: [DayKey: DaySummary],
    caloriesTarget: (DayKey) -> Double, goal: Int, config: CoachConfig
  ) -> RhythmWeek {
    let days = DayKey.range(from: range.lowerBound, through: range.upperBound).map { day in
      RhythmDay(
        day: day,
        state: state(
          of: day, today: today, summary: summaries[day], caloriesTarget: caloriesTarget,
          config: config))
    }
    let counted = days.count { $0.state == .counted }
    let neutral = days.count { $0.state == .neutral }
    let clampedGoal = min(max(goal, config.rhythmGoalMin), config.rhythmGoalMax)
    // Neutral days neither count nor count against (02 §9): each lowers the goal by one.
    let effectiveGoal = max(0, min(clampedGoal - neutral, days.count - neutral))
    return RhythmWeek(
      start: range.lowerBound, end: range.upperBound, days: days, countedDays: counted,
      goal: clampedGoal, effectiveGoal: effectiveGoal,
      reached: effectiveGoal > 0 && counted >= effectiveGoal)
  }

  private static func state(
    of day: DayKey, today: DayKey, summary: DaySummary?, caloriesTarget: (DayKey) -> Double,
    config: CoachConfig
  ) -> RhythmDayState {
    if day > today { return .future }
    guard let summary else { return .open }
    if DayRules.isNeutral(summary) { return .neutral }
    return DayRules.isComplete(summary, caloriesTarget: caloriesTarget(day), config: config)
      ? .counted : .open
  }
}

import Foundation
import Testing

@testable import GainCore

@Suite("Weekly rhythm (02 §9)")
struct RhythmTests {
  private static let sunday = 1
  private static let wednesday = 4

  private static func d(_ text: String) -> DayKey { DayKey(text)! }

  /// A complete-by-confirmation day.
  private static func complete(_ text: String) -> DaySummary {
    DaySummary(
      day: d(text), macros: Macros(kcal: 3200, protein: 155, carbs: 430, fat: 95),
      entryCount: 5, completion: .complete)
  }

  private static func tagged(_ text: String, _ tag: DayTagKind, complete: Bool = false)
    -> DaySummary
  {
    DaySummary(
      day: d(text), macros: .zero, entryCount: complete ? 1 : 0,
      completion: complete ? .complete : .unknown, tags: [tag])
  }

  private static func byDay(_ summaries: [DaySummary]) -> [DayKey: DaySummary] {
    Dictionary(uniqueKeysWithValues: summaries.map { ($0.day, $0) })
  }

  private static func target(_: DayKey) -> Double { 3200 }

  // MARK: Week boundaries

  @Test func sundayCheckInWeekRunsMondayToSunday() {
    // 6 Dec 2026 is a Sunday.
    #expect(
      Rhythm.week(containing: Self.d("2026-12-06"), checkInWeekday: Self.sunday)
        == Self.d("2026-11-30")...Self.d("2026-12-06"))
    #expect(
      Rhythm.week(containing: Self.d("2026-12-02"), checkInWeekday: Self.sunday)
        == Self.d("2026-11-30")...Self.d("2026-12-06"))
    #expect(
      Rhythm.week(containing: Self.d("2026-12-07"), checkInWeekday: Self.sunday)
        == Self.d("2026-12-07")...Self.d("2026-12-13"))
  }

  @Test func wednesdayCheckInWeekRunsThursdayToWednesday() {
    #expect(
      Rhythm.week(containing: Self.d("2026-12-06"), checkInWeekday: Self.wednesday)
        == Self.d("2026-12-03")...Self.d("2026-12-09"))
    #expect(
      Rhythm.week(containing: Self.d("2026-12-09"), checkInWeekday: Self.wednesday)
        == Self.d("2026-12-03")...Self.d("2026-12-09"))
    #expect(
      Rhythm.week(containing: Self.d("2026-12-10"), checkInWeekday: Self.wednesday)
        == Self.d("2026-12-10")...Self.d("2026-12-16"))
  }

  @Test func everyWeekIsSevenDaysEndingOnTheCheckInWeekday() {
    let start = Self.d("2026-12-01")
    for offset in 0..<21 {
      let day = start.adding(days: offset)
      for weekday in 1...7 {
        let week = Rhythm.week(containing: day, checkInWeekday: weekday)
        #expect(week.upperBound.days(since: week.lowerBound) == 6)
        #expect(week.upperBound.weekday == weekday)
        #expect(week.contains(day))
      }
    }
  }

  @Test func outOfRangeWeekdayWrapsAround() {
    let day = Self.d("2026-12-02")
    #expect(
      Rhythm.week(containing: day, checkInWeekday: 8)
        == Rhythm.week(containing: day, checkInWeekday: 1))
    #expect(
      Rhythm.week(containing: day, checkInWeekday: 0)
        == Rhythm.week(containing: day, checkInWeekday: 7))
  }

  // MARK: The current week

  @Test func currentWeekStatesWithSundayCheckIn() {
    // Today Wednesday 2 Dec. Mon confirmed, Tue presumed (3 entries, 2000 of 3200 = 62.5 %),
    // Wed (today) one entry so far: open. Thu to Sun are future.
    let tuesday = DaySummary(
      day: Self.d("2026-12-01"), macros: Macros(kcal: 2000, protein: 0, carbs: 0, fat: 0),
      entryCount: 3)
    let today = DaySummary(
      day: Self.d("2026-12-02"), macros: Macros(kcal: 600, protein: 0, carbs: 0, fat: 0),
      entryCount: 1)
    let week = Rhythm.week(
      today: Self.d("2026-12-02"),
      summaries: Self.byDay([Self.complete("2026-11-30"), tuesday, today]),
      caloriesTarget: Self.target, goal: 5, checkInWeekday: Self.sunday)
    #expect(week.start == Self.d("2026-11-30"))
    #expect(week.end == Self.d("2026-12-06"))
    #expect(
      week.days.map(\.day)
        == DayKey.range(from: Self.d("2026-11-30"), through: Self.d("2026-12-06")))
    #expect(
      week.days.map(\.state) == [.counted, .counted, .open, .future, .future, .future, .future])
    #expect(week.countedDays == 2)
    #expect(week.goal == 5)
    #expect(week.effectiveGoal == 5)
    #expect(!week.reached)
  }

  @Test func currentWeekWithWednesdayCheckIn() {
    // Today Friday 4 Dec; the week runs Thu 3 Dec to Wed 9 Dec.
    let week = Rhythm.week(
      today: Self.d("2026-12-04"),
      summaries: Self.byDay([
        Self.complete("2026-12-02"), Self.complete("2026-12-03"), Self.complete("2026-12-04"),
      ]),
      caloriesTarget: Self.target, goal: 3, checkInWeekday: Self.wednesday)
    #expect(week.start == Self.d("2026-12-03"))
    #expect(week.end == Self.d("2026-12-09"))
    #expect(
      week.days.map(\.state) == [.counted, .counted, .future, .future, .future, .future, .future])
    #expect(week.countedDays == 2)
    #expect(!week.reached)
  }

  @Test func reachedAtGoalNotBefore() {
    let days = ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04"]
    let four = Self.byDay(days.prefix(4).map(Self.complete))
    let five = Self.byDay(days.map(Self.complete))
    let today = Self.d("2026-12-06")
    let notYet = Rhythm.week(
      today: today, summaries: four, caloriesTarget: Self.target, goal: 5,
      checkInWeekday: Self.sunday)
    let reached = Rhythm.week(
      today: today, summaries: five, caloriesTarget: Self.target, goal: 5,
      checkInWeekday: Self.sunday)
    #expect(notYet.countedDays == 4)
    #expect(!notYet.reached)
    #expect(reached.countedDays == 5)
    #expect(reached.reached)
  }

  @Test func sickAndTravellingDaysAreNeutralAndLowerTheEffectiveGoal() {
    // Goal 5. Sick Mon (even though complete), travelling Tue and Wed: 3 neutral days,
    // effective goal 5 - 3 = 2. Thu to Sun complete: 4 counted, reached.
    let summaries = Self.byDay([
      Self.tagged("2026-11-30", .sick, complete: true),
      Self.tagged("2026-12-01", .travelling),
      Self.tagged("2026-12-02", .travelling),
      Self.complete("2026-12-03"), Self.complete("2026-12-04"),
      Self.complete("2026-12-05"), Self.complete("2026-12-06"),
    ])
    let week = Rhythm.week(
      today: Self.d("2026-12-06"), summaries: summaries, caloriesTarget: Self.target, goal: 5,
      checkInWeekday: Self.sunday)
    #expect(
      week.days.map(\.state) == [
        .neutral, .neutral, .neutral, .counted, .counted, .counted, .counted,
      ])
    #expect(week.countedDays == 4)
    #expect(week.effectiveGoal == 2)
    #expect(week.reached)
  }

  @Test func eachNeutralDayLowersTheGoalByOne() {
    // 02 §9: neutral days neither count nor count against (C7). 5 - 1 = 4; 7 - 1 = 6.
    let summaries = Self.byDay([Self.tagged("2026-11-30", .sick)])
    let five = Rhythm.week(
      today: Self.d("2026-12-06"), summaries: summaries, caloriesTarget: Self.target, goal: 5,
      checkInWeekday: Self.sunday)
    #expect(five.effectiveGoal == 4)
    let seven = Rhythm.week(
      today: Self.d("2026-12-06"), summaries: summaries, caloriesTarget: Self.target, goal: 7,
      checkInWeekday: Self.sunday)
    #expect(seven.effectiveGoal == 6)
  }

  /// Monday sick, Tuesday to Friday complete: four counted days reach a goal of five.
  @Test func sickDayDoesNotStopAWeekBeingReached() {
    var days = [Self.tagged("2026-11-30", .sick)]
    for day in ["2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04"] {
      days.append(
        DaySummary(
          day: Self.d(day), macros: .zero, entryCount: 1, completion: .complete, tags: []))
    }
    let week = Rhythm.week(
      today: Self.d("2026-12-06"), summaries: Self.byDay(days), caloriesTarget: Self.target,
      goal: 5, checkInWeekday: Self.sunday)
    #expect(week.countedDays == 4)
    #expect(week.effectiveGoal == 4)
    #expect(week.reached)
  }

  @Test func aWhollyNeutralWeekIsNotReached() {
    let days = DayKey.range(from: Self.d("2026-11-30"), through: Self.d("2026-12-06")).map {
      Self.tagged($0.rawValue, .travelling)
    }
    let week = Rhythm.week(
      today: Self.d("2026-12-06"), summaries: Self.byDay(days), caloriesTarget: Self.target,
      goal: 5, checkInWeekday: Self.sunday)
    #expect(week.effectiveGoal == 0)
    #expect(!week.reached)
  }

  @Test func otherTagsAreNotNeutral() {
    let summaries = Self.byDay([
      DaySummary(day: Self.d("2026-11-30"), macros: .zero, entryCount: 0, tags: [.unusualTraining]),
      DaySummary(
        day: Self.d("2026-12-01"), macros: .zero, entryCount: 1, completion: .complete,
        tags: [.routineChange]),
    ])
    let week = Rhythm.week(
      today: Self.d("2026-12-01"), summaries: summaries, caloriesTarget: Self.target, goal: 5,
      checkInWeekday: Self.sunday)
    #expect(week.days.prefix(2).map(\.state) == [.open, .counted])
    #expect(week.effectiveGoal == 5)
  }

  @Test func allNeutralWeekIsNotReached() {
    let days = DayKey.range(from: Self.d("2026-11-30"), through: Self.d("2026-12-06"))
    let summaries = Self.byDay(
      days.map { DaySummary(day: $0, macros: .zero, entryCount: 0, tags: [.sick]) })
    let week = Rhythm.week(
      today: Self.d("2026-12-06"), summaries: summaries, caloriesTarget: Self.target, goal: 5,
      checkInWeekday: Self.sunday)
    #expect(week.effectiveGoal == 0)
    #expect(week.countedDays == 0)
    #expect(!week.reached)
  }

  @Test func futureDaysAreFutureEvenWithData() {
    let week = Rhythm.week(
      today: Self.d("2026-12-02"), summaries: Self.byDay([Self.complete("2026-12-04")]),
      caloriesTarget: Self.target, goal: 5, checkInWeekday: Self.sunday)
    #expect(week.days[4].state == .future)
    #expect(week.countedDays == 0)
  }

  @Test func countedDoesNotNeedTheTargetButPresumedUsesEachDaysTarget() {
    // 2000 kcal with 3 entries: 62.5 % of 3200 (presumed) but 58.8 % of 3400 (not).
    let low = { (day: DayKey) in
      DaySummary(day: day, macros: Macros(kcal: 2000, protein: 0, carbs: 0, fat: 0), entryCount: 3)
    }
    let summaries = Self.byDay([low(Self.d("2026-11-30")), low(Self.d("2026-12-01"))])
    let target: (DayKey) -> Double = { $0 == Self.d("2026-11-30") ? 3200 : 3400 }
    let week = Rhythm.week(
      today: Self.d("2026-12-01"), summaries: summaries, caloriesTarget: target, goal: 5,
      checkInWeekday: Self.sunday)
    #expect(week.days.prefix(2).map(\.state) == [.counted, .open])
  }

  @Test func goalIsClampedToThreeThroughSeven() {
    let empty: [DayKey: DaySummary] = [:]
    let low = Rhythm.week(
      today: Self.d("2026-12-02"), summaries: empty, caloriesTarget: Self.target, goal: 1,
      checkInWeekday: Self.sunday)
    #expect(low.goal == 3)
    let high = Rhythm.week(
      today: Self.d("2026-12-02"), summaries: empty, caloriesTarget: Self.target, goal: 9,
      checkInWeekday: Self.sunday)
    #expect(high.goal == 7)
  }

  // MARK: Weeks on rhythm

  /// Sunday check-in weeks (Mon to Sun):
  /// - 16 to 22 Nov: two low unconfirmed days only -> not reached
  /// - 23 to 29 Nov: 5 complete -> reached
  /// - 30 Nov to 6 Dec: 4 complete + 3 sick -> effective goal 4 -> reached
  /// - 7 to 13 Dec: 4 complete -> not reached
  /// - 14 to 20 Dec (current): 5 complete Mon to Fri -> reached, but not a completed week
  private static let history: [DaySummary] = {
    let low = { (text: String) in
      DaySummary(
        day: d(text), macros: Macros(kcal: 500, protein: 0, carbs: 0, fat: 0), entryCount: 1)
    }
    return [low("2026-11-17"), low("2026-11-18")]
      + ["2026-11-23", "2026-11-24", "2026-11-25", "2026-11-27", "2026-11-29"].map(complete)
      + ["2026-11-30", "2026-12-02", "2026-12-04", "2026-12-06"].map(complete)
      + [
        tagged("2026-12-01", .sick), tagged("2026-12-03", .sick), tagged("2026-12-05", .travelling),
      ]
      + ["2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10"].map(complete)
      + ["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18"].map(complete)
      + [complete("2026-12-28")]  // future: ignored
  }()

  @Test func weeksOnRhythmCountsCompletedPastWeeksOnly() {
    let count = Rhythm.weeksOnRhythm(
      through: Self.d("2026-12-18"), summaries: Self.byDay(Self.history),
      caloriesTarget: Self.target, goal: 5, checkInWeekday: Self.sunday)
    #expect(count == 2)
  }

  @Test func currentWeekCountsOnlyAfterItEnds() {
    // On the check-in day itself the week is still current; the day after, it is past.
    let onSunday = Rhythm.weeksOnRhythm(
      through: Self.d("2026-12-20"), summaries: Self.byDay(Self.history),
      caloriesTarget: Self.target, goal: 5, checkInWeekday: Self.sunday)
    #expect(onSunday == 2)
    let onMonday = Rhythm.weeksOnRhythm(
      through: Self.d("2026-12-21"), summaries: Self.byDay(Self.history),
      caloriesTarget: Self.target, goal: 5, checkInWeekday: Self.sunday)
    #expect(onMonday == 3)
  }

  @Test func backfilledDaysCount() {
    // Backfilling Friday 11 Dec gives the week of 7 Dec its fifth day.
    let backfilled = Self.byDay(Self.history + [Self.complete("2026-12-11")])
    let count = Rhythm.weeksOnRhythm(
      through: Self.d("2026-12-18"), summaries: backfilled, caloriesTarget: Self.target, goal: 5,
      checkInWeekday: Self.sunday)
    #expect(count == 3)
  }

  @Test func weeksOnRhythmDependsOnCheckInWeekday() {
    // 10 to 14 Dec complete. Wednesday weeks: Thu 10 to Wed 16 Dec holds all five -> 1 week.
    // Sunday weeks: 7 to 13 Dec holds four and 14 Dec is in the current week -> 0 weeks.
    let days = ["2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13", "2026-12-14"]
    let summaries = Self.byDay(days.map(Self.complete))
    let today = Self.d("2026-12-17")
    #expect(
      Rhythm.weeksOnRhythm(
        through: today, summaries: summaries, caloriesTarget: Self.target, goal: 5,
        checkInWeekday: Self.wednesday) == 1)
    #expect(
      Rhythm.weeksOnRhythm(
        through: today, summaries: summaries, caloriesTarget: Self.target, goal: 5,
        checkInWeekday: Self.sunday) == 0)
  }

  @Test func weeksOnRhythmIsZeroWithoutHistory() {
    #expect(
      Rhythm.weeksOnRhythm(
        through: Self.d("2026-12-18"), summaries: [:], caloriesTarget: Self.target, goal: 5,
        checkInWeekday: Self.sunday) == 0)
    // Only future data.
    #expect(
      Rhythm.weeksOnRhythm(
        through: Self.d("2026-12-01"), summaries: Self.byDay([Self.complete("2026-12-20")]),
        caloriesTarget: Self.target, goal: 5, checkInWeekday: Self.sunday) == 0)
  }

  @Test func weeksOnRhythmRespectsGoal() {
    // With goal 4 the week of 7 Dec (4 complete) also counts.
    let count = Rhythm.weeksOnRhythm(
      through: Self.d("2026-12-18"), summaries: Self.byDay(Self.history),
      caloriesTarget: Self.target, goal: 4, checkInWeekday: Self.sunday)
    #expect(count == 3)
  }
}

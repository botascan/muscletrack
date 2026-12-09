import Foundation
import GainCore
import GainData
import GainUI
import Testing

@testable import MuscleTrack

/// Today's pure logic: backfill window, titles, fuel card modes, numbers-light words, rhythm
/// mapping, meal grouping, first-day and return notes, copy candidates.
struct TodayLogicTests {
  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
    return calendar
  }()
  private static let locale = Locale(identifier: "en_GB")
  private let today = DayKey(year: 2026, month: 12, day: 6)

  // MARK: Backfill

  @Test func backfillCoversTheLastSevenDays() {
    #expect(Backfill.earliest(today: today) == DayKey(year: 2026, month: 11, day: 29))
    #expect(Backfill.day(nil, today: today) == today)
    #expect(Backfill.canGoBack(nil, today: today))
    #expect(!Backfill.canGoForward(nil, today: today))
    let yesterday = Backfill.moved(nil, by: -1, today: today)
    #expect(yesterday == DayKey(year: 2026, month: 12, day: 5))
    #expect(Backfill.canGoForward(yesterday, today: today))
    #expect(Backfill.moved(yesterday, by: 1, today: today) == nil)
  }

  @Test func backfillClampsToTheWindow() {
    let earliest = Backfill.earliest(today: today)
    #expect(Backfill.moved(nil, by: -30, today: today) == earliest)
    #expect(!Backfill.canGoBack(earliest, today: today))
    #expect(Backfill.moved(earliest, by: 30, today: today) == nil)
    // A viewed day that left the window (the date moved on) means today.
    let stale = today.adding(days: -8)
    #expect(Backfill.normalized(stale, today: today) == nil)
    #expect(Backfill.day(stale, today: today) == today)
    #expect(Backfill.normalized(today, today: today) == nil)
    #expect(Backfill.normalized(today.adding(days: 1), today: today) == nil)
  }

  // MARK: Titles

  @Test func dayTitlesAreRelativeThenWeekdays() {
    let calendar = Self.calendar
    #expect(DayTitle.short(today, today: today, calendar: calendar, locale: Self.locale) == "Today")
    #expect(
      DayTitle.short(today.adding(days: -1), today: today, calendar: calendar, locale: Self.locale)
        == "Yesterday")
    #expect(
      DayTitle.short(today.adding(days: -2), today: today, calendar: calendar, locale: Self.locale)
        == "Friday")
    let long = DayTitle.long(today, calendar: calendar, locale: Self.locale)
    #expect(long.contains("Sunday"))
    #expect(long.contains("6"))
    #expect(long.contains("December"))
  }

  // MARK: Targets over time

  @Test func targetTimelinePicksTheNewestEffectiveSet() {
    let old = TargetValues.prototypeDefaults
    var newer = old
    newer.calories = 3400
    let timeline = TargetTimeline([
      (day: DayKey(year: 2026, month: 12, day: 1), values: newer),
      (day: DayKey(year: 2026, month: 11, day: 1), values: old),
    ])
    #expect(timeline.values(on: DayKey(year: 2026, month: 10, day: 31)) == nil)
    #expect(timeline.values(on: DayKey(year: 2026, month: 11, day: 15))?.calories == 3200)
    #expect(timeline.values(on: DayKey(year: 2026, month: 12, day: 1))?.calories == 3400)
    #expect(timeline.values(on: today)?.calories == 3400)
  }

  @Test func underEighteenRhythmUsesNoTarget() {
    let timeline = TargetTimeline([(day: today, values: .prototypeDefaults)])
    #expect(RhythmTargets.calories(timeline: timeline, isAdult: true)(today) == 3200)
    #expect(RhythmTargets.calories(timeline: timeline, isAdult: true)(today.adding(days: -1)) == 0)
    #expect(RhythmTargets.calories(timeline: timeline, isAdult: false)(today) == 0)
  }

  // MARK: Fuel card

  @Test func adultWithTargetSeesFiguresAndVerdicts() {
    let eaten = Macros(kcal: 1464, protein: 75, carbs: 144, fat: 64)
    let card = FuelCardModel.make(
      eaten: eaten, entryCount: 6, targets: .prototypeDefaults, targetsVisible: true,
      numbersLight: false, averageMealKcal: 500)
    guard case .targets(let targets, let status) = card.mode else {
      Issue.record("Expected figures, got \(card.mode)")
      return
    }
    #expect(targets == .prototypeDefaults)
    #expect(status.kcalToGo == 1736)
    #expect(status.proteinToGo == 80)
    #expect(!card.reachedTarget)
  }

  @Test func underEighteenGetsTotalsWithoutTargets() {
    let eaten = Macros(kcal: 1200, protein: 60, carbs: 150, fat: 40)
    let card = FuelCardModel.make(
      eaten: eaten, entryCount: 3, targets: .prototypeDefaults, targetsVisible: false,
      numbersLight: false, averageMealKcal: 500)
    #expect(card.mode == .totals)
    #expect(!card.reachedTarget)
    let light = FuelCardModel.make(
      eaten: eaten, entryCount: 3, targets: .prototypeDefaults, targetsVisible: false,
      numbersLight: true, averageMealKcal: 500)
    #expect(light.mode == .count)
  }

  @Test func noTargetSetShowsTotals() {
    let card = FuelCardModel.make(
      eaten: .zero, entryCount: 0, targets: nil, targetsVisible: true, numbersLight: false,
      averageMealKcal: nil)
    #expect(card.mode == .totals)
  }

  @Test func numbersLightUsesWordsAndTheGauge() {
    let card = FuelCardModel.make(
      eaten: Macros(kcal: 2200, protein: 100, carbs: 250, fat: 70), entryCount: 8,
      targets: .prototypeDefaults, targetsVisible: true, numbersLight: true,
      averageMealKcal: 509)
    guard case .words(_, let status, let words) = card.mode else {
      Issue.record("Expected words, got \(card.mode)")
      return
    }
    #expect(status.kcalToGo == 1000)
    #expect(words == .meals(2))
  }

  @Test func reachingTheTargetIsFuelledAndOverMaxIsNeutral() {
    let card = FuelCardModel.make(
      eaten: Macros(kcal: 3550, protein: 170, carbs: 400, fat: 100), entryCount: 12,
      targets: .prototypeDefaults, targetsVisible: true, numbersLight: false,
      averageMealKcal: 500)
    #expect(card.reachedTarget)
    guard case .targets(_, let status) = card.mode else {
      Issue.record("Expected figures")
      return
    }
    #expect(status.overMax)
    #expect(status.kcalToGo == 0)
  }

  // MARK: Numbers-light words

  @Test func mealsToGoWords() {
    #expect(MealsToGo.make(kcalToGo: 0, averageMealKcal: 500, targetKcal: 3200) == .fuelled)
    #expect(MealsToGo.make(kcalToGo: -10, averageMealKcal: 500, targetKcal: 3200) == .fuelled)
    #expect(MealsToGo.make(kcalToGo: 200, averageMealKcal: 600, targetKcal: 3200) == .aSnack)
    #expect(MealsToGo.make(kcalToGo: 600, averageMealKcal: 600, targetKcal: 3200) == .oneMeal)
    #expect(MealsToGo.make(kcalToGo: 1200, averageMealKcal: 600, targetKcal: 3200) == .meals(2))
    // No saved meals: a quarter of the target is a meal.
    #expect(MealsToGo.make(kcalToGo: 1600, averageMealKcal: nil, targetKcal: 3200) == .meals(2))
    // A tiny saved meal never turns the words into a long list.
    #expect(MealsToGo.make(kcalToGo: 3200, averageMealKcal: 50, targetKcal: 3200) == .meals(6))
  }

  @Test func mealsToGoTextSpellsTheNumberOut() {
    #expect(MealsToGo.meals(2).text.lowercased().contains("two"))
    #expect(MealsToGo.fuelled.text == "Fuelled for today")
    for words in [MealsToGo.fuelled, .aSnack, .oneMeal, .meals(3)] {
      #expect(!words.text.isEmpty)
      #expect(CopyRules.violations(in: words.text).isEmpty)
    }
  }

  // MARK: Rhythm

  @Test func rhythmStatesMapOneToOne() {
    #expect(RhythmDisplay.dotState(.counted) == .counted)
    #expect(RhythmDisplay.dotState(.neutral) == .neutral)
    #expect(RhythmDisplay.dotState(.open) == .open)
    #expect(RhythmDisplay.dotState(.future) == .future)
  }

  @Test func rhythmDotsFollowTheWeek() {
    let summaries: [DayKey: DaySummary] = [
      today.adding(days: -6): DaySummary(
        day: today.adding(days: -6), macros: .zero, entryCount: 0, completion: .complete),
      today.adding(days: -5): DaySummary(
        day: today.adding(days: -5), macros: .zero, entryCount: 0, tags: [.sick]),
    ]
    let week = Rhythm.week(
      today: today, summaries: summaries, caloriesTarget: { _ in 3200 }, goal: 5,
      checkInWeekday: 1)
    let dots = RhythmDisplay.dots(week)
    #expect(dots.count == 7)
    #expect(dots[0] == .counted)
    #expect(dots[1] == .neutral)
    #expect(dots[6] == .open)
  }

  @Test func weeksOnRhythmOnlyGoesUp() {
    #expect(RhythmDisplay.weeksShown(computed: 2, highWater: 4) == 4)
    #expect(RhythmDisplay.weeksShown(computed: 5, highWater: 4) == 5)
    #expect(RhythmDisplay.newHighWater(computed: 5, stored: 4) == 5)
    #expect(RhythmDisplay.newHighWater(computed: 4, stored: 4) == nil)
    #expect(RhythmDisplay.newHighWater(computed: 1, stored: 4) == nil)
    #expect(RhythmDisplay.weeksText(0) == nil)
    #expect(RhythmDisplay.weeksText(1) != nil)
    #expect(RhythmDisplay.weeksText(3)?.contains("3") == true)
    #expect(RhythmDisplay.weeksText(3)?.lowercased().contains("streak") == false)
  }

  // MARK: Entries

  private func entry(
    _ name: String, meal: UUID?, mealName: String? = nil, at seconds: TimeInterval,
    estimate: Bool = false
  ) -> EntryItem {
    EntryItem(
      id: UUID(), foodName: name, quantity: 100, unitName: estimate ? "estimate" : "g",
      macros: Macros(kcal: 100, protein: 5, carbs: 10, fat: 2), isEstimate: estimate,
      mealID: meal, mealName: mealName, loggedAt: Date(timeIntervalSince1970: seconds))
  }

  @Test func entriesGroupByMealInTheOrderFirstLogged() {
    let breakfast = UUID()
    let lunch = UUID()
    let entries = [
      entry("Oats", meal: breakfast, mealName: "Breakfast", at: 1),
      entry("Milk", meal: breakfast, mealName: "Breakfast", at: 1.001),
      entry("Banana", meal: nil, at: 5),
      entry("Rice", meal: lunch, mealName: "Lunch", at: 10),
      entry("Apple", meal: nil, at: 20),
      entry("Oats", meal: breakfast, mealName: "Breakfast", at: 30),
    ]
    let groups = EntryGrouping.groups(entries.shuffled())
    #expect(groups.map(\.key) == [.meal(breakfast), .other, .meal(lunch)])
    #expect(groups.map(\.title) == ["Breakfast", "Other", "Lunch"])
    #expect(groups[0].entries.map(\.foodName) == ["Oats", "Milk", "Oats"])
    #expect(groups[1].entries.map(\.foodName) == ["Banana", "Apple"])
    #expect(groups[0].totals.kcal == 300)
  }

  @Test func noEntriesNoGroups() {
    #expect(EntryGrouping.groups([]).isEmpty)
  }

  @Test func unnamedQuickAddShowsTheLocalisedLabel() {
    let quick = entry(LogService.quickAddDefaultName, meal: nil, at: 1, estimate: true)
    #expect(quick.displayName == "Quick add")
    let named = entry("Restaurant", meal: nil, at: 1, estimate: true)
    #expect(named.displayName == "Restaurant")
    #expect(EntryText.quantity(1, unitName: LogService.estimateUnitName) == nil)
    #expect(EntryRowText.detail(named, locale: Self.locale).hasPrefix("Estimate"))
  }

  @Test func quantitiesReadWithUnits() {
    let locale = Self.locale
    #expect(EntryText.quantity(150, unitName: "g", locale: locale) == "150 g")
    #expect(EntryText.quantity(2, unitName: "egg", locale: locale) == "2 egg")
    #expect(EntryText.quantity(1.5, unitName: "tbsp", locale: locale) == "1.5 tbsp")
    #expect(EntryText.quantitySpoken(150, unitName: "g", locale: locale) == "150 grams")
  }

  @Test func entryVoiceOverValueHidesEnergyInNumbersLight() {
    let item = entry("Oats", meal: nil, at: 1)
    let full = EntryRowText.spoken(item, numbersLight: false, locale: Self.locale)
    let light = EntryRowText.spoken(item, numbersLight: true, locale: Self.locale)
    #expect(full.contains("kilocalories"))
    #expect(!light.contains("kilocalories"))
    #expect(light.contains("100 grams"))
  }

  // MARK: First day and return

  @Test func firstDayShowsUntilSomethingIsLogged() {
    #expect(
      TodayIntro.make(viewingToday: true, todayHasEntries: false, lastLoggedDay: nil, today: today)
        == .firstDay)
    #expect(
      TodayIntro.make(viewingToday: true, todayHasEntries: true, lastLoggedDay: nil, today: today)
        == nil)
    #expect(
      TodayIntro.make(viewingToday: false, todayHasEntries: false, lastLoggedDay: nil, today: today)
        == nil)
  }

  @Test func returnAfterAbsenceGreetsWithoutStreakTalk() {
    #expect(
      TodayIntro.make(
        viewingToday: true, todayHasEntries: false, lastLoggedDay: today.adding(days: -1),
        today: today) == nil)
    #expect(
      TodayIntro.make(
        viewingToday: true, todayHasEntries: false, lastLoggedDay: today.adding(days: -3),
        today: today) == nil)
    #expect(
      TodayIntro.make(
        viewingToday: true, todayHasEntries: false, lastLoggedDay: today.adding(days: -4),
        today: today) == .welcomeBack)
  }

  @Test func firstDaySummaryShowsTheMealsAgainstTheTarget() {
    let text = FirstDaySummary.text(
      savedMealsKcal: 2546, mealCount: 5, targets: .prototypeDefaults, numbersLight: false,
      locale: Self.locale)
    #expect(text.contains("2,550"))
    #expect(text.contains("3,200"))
    #expect(CopyRules.violations(in: text).isEmpty)

    let light = FirstDaySummary.text(
      savedMealsKcal: 2546, mealCount: 5, targets: .prototypeDefaults, numbersLight: true,
      locale: Self.locale)
    let hasDigits = light.contains(where: \.isNumber)
    #expect(!hasDigits)
    #expect(light.contains("most"))

    let minor = FirstDaySummary.text(
      savedMealsKcal: 2546, mealCount: 5, targets: nil, numbersLight: false, locale: Self.locale)
    #expect(minor.contains("2,550"))
    #expect(!minor.contains("target"))

    let none = FirstDaySummary.text(
      savedMealsKcal: 0, mealCount: 0, targets: .prototypeDefaults, numbersLight: false)
    #expect(none.contains("Log food"))
  }

  // MARK: Copy a day

  @Test func copyCandidatesAreOtherDaysWithEntriesNewestFirst() {
    func summary(_ offset: Int, entries: Int) -> DaySummary {
      DaySummary(day: today.adding(days: offset), macros: .zero, entryCount: entries)
    }
    let summaries = Dictionary(
      uniqueKeysWithValues: [
        summary(-3, entries: 4), summary(-1, entries: 6), summary(-2, entries: 0),
        summary(0, entries: 2), summary(1, entries: 3),
      ].map { ($0.day, $0) })
    let days = CopyCandidates.days(summaries: summaries, target: today, today: today)
    #expect(days.map(\.day) == [today.adding(days: -1), today.adding(days: -3)])
    let backfilling = CopyCandidates.days(
      summaries: summaries, target: today.adding(days: -1), today: today)
    #expect(backfilling.map(\.day) == [today, today.adding(days: -3)])
  }

  /// "Earlier day…" reaches any past day, not only the last four weeks (F05, C11).
  @Test func anEarlierDayIsTheChosenCalendarDateUpToToday() {
    let calendar = Self.calendar
    let longAgo = DayKey(year: 2025, month: 3, day: 14)
    // Any time on the chosen date means that date, even before the day-start hour.
    #expect(
      CopyCandidates.pickedDay(
        longAgo.date(hour: 1, calendar: calendar), calendar: calendar, today: today) == longAgo)
    #expect(
      CopyCandidates.pickedDay(
        longAgo.date(hour: 23, minute: 59, calendar: calendar), calendar: calendar, today: today)
        == longAgo)
    #expect(longAgo < today.adding(days: -CopyCandidates.lookbackDays))
    // Never after today.
    #expect(
      CopyCandidates.pickedDay(
        today.adding(days: 3).noon(calendar: calendar), calendar: calendar, today: today) == today)

    let withEntries = DaySummary(day: longAgo, macros: .zero, entryCount: 5)
    #expect(CopyCandidates.canCopy(withEntries, target: today))
    #expect(!CopyCandidates.canCopy(withEntries, target: longAgo))
    #expect(
      !CopyCandidates.canCopy(
        DaySummary(day: longAgo, macros: .zero, entryCount: 0), target: today))
    #expect(!CopyCandidates.canCopy(nil, target: today))
  }

  @Test @MainActor func anEarlierDaysSummaryComesFromTheStore() throws {
    let model = try AppModel(
      launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding", "-today", "2026-12-06"]))
    let meal = try #require(MealRepository(context: model.context).all().first)
    let old = model.today().adding(days: -60)
    try model.logService.logMeal(meal, on: old)
    let summary = try #require(CopyDayData.summary(of: old, model: model))
    #expect(summary.entryCount > 0)
    #expect(CopyCandidates.canCopy(summary, target: model.today()))
    #expect(
      !CopyCandidates.canCopy(
        CopyDayData.summary(of: old.adding(days: -1), model: model), target: model.today()))
  }

  // MARK: Tags and copy

  @Test func tagsHaveNamesAndOneLineExplanations() {
    for kind in DayTagKind.allCases {
      #expect(!kind.title.isEmpty)
      #expect(!kind.explanation.contains("\n"))
      #expect(CopyRules.violations(in: kind.explanation).isEmpty)
    }
    #expect(TodayDayText.tags([.travelling, .sick]).hasPrefix("Sick"))
    #expect(TodayDayText.tags([]).isEmpty)
  }

  @Test func dayStatusCopyFollowsTheRules() {
    for completion in DayCompletion.allCases {
      for adult in [true, false] {
        let text = TodayDayText.completionFooter(completion, isAdult: adult)
        #expect(!text.isEmpty)
        #expect(CopyRules.violations(in: text).isEmpty)
        if !adult { #expect(!text.contains("target")) }
      }
    }
  }
}

/// 02 §10 and 06: words that never appear in copy.
enum CopyRules {
  static let banned = [
    "failed", "missed", "bad", "cheat", "behind schedule", "you broke", "earn", "burn it off",
    "streak", "skinny", "huge",
  ]

  static func violations(in text: String) -> [String] {
    let lower = text.lowercased()
    return banned.filter { lower.contains($0) }
  }
}

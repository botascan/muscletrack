import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// Today and the Log sheet against a real in-memory store: what the snapshot reads and what
/// the log actions write, including undo.
@MainActor
struct TodaySnapshotTests {
  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
    return calendar
  }()
  private let today = DayKey(year: 2026, month: 12, day: 6)

  private func makeModel() throws -> AppModel {
    #if DEBUG
      let arguments = ["app", "-ui-testing", "-skip-onboarding", "-today", "2026-12-06"]
    #else
      let arguments = ["app", "-ui-testing", "-skip-onboarding"]
    #endif
    return try AppModel(launch: LaunchOptions(arguments: arguments), calendar: Self.calendar)
  }

  private func meal(_ name: String, in model: AppModel) throws -> MealItem {
    try #require(
      MealItem.load(context: model.context, day: model.logDay()).first { $0.name == name })
  }

  @Test func firstDayShowsTheMealsAndNoEntries() throws {
    let model = try makeModel()
    let snapshot = TodaySnapshot.load(model: model)
    #expect(snapshot.intro == .firstDay)
    #expect(snapshot.entries.isEmpty)
    #expect(
      snapshot.meals.map(\.name) == ["Breakfast", "Lunch", "Snack", "Dinner", "Evening Snack"])
    // 01: all five preset meals add up to about 2,546 kcal against 3,200.
    #expect(abs(snapshot.savedMealsKcal - 2546) < 5)
    #expect(snapshot.targets?.calories == 3200)
    guard case .targets = snapshot.fuel.mode else {
      Issue.record("Expected figures, got \(snapshot.fuel.mode)")
      return
    }
  }

  @Test func loggingAMealGroupsItsEntriesAndChecksTheButton() throws {
    let model = try makeModel()
    let toasts = ToastCenter()
    let breakfast = try meal("Breakfast", in: model)
    try LogActions(model: model, toasts: toasts).logMeal(breakfast.id)

    let snapshot = TodaySnapshot.load(model: model)
    #expect(snapshot.intro == nil)
    #expect(snapshot.groups.count == 1)
    #expect(snapshot.groups.first?.title == "Breakfast")
    #expect(snapshot.groups.first?.entries.map(\.foodName).first == "Oats (dry)")
    #expect(snapshot.meals.first { $0.name == "Breakfast" }?.isLogged == true)
    #expect(snapshot.meals.first { $0.name == "Breakfast" }?.loggedCount == 1)
    #expect(snapshot.meals.first { $0.name == "Lunch" }?.isLogged == false)
    #expect(snapshot.meals.first { $0.name == "Lunch" }?.loggedCount == 0)
    #expect(toasts.current?.message == "Breakfast logged")
  }

  @Test func stepperCountReturnsToZeroAfterASecondAdd() throws {
    let model = try makeModel()
    let toasts = ToastCenter()
    let actions = LogActions(model: model, toasts: toasts)
    let breakfast = try meal("Breakfast", in: model)
    let lunch = try meal("Lunch", in: model)

    #expect(try actions.logMeal(breakfast.id))
    #expect(try actions.logAnotherServing(breakfast.id))
    #expect(servingCount(breakfast, in: model) == 2)

    // The toast replaces itself, so Undo removes only the latest serving.
    toasts.performUndo(try #require(toasts.current).id)
    #expect(servingCount(breakfast, in: model) == 1)
    try actions.removeLatestServing(breakfast.id)
    #expect(servingCount(breakfast, in: model) == 0)
    #expect(TodaySnapshot.load(model: model).entries.isEmpty)

    // Logging again is fully removable, and another meal keeps its own count.
    #expect(try actions.logMeal(breakfast.id))
    #expect(try actions.logMeal(lunch.id))
    #expect(try actions.logAnotherServing(lunch.id))
    try actions.removeLatestServing(lunch.id)
    try actions.removeLatestServing(lunch.id)
    #expect(servingCount(lunch, in: model) == 0)
    #expect(servingCount(breakfast, in: model) == 1)
    try actions.removeLatestServing(breakfast.id)
    #expect(servingCount(breakfast, in: model) == 0)
  }

  @Test func anotherServingRepeatsTheQuantitiesJustLogged() throws {
    let model = try makeModel()
    let actions = LogActions(model: model, toasts: ToastCenter())
    let breakfast = try meal("Breakfast", in: model)
    let stored = try #require(MealRepository(context: model.context).meal(uuid: breakfast.id))
    let oats = try #require(stored.orderedComponents.first { $0.food?.name == "Oats (dry)" })
    let overrides = try #require(
      MealOverrides.make(
        original: Self.savedQuantities(stored), edited: [oats.uuid: "100"],
        locale: Locale(identifier: "en_US")))
    #expect(try actions.logMeal(breakfast.id, overrides: overrides))
    #expect(try actions.logAnotherServing(breakfast.id))
    let quantities = TodaySnapshot.load(model: model).entries.filter { $0.foodName == "Oats (dry)" }
      .map(\.quantity)
    #expect(quantities == [100, 100])
    try actions.removeLatestServing(breakfast.id)
    #expect(servingCount(breakfast, in: model) == 1)
    let remaining = TodaySnapshot.load(model: model).entries.first { $0.foodName == "Oats (dry)" }
    #expect(remaining?.quantity == 100)
    try actions.removeLatestServing(breakfast.id)
    #expect(servingCount(breakfast, in: model) == 0)
  }

  @Test func logPromptPrefillsYesterdayForThatMealOnly() throws {
    let model = try makeModel()
    let actions = LogActions(model: model, toasts: ToastCenter())
    model.viewedDay = today.adding(days: -1)
    let breakfast = try meal("Breakfast", in: model)
    let stored = try #require(MealRepository(context: model.context).meal(uuid: breakfast.id))
    let oats = try #require(stored.orderedComponents.first { $0.food?.name == "Oats (dry)" })
    let overrides = try #require(
      MealOverrides.make(
        original: Self.savedQuantities(stored), edited: [oats.uuid: "100"],
        locale: Locale(identifier: "en_US")))
    #expect(try actions.logMeal(breakfast.id, overrides: overrides))
    model.viewedDay = nil

    let components = Self.servingComponents(stored)
    let prompt = MealServings.promptQuantities(
      components: components,
      yesterday: MealServingRecord.load(
        context: model.context, day: today.adding(days: -1), mealID: breakfast.id))
    #expect(prompt[oats.uuid] == 100)
    for component in components where component.id != oats.uuid {
      #expect(prompt[component.id] == component.saved)
    }

    let lunch = try #require(
      MealRepository(context: model.context).all().first { $0.name == "Lunch" })
    let lunchComponents = Self.servingComponents(lunch)
    let lunchPrompt = MealServings.promptQuantities(
      components: lunchComponents,
      yesterday: MealServingRecord.load(
        context: model.context, day: today.adding(days: -1), mealID: lunch.uuid))
    #expect(
      lunchPrompt == Dictionary(uniqueKeysWithValues: lunchComponents.map { ($0.id, $0.saved) }))
  }

  private func servingCount(_ meal: MealItem, in model: AppModel) -> Int {
    MealItem.load(context: model.context, day: model.logDay()).first { $0.id == meal.id }?
      .loggedCount ?? -1
  }

  private static func savedQuantities(_ meal: Meal) -> [UUID: Double] {
    Dictionary(
      uniqueKeysWithValues: meal.orderedComponents.compactMap { component in
        guard component.food != nil else { return nil }
        return (component.uuid, component.quantity)
      })
  }

  private static func servingComponents(_ meal: Meal) -> [MealServingComponent] {
    meal.orderedComponents.compactMap { component in
      guard let food = component.food else { return nil }
      return MealServingComponent(
        id: component.uuid, foodID: food.uuid, foodName: food.name, saved: component.quantity)
    }
  }

  @Test func undoFromTheToastRemovesTheWholeMeal() throws {
    let model = try makeModel()
    let toasts = ToastCenter()
    let lunch = try meal("Lunch", in: model)
    try LogActions(model: model, toasts: toasts).logMeal(lunch.id)
    let toast = try #require(toasts.current)
    toasts.performUndo(toast.id)
    #expect(TodaySnapshot.load(model: model).entries.isEmpty)
  }

  @Test func multiplierScalesEveryComponent() throws {
    let model = try makeModel()
    let breakfast = try meal("Breakfast", in: model)
    try LogActions(model: model, toasts: ToastCenter()).logMeal(breakfast.id, multiplier: .double)
    let oats = try #require(TodaySnapshot.load(model: model).entries.first)
    #expect(oats.quantity == 160)
  }

  @Test func editThisTimeChangesOneComponentAndLeavesTheMeal() throws {
    let model = try makeModel()
    let stored = try #require(MealRepository(context: model.context).all().first)
    let oats = try #require(stored.orderedComponents.first)
    let overrides = try #require(
      MealOverrides.make(
        original: [oats.uuid: oats.quantity], edited: [oats.uuid: "100"],
        locale: Locale(identifier: "en_US")))
    try LogActions(model: model, toasts: ToastCenter()).logMeal(stored.uuid, overrides: overrides)
    let logged = TodaySnapshot.load(model: model).entries
    #expect(logged.first?.quantity == 100)
    #expect(logged.count == stored.orderedComponents.count)
    #expect(oats.quantity == 80)
  }

  @Test func backfilledLogsGoToTheViewedDay() throws {
    let model = try makeModel()
    model.viewedDay = Backfill.moved(nil, by: -1, today: model.today())
    let snack = try meal("Snack", in: model)
    try LogActions(model: model, toasts: ToastCenter()).logMeal(snack.id)

    let yesterday = TodaySnapshot.load(model: model)
    #expect(yesterday.day == today.adding(days: -1))
    #expect(!yesterday.isToday)
    #expect(yesterday.entries.count == 2)
    // No target was in force yet the day before -skip-onboarding: totals only.
    #expect(yesterday.fuel.mode == .totals)

    model.viewedDay = nil
    #expect(TodaySnapshot.load(model: model).entries.isEmpty)
  }

  @Test func quickAddIsAnEstimateWithTheLocalisedName() throws {
    let model = try makeModel()
    let draft = QuickAddDraft(kcal: "900", protein: "40")
    let macros = try #require(draft.macros(locale: Locale(identifier: "en_US")))
    try LogActions(model: model, toasts: ToastCenter()).quickAdd(draft, macros: macros)
    let entry = try #require(TodaySnapshot.load(model: model).entries.first)
    #expect(entry.isEstimate)
    #expect(entry.displayName == "Quick add")
    #expect(entry.macros.kcal == 900)
    #expect(TodaySnapshot.load(model: model).groups.first?.key == .other)
  }

  @Test func deleteAndRestoreThroughTheToast() throws {
    let model = try makeModel()
    let toasts = ToastCenter()
    let snack = try meal("Snack", in: model)
    try LogActions(model: model, toasts: toasts).logMeal(snack.id)
    let entry = try #require(TodaySnapshot.load(model: model).entries.first)
    try LogActions(model: model, toasts: toasts).delete([entry.id], name: entry.displayName)
    #expect(TodaySnapshot.load(model: model).entries.count == 1)
    let toast = try #require(toasts.current)
    #expect(toast.message == "Quark (low fat) removed")
    toasts.performUndo(toast.id)
    #expect(TodaySnapshot.load(model: model).entries.count == 2)
  }

  @Test func underEighteenSeesTotalsWithoutTargets() throws {
    let model = try makeModel()
    let profile = try #require(ProfileRepository(context: model.context).current())
    profile.birthYear = 2012
    try model.context.save()
    let snapshot = TodaySnapshot.load(model: model)
    #expect(!snapshot.isAdult)
    #expect(snapshot.targets == nil)
    #expect(snapshot.fuel.mode == .totals)
  }

  @Test func numbersLightUsesWords() throws {
    let model = try makeModel()
    let profile = try #require(ProfileRepository(context: model.context).current())
    profile.numbersLight = true
    try model.context.save()
    guard case .words(_, _, let words) = TodaySnapshot.load(model: model).fuel.mode else {
      Issue.record("Expected numbers-light words")
      return
    }
    #expect(words != .fuelled)
  }

  @Test func tagsAndCompletionAreReadForTheViewedDay() throws {
    let model = try makeModel()
    try model.logService.setTag(.sick, on: model.logDay(), enabled: true)
    try model.logService.setCompletion(.complete, on: model.logDay())
    let snapshot = TodaySnapshot.load(model: model)
    #expect(snapshot.tags == [.sick])
    #expect(snapshot.completion == .complete)
    // Sick is neutral for the rhythm (02 §9).
    #expect(snapshot.rhythm.days.last?.state == .neutral)
  }

  @Test func weeksOnRhythmIsStoredAsAHighWaterMark() throws {
    let model = try makeModel()
    // Five complete days in the week before this one (Mon 23 to Fri 27 November).
    for offset in 9...13 {
      try model.logService.setCompletion(.complete, on: today.adding(days: -offset))
    }
    #expect(RhythmWeeks.refresh(model: model) == 1)
    let profile = try #require(ProfileRepository(context: model.context).current())
    #expect(profile.rhythmWeeksHighWater == 1)

    // Clearing the days never lowers the number shown.
    for offset in 9...13 {
      try model.logService.setCompletion(.unknown, on: today.adding(days: -offset))
    }
    #expect(RhythmWeeks.refresh(model: model) == 1)
    #expect(profile.rhythmWeeksHighWater == 1)
  }

  @Test func copyCandidatesExcludeTheTargetDay() throws {
    let model = try makeModel()
    model.viewedDay = today.adding(days: -2)
    try LogActions(model: model, toasts: ToastCenter()).logMeal(try meal("Dinner", in: model).id)
    model.viewedDay = nil
    let data = CopyDayData.load(model: model)
    #expect(data.target == today)
    #expect(data.days.map(\.day) == [today.adding(days: -2)])

    let copies = try model.logService.copyDay(from: today.adding(days: -2), to: today)
    #expect(copies.count == 3)
    #expect(TodaySnapshot.load(model: model).groups.first?.title == "Dinner")
  }

  @Test func logSheetDataListsMealsRecentsAndSearch() throws {
    let model = try makeModel()
    let banana = try #require(FoodRepository(context: model.context).search("banana").first)
    try LogActions(model: model, toasts: ToastCenter()).logFood(banana, quantity: 118)

    let idle = LogSheetData.load(model: model, query: "")
    #expect(idle.meals.count == 5)
    #expect(idle.recents.map(\.name) == ["Banana"])
    #expect(idle.recents.first?.lastQuantity == 118)
    #expect(idle.pastDayBanner == nil)
    #expect(!idle.isSearching)

    let search = LogSheetData.load(model: model, query: "  oat ")
    #expect(search.isSearching)
    #expect(search.results.map(\.name) == ["Oats (dry)"])
    #expect(search.meals.isEmpty)

    model.viewedDay = today.adding(days: -1)
    #expect(LogSheetData.load(model: model, query: "").pastDayBanner != nil)
  }
}

import Foundation
import GainCore
import GainData
import Testing

@testable import MuscleTrack

/// The Log sheet's pure logic: quantity defaults and parsing, live previews, quick add,
/// meal multipliers and "Edit this time" overrides.
struct LogLogicTests {
  private static let us = Locale(identifier: "en_US")
  private static let de = Locale(identifier: "de_DE")

  // MARK: Quantity defaults

  @Test func quantityOpensWithTheLastUsedAmount() {
    #expect(QuantityDefaults.initial(basis: .per100g, lastQuantity: 150) == 150)
    #expect(QuantityDefaults.initial(basis: .perUnit, lastQuantity: 3) == 3)
  }

  @Test func quantityFallsBackToASensibleDefault() {
    #expect(QuantityDefaults.initial(basis: .per100g, lastQuantity: nil) == 100)
    #expect(QuantityDefaults.initial(basis: .perUnit, lastQuantity: nil) == 1)
    #expect(QuantityDefaults.initial(basis: .per100g, lastQuantity: 0) == 100)
    #expect(QuantityDefaults.initial(basis: .perUnit, lastQuantity: -2) == 1)
    #expect(QuantityDefaults.initial(basis: .per100g, lastQuantity: .nan) == 100)
  }

  @Test func gramsForPer100gFoodsAndUnitsForUnitFoods() {
    #expect(QuantityDefaults.unitLabel(basis: .per100g, unitName: "g") == "g")
    #expect(QuantityDefaults.unitLabel(basis: .per100g, unitName: "cup") == "g")
    #expect(QuantityDefaults.unitLabel(basis: .perUnit, unitName: " egg ") == "egg")
    #expect(QuantityDefaults.unitLabel(basis: .perUnit, unitName: "") == "g")
  }

  // MARK: Typing numbers

  @Test func editingTextHasNoGroupingAndAtMostTwoDecimals() {
    #expect(QuantityText.editing(100, locale: Self.us) == "100")
    #expect(QuantityText.editing(1.5, locale: Self.us) == "1.5")
    #expect(QuantityText.editing(1250, locale: Self.us) == "1250")
    #expect(QuantityText.editing(117.256, locale: Self.us) == "117.26")
    #expect(QuantityText.editing(1.5, locale: Self.de) == "1,5")
  }

  @Test func parsingAcceptsEitherDecimalSeparator() {
    #expect(QuantityText.parse("150", locale: Self.us) == 150)
    #expect(QuantityText.parse(" 1.5 ", locale: Self.us) == 1.5)
    #expect(QuantityText.parse("1,5", locale: Self.us) == 1.5)
    #expect(QuantityText.parse("1,5", locale: Self.de) == 1.5)
    #expect(QuantityText.parse("0", locale: Self.us) == 0)
    #expect(QuantityText.parse(".5", locale: Self.us) == 0.5)
  }

  @Test func parsingRejectsWhatCannotBeAQuantity() {
    for text in ["", " ", ".", "1.2.3", "-5", "abc", "1e5", "inf", "NaN", "12g"] {
      #expect(QuantityText.parse(text, locale: Self.us) == nil, "accepted \(text)")
    }
    #expect(QuantityText.positive("0", locale: Self.us) == nil)
    #expect(QuantityText.positive("0.1", locale: Self.us) == 0.1)
  }

  // MARK: Live preview

  @Test func livePreviewScalesFromTheFood() throws {
    let oats = Macros(kcal: 375, protein: 13, carbs: 60, fat: 7)
    let preview = try #require(LivePreview.macros(perBasis: oats, basis: .per100g, quantity: 80))
    #expect(preview.kcal == 300)
    #expect(abs(preview.protein - 10.4) < 1e-9)
    let egg = Macros(kcal: 78, protein: 6.5, carbs: 0.5, fat: 5.5)
    #expect(LivePreview.macros(perBasis: egg, basis: .perUnit, quantity: 2)?.kcal == 156)
    #expect(LivePreview.macros(perBasis: egg, basis: .perUnit, quantity: nil) == nil)
    #expect(LivePreview.macros(perBasis: egg, basis: .perUnit, quantity: 0) == nil)
  }

  @Test func editPreviewScalesTheSnapshotLikeTheService() {
    let snapshot = Macros(kcal: 300, protein: 10, carbs: 48, fat: 5.6)
    #expect(LivePreview.scaled(snapshot: snapshot, from: 80, to: 160)?.kcal == 600)
    #expect(LivePreview.scaled(snapshot: snapshot, from: 80, to: nil) == nil)
    #expect(LivePreview.scaled(snapshot: snapshot, from: 0, to: 10) == nil)
  }

  // MARK: Quick add

  @Test func quickAddNeedsCaloriesOnly() throws {
    let restaurant = QuickAddDraft(name: " Restaurant ", kcal: "900", protein: "40")
    let macros = try #require(restaurant.macros(locale: Self.us))
    #expect(macros == Macros(kcal: 900, protein: 40, carbs: 0, fat: 0))
    #expect(restaurant.trimmedName == "Restaurant")
    #expect(QuickAddDraft(kcal: "450").macros(locale: Self.us)?.kcal == 450)
    #expect(QuickAddDraft(kcal: "450").trimmedName.isEmpty)
  }

  @Test func quickAddRejectsMissingOrUnreadableFigures() {
    #expect(QuickAddDraft().macros(locale: Self.us) == nil)
    #expect(QuickAddDraft(kcal: "0").macros(locale: Self.us) == nil)
    #expect(QuickAddDraft(kcal: "-10").macros(locale: Self.us) == nil)
    #expect(QuickAddDraft(kcal: "500", protein: "lots").macros(locale: Self.us) == nil)
    #expect(QuickAddDraft(kcal: "500", fat: "-1").macros(locale: Self.us) == nil)
  }

  @Test func quickAddEditPrefillsFromTheEntry() {
    let draft = QuickAddDraft(
      name: "Restaurant", macros: Macros(kcal: 900, protein: 40, carbs: 0, fat: 12.5),
      locale: Self.us)
    #expect(draft.kcal == "900")
    #expect(draft.protein == "40")
    #expect(draft.carbs.isEmpty)
    #expect(draft.fat == "12.5")
  }

  // MARK: Meals

  @Test func multipliersAreHalfOneAndAHalfAndDouble() {
    #expect(MealMultiplier.allCases.map(\.rawValue) == [0.5, 1.5, 2])
    #expect(MealMultiplier.allCases.map(\.label) == ["½×", "1.5×", "2×"])
    #expect(Set(MealMultiplier.allCases.map(\.identifier)).count == 3)
    for multiplier in MealMultiplier.allCases {
      #expect(multiplier.menuTitle.contains(multiplier.label))
      #expect(!multiplier.spokenTitle.contains("×"))
    }
  }

  @Test func editThisTimeOverridesOnlyChangedComponents() throws {
    let oats = UUID()
    let milk = UUID()
    let banana = UUID()
    let original = [oats: 80.0, milk: 500.0, banana: 118.0]
    let overrides = try #require(
      MealOverrides.make(
        original: original, edited: [oats: "100", milk: "500", banana: "0"], locale: Self.us))
    #expect(overrides == [oats: 100, banana: 0])
    #expect(MealOverrides.logsSomething(original: original, overrides: overrides))
  }

  @Test func editThisTimeRejectsUnreadableInputAndAllZero() {
    let oats = UUID()
    let original = [oats: 80.0]
    #expect(MealOverrides.make(original: original, edited: [oats: "x"], locale: Self.us) == nil)
    #expect(MealOverrides.make(original: original, edited: [:], locale: Self.us) == [:])
    let zero = MealOverrides.make(original: original, edited: [oats: "0"], locale: Self.us) ?? [:]
    #expect(!MealOverrides.logsSomething(original: original, overrides: zero))
  }

  @Test func averageSavedMealSizeIgnoresEmptyMeals() {
    let meals = [
      Macros(kcal: 1000, protein: 0, carbs: 0, fat: 0),
      Macros(kcal: 500, protein: 0, carbs: 0, fat: 0),
      .zero,
    ]
    #expect(MealFigures.averageKcal(meals) == 750)
    #expect(MealFigures.averageKcal([]) == nil)
    #expect(MealFigures.averageKcal([.zero]) == nil)
  }

  @Test func promptUsesTheLatestServingAndZerosWhatWasLeftOut() {
    let oats = UUID()
    let milk = UUID()
    let banana = UUID()
    let meal = UUID()
    let components = [
      MealServingComponent(id: oats, foodID: oats, foodName: "Oats", saved: 80),
      MealServingComponent(id: milk, foodID: milk, foodName: "Milk", saved: 500),
      MealServingComponent(id: banana, foodID: banana, foodName: "Banana", saved: 118),
    ]
    let earlier = Date(timeIntervalSince1970: 0)
    let later = Date(timeIntervalSince1970: 10)
    let first = UUID()
    let second = UUID()
    let yesterday = [
      MealServingRecord(
        entryID: UUID(), mealID: meal, foodID: oats, foodName: "Oats", quantity: 40,
        batchID: first, loggedAt: earlier),
      MealServingRecord(
        entryID: UUID(), mealID: meal, foodID: milk, foodName: "Milk", quantity: 200,
        batchID: first, loggedAt: earlier),
      MealServingRecord(
        entryID: UUID(), mealID: meal, foodID: oats, foodName: "Oats", quantity: 100,
        batchID: second, loggedAt: later),
      MealServingRecord(
        entryID: UUID(), mealID: meal, foodID: milk, foodName: "Milk", quantity: 500,
        batchID: second, loggedAt: later),
    ]
    let prompt = MealServings.promptQuantities(components: components, yesterday: yesterday)
    #expect(prompt[oats] == 100)
    #expect(prompt[milk] == 500)
    #expect(prompt[banana] == 0)
    #expect(
      MealServings.promptQuantities(components: components, yesterday: [])
        == [oats: 80, milk: 500, banana: 118])
  }

  @Test func prefillMatchesTheSnapshotNameWhenTheFoodLinkIsGone() {
    let componentID = UUID()
    let component = MealServingComponent(
      id: componentID, foodID: UUID(), foodName: "Oats (dry)", saved: 80)
    let record = MealServingRecord(
      entryID: UUID(), mealID: UUID(), foodID: nil, foodName: "Oats (dry)", quantity: 90,
      batchID: UUID(), loggedAt: .distantPast)
    let prompt = MealServings.promptQuantities(components: [component], yesterday: [record])
    #expect(prompt[componentID] == 90)
  }

  @Test func countsAndTheLatestServingArePerMeal() {
    let meal = UUID()
    let other = UUID()
    let first = UUID()
    let second = UUID()
    let loose = UUID()
    let t0 = Date(timeIntervalSince1970: 0)
    let t1 = Date(timeIntervalSince1970: 5)
    let t2 = Date(timeIntervalSince1970: 9)
    let records = [
      MealServingRecord(
        entryID: UUID(), mealID: meal, foodID: nil, foodName: "Oats", quantity: 80,
        batchID: first, loggedAt: t0),
      MealServingRecord(
        entryID: UUID(), mealID: meal, foodID: nil, foodName: "Milk", quantity: 500,
        batchID: first, loggedAt: t0),
      MealServingRecord(
        entryID: UUID(), mealID: meal, foodID: nil, foodName: "Oats", quantity: 80,
        batchID: second, loggedAt: t1),
      MealServingRecord(
        entryID: loose, mealID: meal, foodID: nil, foodName: "Oats", quantity: 10,
        batchID: nil, loggedAt: t2),
      MealServingRecord(
        entryID: UUID(), mealID: other, foodID: nil, foodName: "Rice", quantity: 150,
        batchID: UUID(), loggedAt: t2),
    ]
    #expect(MealServings.counts(records)[meal] == 3)
    #expect(MealServings.counts(records)[other] == 1)
    #expect(MealServings.latestEntryIDs(records.filter { $0.mealID == meal }) == [loose])
    let repeated = MealServings.repeatQuantities(
      components: [
        MealServingComponent(id: first, foodID: nil, foodName: "Oats", saved: 80)
      ],
      today: records.filter { $0.mealID == meal })
    #expect(repeated == [first: 10])
  }
}

/// A double tap cannot double-log (04): meals reuse their batch within a second, and the food
/// and quick add screens keep one entry UUID each (C4).
@MainActor
struct DoubleTapTests {
  private func makeModel() throws -> AppModel {
    try AppModel(launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
  }

  @Test func aSecondTapWithinTheWindowReusesTheBatch() {
    var taps = MealTapGuard()
    let meal = UUID()
    let day = DayKey(year: 2026, month: 12, day: 6)
    let key = MealTapGuard.Key(mealID: meal, day: day, multiplier: 1, overrides: [:])
    let first = taps.batch(for: key, now: 100)
    #expect(!first.reused)
    let second = taps.batch(for: key, now: 100.4)
    #expect(second.reused)
    #expect(second.id == first.id)
    // Past the window it is a new, deliberate log.
    let later = taps.batch(for: key, now: 101.2)
    #expect(!later.reused)
    #expect(later.id != first.id)
    // Another meal, portion or day is never the same tap.
    let double = MealTapGuard.Key(mealID: meal, day: day, multiplier: 2, overrides: [:])
    #expect(!taps.batch(for: double, now: 101.3).reused)
    let otherDay = MealTapGuard.Key(
      mealID: meal, day: day.adding(days: -1), multiplier: 2, overrides: [:])
    #expect(!taps.batch(for: otherDay, now: 101.4).reused)
    let other = MealTapGuard.Key(mealID: UUID(), day: day, multiplier: 1, overrides: [:])
    #expect(!taps.batch(for: other, now: 101.5).reused)
    // A clock that went backwards is not trusted.
    #expect(!taps.batch(for: other, now: 50).reused)
  }

  @Test func doubleTappingAMealLogsItOnce() throws {
    let model = try makeModel()
    let meal = try #require(MealRepository(context: model.context).all().first)
    let actions = LogActions(model: model, toasts: ToastCenter())
    #expect(try actions.logMeal(meal.uuid))
    #expect(try actions.logMeal(meal.uuid))
    let entries = JournalRepository(context: model.context).entries(on: model.today())
      .filter { $0.mealID == meal.uuid }
    #expect(entries.count == meal.orderedComponents.count { $0.food != nil })
    #expect(Set(entries.map(\.batchID)).count == 1)
  }

  @Test func aFoodScreenLogsItsEntryOnce() throws {
    let model = try makeModel()
    let food = try #require(FoodRepository(context: model.context).all().first)
    let actions = LogActions(model: model, toasts: ToastCenter())
    let entryID = UUID()
    try actions.logFood(food, quantity: 120, entryID: entryID)
    try actions.logFood(food, quantity: 120, entryID: entryID)
    let draft = QuickAddDraft(name: "Restaurant", kcal: "900")
    let macros = try #require(draft.macros(locale: Locale(identifier: "en_US")))
    let quickID = UUID()
    try actions.quickAdd(draft, macros: macros, entryID: quickID)
    try actions.quickAdd(draft, macros: macros, entryID: quickID)
    let entries = JournalRepository(context: model.context).entries(on: model.today())
    #expect(entries.count { $0.uuid == entryID } == 1)
    #expect(entries.count { $0.uuid == quickID } == 1)
  }

  /// The Log sheet lists favourite foods (F04) when there are any, and not while searching.
  @Test func logSheetListsFavourites() throws {
    let model = try makeModel()
    let foods = FoodRepository(context: model.context)
    let none = LogSheetData.load(model: model, query: "")
    #expect(none.favourites.map(\.id) == foods.favourites().map(\.uuid))

    let food = try #require(foods.all().first { !$0.favourite })
    food.favourite = true
    try foods.save()
    model.storeMayHaveChanged()
    let data = LogSheetData.load(model: model, query: "")
    #expect(data.favourites.contains { $0.id == food.uuid && $0.name == food.name })
    #expect(data.favourites.map(\.name) == foods.favourites().map(\.name))
    #expect(LogSheetData.load(model: model, query: "oat").favourites.isEmpty)
  }
}

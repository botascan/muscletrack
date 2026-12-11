import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// The food questionnaire (onboarding steps "diet" and "tastes"): restrictions are hard rules,
/// answers choose the default meals option, and finishing installs only what fits.
@MainActor
struct OnboardingFoodQuestionnaireTests {
  private func makeAppModel() throws -> AppModel {
    try AppModel(launch: LaunchOptions(arguments: ["app", "-ui-testing", "-today", "2026-12-06"]))
  }

  private func adultAnswers(_ onboarding: OnboardingModel) {
    onboarding.birthYearText = "1990"
    onboarding.setUnitSystem(.metric)
    onboarding.heightCmText = "180"
    onboarding.weightText = "70"
    onboarding.sex = .male
    onboarding.activity = .light
    onboarding.experience = .novice
  }

  private func walk(_ onboarding: OnboardingModel, through last: OnboardingStep) {
    var step = OnboardingStep.welcome
    while step != last, let next = onboarding.next(after: step) {
      onboarding.advance(from: step)
      step = next
    }
  }

  // MARK: Steps

  @Test func dietAndTastesComeAfterTargetsAndBeforeMeals() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    onboarding.birthYearText = "1990"
    #expect(onboarding.next(after: .targets) == .diet)
    #expect(onboarding.next(after: .diet) == .tastes)
    #expect(onboarding.next(after: .tastes) == .meals)
    #expect(onboarding.canContinue(from: .diet) && onboarding.canContinue(from: .tastes))
  }

  @Test func tastesAreSkippedWhenMealsAlreadyExist() throws {
    let app = try makeAppModel()
    try Seeder.seedIfEmpty(app.context)
    try Seeder.addStarterMeals(app.context)
    let onboarding = OnboardingModel(today: app.today())
    onboarding.refresh(from: app.context, today: app.today())
    #expect(onboarding.existingMealCount > 0)
    #expect(!onboarding.steps.contains(.tastes))
    #expect(onboarding.steps.contains(.diet))
  }

  // MARK: Answers

  @Test func eatingPatternsReplaceEachOther() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    onboarding.toggle(.vegetarian)
    onboarding.toggle(.glutenFree)
    onboarding.toggle(.vegan)
    #expect(onboarding.restrictions == [.vegan, .glutenFree])
    onboarding.toggle(.vegan)
    #expect(onboarding.restrictions == [.glutenFree])
  }

  @Test func favouritesThatNoLongerFitAreDropped() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    onboarding.toggle(.chicken)
    onboarding.toggleFavouriteMeal("dn-salmon-potatoes-broccoli")
    onboarding.toggleFavouriteMeal("dn-lentil-dal-rice")
    #expect(onboarding.favouriteIngredients == [.chicken])
    #expect(onboarding.favouriteMealIDs.count == 2)
    onboarding.toggle(.vegan)
    #expect(onboarding.favouriteIngredients.isEmpty)
    #expect(onboarding.favouriteMealIDs == ["dn-lentil-dal-rice"])
  }

  @Test func aMealThatBreaksARestrictionCannotBePicked() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    onboarding.toggle(.fishFree)
    onboarding.toggleFavouriteMeal("dn-salmon-potatoes-broccoli")
    #expect(onboarding.favouriteMealIDs.isEmpty)
  }

  @Test func offeredIngredientsAndMealsFollowTheDiet() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    #expect(onboarding.availableIngredients.contains(.chicken))
    onboarding.toggle(.vegan)
    #expect(!onboarding.availableIngredients.contains(.chicken))
    #expect(onboarding.availableIngredients.contains(.beans))
    for slot in MealSlot.allCases {
      for meal in onboarding.selectableMeals(in: slot) {
        #expect(meal.isAllowed(excluding: onboarding.excludedTraits), "\(meal.id)")
      }
    }
  }

  // MARK: Default meals option

  @Test func noAnswersKeepTheStarterMealsAsTheDefault() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    adultAnswers(onboarding)
    walk(onboarding, through: .meals)
    #expect(onboarding.mealChoice == .starter)
  }

  @Test func answersMakePickedMealsTheDefault() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    adultAnswers(onboarding)
    onboarding.toggle(.rice)
    walk(onboarding, through: .meals)
    #expect(onboarding.mealChoice == .picked)
  }

  @Test func aDietThatBreaksTheStarterMealsNeverDefaultsToThem() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    adultAnswers(onboarding)
    #expect(!onboarding.starterMealsConflict)
    onboarding.toggle(.dairyFree)
    #expect(onboarding.starterMealsConflict)
    walk(onboarding, through: .meals)
    #expect(onboarding.mealChoice == .picked)
  }

  @Test func aChoiceThePersonMadeIsNotOverridden() {
    let onboarding = OnboardingModel(today: DayKey(year: 2026, month: 12, day: 6))
    adultAnswers(onboarding)
    onboarding.mealChoice = .later
    onboarding.toggle(.rice)
    walk(onboarding, through: .meals)
    #expect(onboarding.mealChoice == .later)
  }

  // MARK: Finishing

  @Test func finishingWithPickedMealsInstallsOnlyWhatFits() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.toggle(.vegan)
    onboarding.toggle(.glutenFree)
    onboarding.toggle(.beans)
    onboarding.mealChoice = .picked
    onboarding.prepareProposal()
    let expected = onboarding.suggestion
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())

    let meals = MealRepository(context: app.context).all()
    #expect(Set(meals.map(\.name)) == Set(expected.meals.map(\.name)))
    #expect(!meals.contains { $0.name == "Breakfast" })  // starter meals break a vegan diet
    let banned = Set(onboarding.excludedTraits.map(\.rawValue))
    for meal in meals {
      for component in meal.orderedComponents {
        let categories = Set(component.food?.categories ?? [])
        let clean = categories.isDisjoint(with: banned)
        #expect(clean, "\(meal.name)")
      }
    }
    #expect(RecipeRepository(context: app.context).all().count == expected.batches.count)
  }

  @Test func finishingStoresRestrictionsAsNeverSuggest() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.toggle(.eggFree)
    onboarding.toggle(.peanutFree)
    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(Set(profile.exclusions) == ["egg", "peanut"])
    // The starter foods learn their diet categories, so the coach respects the choice too.
    let foods = FoodRepository(context: app.context).all(includeArchived: true)
    #expect(foods.first { $0.name == "Egg" }?.categories == ["egg"])
    #expect(foods.first { $0.name == "Peanut butter" }?.categories == ["peanut"])
  }

  @Test func withoutRestrictionsNothingIsExcludedAndFoodsAreUntouched() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.exclusions.isEmpty)
    let egg = FoodRepository(context: app.context).all(includeArchived: true).first {
      $0.name == "Egg"
    }
    #expect(egg?.categories.isEmpty == true)
  }

  @Test func importedMealsAreKeptAndNothingIsInstalled() throws {
    let app = try makeAppModel()
    try Seeder.seedIfEmpty(app.context)
    _ = try MealRepository(context: app.context).create(
      name: "My meal",
      components: [
        (
          try #require(
            FoodRepository(context: app.context).all().first { $0.name == "Banana" }), 100
        )
      ])
    let onboarding = OnboardingModel(today: app.today())
    onboarding.refresh(from: app.context, today: app.today())
    adultAnswers(onboarding)
    onboarding.toggle(.vegan)
    onboarding.mealChoice = .picked
    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    #expect(MealRepository(context: app.context).all().map(\.name) == ["My meal"])
  }
}

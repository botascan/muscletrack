import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("PresetInstaller")
@MainActor
struct PresetInstallerTests {
  private func suggestion(
    _ restrictions: Set<DietaryRestriction> = [], meals: Set<String> = []
  ) -> PresetSuggestion {
    PresetPlanner.suggest(
      FoodPreferences(restrictions: restrictions, favouriteMealIDs: meals))
  }

  @Test func presetCatalogRepeatsTheSeedFoodsExactly() {
    for seed in Seeder.foods {
      let preset = PresetCatalog.food(named: seed.name)
      #expect(preset != nil, "\(seed.name)")
      #expect(preset?.macros == seed.macros)
      #expect(preset?.basis == seed.basis)
      #expect(preset?.unitName == seed.unitName)
      #expect(preset?.gramsPerUnit == seed.gramsPerUnit)
      #expect(preset?.isLiquid == seed.isLiquid)
      #expect(preset?.isTopper == seed.isTopper)
      #expect(preset?.maxPortion == seed.maxPortion)
    }
  }

  @Test func installAddsMealsFoodsAndBatches() throws {
    let env = try CoreEnv()
    let plan = suggestion()
    let outcome = try PresetInstaller.install(plan, in: env.context)
    #expect(outcome.meals == plan.meals.count)
    #expect(outcome.batches == plan.batches.count)
    #expect(outcome.foods > 0)
    let meals = MealRepository(context: env.context).all()
    #expect(meals.count == 5 + plan.meals.count)
    // Starter meals keep their places; presets come after.
    #expect(
      meals.prefix(5).map(\.name) == ["Breakfast", "Lunch", "Snack", "Dinner", "Evening Snack"])
    #expect(RecipeRepository(context: env.context).all().count == plan.batches.count)
  }

  @Test func installedMealsMatchTheCatalogMacros() throws {
    let env = try CoreEnv()
    let plan = suggestion()
    try PresetInstaller.install(plan, in: env.context)
    let repository = MealRepository(context: env.context)
    for preset in plan.meals {
      let meal = try #require(repository.all().first { $0.name == preset.name })
      #expect(roughlyEqual(repository.macros(of: meal), preset.macros, tolerance: 1e-6))
    }
  }

  @Test func installedBatchesMatchTheCatalogResult() throws {
    let env = try CoreEnv()
    let plan = suggestion()
    try PresetInstaller.install(plan, in: env.context)
    for preset in plan.batches {
      let recipe = try #require(
        RecipeRepository(context: env.context).all().first { $0.name == preset.name })
      let food = try #require(recipe.resultFood)
      let expected = PresetCatalog.resultMacros(of: preset)
      #expect(roughlyEqual(food.macrosPerBasis, expected, tolerance: 1e-6))
      switch preset.yield {
      case .cookedFraction:
        #expect(food.basis == .per100g)
        #expect(recipe.cookedGrams == PresetCatalog.cookedGrams(of: preset))
      case .servings(let count):
        #expect(food.basis == .perUnit)
        #expect(recipe.servings == count)
      }
      #expect(Set(food.categories) == Set(PresetInstaller.categories(for: preset.traits)))
    }
  }

  @Test func installingTwiceAddsNothingTheSecondTime() throws {
    let env = try CoreEnv()
    let plan = suggestion()
    try PresetInstaller.install(plan, in: env.context)
    let meals = try env.count(Meal.self)
    let foods = try env.count(Food.self)
    let recipes = try env.count(BatchRecipe.self)
    let second = try PresetInstaller.install(plan, in: env.context)
    #expect(second == PresetInstaller.Outcome())
    #expect(try env.count(Meal.self) == meals)
    #expect(try env.count(Food.self) == foods)
    #expect(try env.count(BatchRecipe.self) == recipes)
  }

  @Test func existingFoodsAreReusedNotDuplicated() throws {
    let env = try CoreEnv()
    let oats = env.food("Oats (dry)")
    oats.kcal = 400  // The person's own edit must survive.
    try env.context.save()
    try PresetInstaller.install(suggestion(), in: env.context)
    let all = FoodRepository(context: env.context).all()
    #expect(all.filter { $0.name == "Oats (dry)" }.count == 1)
    #expect(env.food("Oats (dry)").kcal == 400)
  }

  @Test func aMealWithTheSameNameAsOneOfTheirsIsLeftAlone() throws {
    let env = try CoreEnv()
    let plan = suggestion()
    let name = try #require(plan.meals.first?.name)
    let own = try MealRepository(context: env.context).create(
      name: name.uppercased(), components: [(env.food("Banana"), 100)])
    let outcome = try PresetInstaller.install(plan, in: env.context)
    #expect(outcome.meals == plan.meals.count - 1)
    #expect(own.orderedComponents.count == 1)
  }

  @Test func restrictedInstallNeverAddsAForbiddenFood() throws {
    let env = try CoreEnv(seed: false)
    let plan = suggestion([.vegan, .glutenFree])
    try PresetInstaller.install(plan, in: env.context)
    let banned = DietaryRestriction.vegan.excludedTraits.union([.gluten]).map(\.rawValue)
    for meal in MealRepository(context: env.context).all() {
      for component in meal.orderedComponents {
        let categories = Set(component.food?.categories ?? [])
        #expect(categories.isDisjoint(with: banned), "\(meal.name): \(component.food?.name ?? "")")
      }
    }
    for recipe in RecipeRepository(context: env.context).all() {
      let categories = Set(recipe.resultFood?.categories ?? [])
      #expect(categories.isDisjoint(with: banned), "\(recipe.name)")
    }
  }

  @Test func presentReportsWhatThePersonAlreadyHas() throws {
    let env = try CoreEnv()
    #expect(PresetInstaller.present(in: env.context) == PresetInstaller.Present())
    let meal = try #require(PresetCatalog.meal(id: "bf-pb-banana-oats"))
    let batch = try #require(PresetCatalog.allBatches.first)
    try PresetInstaller.install(
      PresetSuggestion(meals: [meal], batches: [batch]), in: env.context)
    let present = PresetInstaller.present(in: env.context)
    #expect(present.mealIDs == [meal.id])
    #expect(present.batchIDs == [batch.id])
  }

  @Test func aRemovedPresetMealCanBeAddedAgain() throws {
    let env = try CoreEnv()
    let preset = try #require(PresetCatalog.meal(id: "bf-pb-banana-oats"))
    let one = PresetSuggestion(meals: [preset], batches: [])
    try PresetInstaller.install(one, in: env.context)
    let repository = MealRepository(context: env.context)
    try repository.remove(try #require(repository.all().first { $0.name == preset.name }))
    #expect(PresetInstaller.present(in: env.context).mealIDs.isEmpty)
    #expect(try PresetInstaller.install(one, in: env.context).meals == 1)
  }

  @Test func aFoodWithABatchNameCountsAsPresent() throws {
    let env = try CoreEnv()
    let batch = try #require(PresetCatalog.allBatches.first)
    try FoodRepository(context: env.context).create(
      name: batch.name.uppercased(), macros: Macros(kcal: 100, protein: 5, carbs: 10, fat: 4),
      basis: .per100g, unitName: "g")
    #expect(PresetInstaller.present(in: env.context).batchIDs == [batch.id])
    let outcome = try PresetInstaller.install(
      PresetSuggestion(meals: [], batches: [batch]), in: env.context)
    #expect(outcome.batches == 0)
  }

  @Test func tagSeedFoodsAddsDietCategoriesOnly() throws {
    let env = try CoreEnv()
    #expect(env.food("Egg").categories.isEmpty)
    try PresetInstaller.tagSeedFoods(in: env.context)
    #expect(env.food("Egg").categories == ["egg"])
    #expect(env.food("Bread slice").categories == ["gluten"])
    #expect(env.food("Milk (full fat)").categories == ["dairy"])
    #expect(env.food("Honey").categories == ["honey"])
    #expect(env.food("Rapeseed oil").categories.isEmpty)
    // A food the person made is never touched.
    let own = try FoodRepository(context: env.context).create(
      name: "Egg salad", macros: Macros(kcal: 200, protein: 10, carbs: 2, fat: 15),
      basis: .per100g, unitName: "g")
    try PresetInstaller.tagSeedFoods(in: env.context)
    #expect(own.categories.isEmpty)
  }
}

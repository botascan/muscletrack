import Foundation
import Testing

@testable import GainCore

@Suite("Preset planner")
struct PresetPlannerTests {
  private func suggestion(
    _ restrictions: Set<DietaryRestriction> = [],
    ingredients: Set<FavouriteIngredient> = [],
    meals: Set<String> = [],
    target: Double? = nil
  ) -> PresetSuggestion {
    PresetPlanner.suggest(
      FoodPreferences(
        restrictions: restrictions, favouriteIngredients: ingredients, favouriteMealIDs: meals),
      calorieTarget: target)
  }

  @Test func noAnswersGivesAFullBalancedStart() {
    let result = suggestion()
    let config = CoachConfig.default
    for slot in MealSlot.allCases {
      #expect(result.meals.filter { $0.slot == slot }.count == config.presetMealsPerSlot)
    }
    #expect(result.batches.count == config.presetBatchCount)
    #expect(Set(result.meals.map(\.id)).count == result.meals.count)
  }

  @Test func mealsComeInDayOrder() {
    let order = suggestion().meals.map { MealSlot.allCases.firstIndex(of: $0.slot) ?? 0 }
    #expect(order == order.sorted())
  }

  @Test func restrictionsAreHardRules() {
    let cases: [(DietaryRestriction, Set<FoodTrait>)] = DietaryRestriction.allCases.map {
      ($0, $0.excludedTraits)
    }
    for (restriction, traits) in cases {
      let result = suggestion([restriction])
      #expect(!result.meals.isEmpty, "\(restriction)")
      for meal in result.meals {
        #expect(meal.traits.isDisjoint(with: traits), "\(restriction): \(meal.id)")
      }
      for batch in result.batches {
        #expect(batch.traits.isDisjoint(with: traits), "\(restriction): \(batch.id)")
      }
    }
  }

  @Test func combinedRestrictionsAllApply() {
    let result = suggestion([.vegan, .glutenFree, .peanutFree, .soyFree])
    let banned = DietaryRestriction.vegan.excludedTraits.union([.gluten, .peanut, .soy])
    #expect(!result.meals.isEmpty)
    for meal in result.meals { #expect(meal.traits.isDisjoint(with: banned), "\(meal.id)") }
    for batch in result.batches { #expect(batch.traits.isDisjoint(with: banned), "\(batch.id)") }
  }

  @Test func aFavouriteMealIsOfferedWhenAllowed() {
    // A dinner outside the first three in the catalog.
    let id = "dn-tempeh-rice-bowl"
    #expect(!suggestion().meals.contains { $0.id == id })
    #expect(suggestion(meals: [id]).meals.contains { $0.id == id })
  }

  @Test func aFavouriteMealThatBreaksARestrictionIsDropped() {
    let result = suggestion([.fishFree], meals: ["dn-salmon-potatoes-broccoli"])
    #expect(!result.meals.contains { $0.id == "dn-salmon-potatoes-broccoli" })
  }

  @Test func favouriteIngredientsRaiseMealsThatUseThem() {
    let plain = suggestion().meals.filter { $0.ingredients.contains(.salmon) }.count
    let liked = suggestion(ingredients: [.salmon]).meals.filter {
      $0.ingredients.contains(.salmon)
    }.count
    #expect(liked > plain)
  }

  @Test func favouritesRespectTheOverallCap() {
    let everything = Set(PresetCatalog.allMeals.map(\.id))
    let result = suggestion(meals: everything)
    #expect(result.meals.count == CoachConfig.default.presetMaxMeals)
  }

  @Test func availableIngredientsFollowTheDiet() {
    let all = PresetPlanner.availableIngredients(excluding: [])
    #expect(all.contains(.chicken) && all.contains(.salmon) && all.contains(.beans))
    let vegan = PresetPlanner.availableIngredients(
      excluding: DietaryRestriction.vegan.excludedTraits)
    #expect(!vegan.contains(.chicken) && !vegan.contains(.eggs) && !vegan.contains(.cheese))
    #expect(vegan.contains(.beans) && vegan.contains(.rice) && vegan.contains(.tofu))
  }

  @Test func calorieTargetNudgesTowardsFittingMeals() {
    func average(_ target: Double?) -> Double {
      let dinners = suggestion(target: target).meals.filter { $0.slot == .dinner }
      return dinners.map { $0.macros.kcal }.reduce(0, +) / Double(dinners.count)
    }
    // A small daily target prefers smaller dinners than a big one.
    #expect(average(1800) < average(4500))
  }

  @Test func storedExclusionsBecomeTraits() {
    #expect(
      PresetPlanner.excludedTraits(fromCategories: ["dairy", "fruit", "treenut", "dairy"])
        == [.dairy, .treenut])
    #expect(PresetPlanner.excludedTraits(fromCategories: []).isEmpty)
  }

  @Test func resultIsDeterministic() {
    let prefs = FoodPreferences(
      restrictions: [.dairyFree], favouriteIngredients: [.chicken, .rice, .banana],
      favouriteMealIDs: ["bf-vegan-porridge"])
    #expect(
      PresetPlanner.suggest(prefs, calorieTarget: 3000)
        == PresetPlanner.suggest(prefs, calorieTarget: 3000))
  }
}

import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("MealRepository")
@MainActor
struct MealRepositoryTests {
  @Test func createAddsComponentsInOrderAfterExistingMeals() throws {
    let env = try CoreEnv()
    let repo = MealRepository(context: env.context)
    let meal = try repo.create(
      name: "  Shake ", components: [(env.food("Milk (full fat)"), 300), (env.food("Banana"), 118)])
    #expect(meal.name == "Shake")
    #expect(meal.sortOrder == 5)
    #expect(!meal.isStarter)
    #expect(meal.orderedComponents.map { $0.food!.name } == ["Milk (full fat)", "Banana"])
    #expect(meal.orderedComponents.map(\.quantity) == [300, 118])
    #expect(repo.all().map(\.name).last == "Shake")
    #expect(repo.meal(uuid: meal.uuid)?.persistentModelID == meal.persistentModelID)
  }

  @Test func createRejectsInvalidInput() throws {
    let env = try CoreEnv()
    let repo = MealRepository(context: env.context)
    #expect(throws: LibraryError.emptyName) {
      try repo.create(name: " ", components: [(env.food("Banana"), 100)])
    }
    for bad in [0.0, -1, .nan, .infinity] {
      #expect(throws: LibraryError.invalidQuantity) {
        try repo.create(name: "X", components: [(env.food("Banana"), bad)])
      }
    }
    #expect(repo.all().count == 5)
  }

  @Test func setComponentsReusesRecordsByPosition() throws {
    let env = try CoreEnv()
    let repo = MealRepository(context: env.context)
    let lunch = env.meal("Lunch")
    let ids = lunch.orderedComponents.map(\.uuid)
    try repo.setComponents(lunch, [(env.food("Potatoes (boiled)"), 300), (env.food("Egg"), 3)])
    #expect(lunch.orderedComponents.map(\.uuid) == Array(ids.prefix(2)))
    #expect(lunch.orderedComponents.map { $0.food!.name } == ["Potatoes (boiled)", "Egg"])
    #expect(try env.count(MealComponent.self) == 14 - 1)
    try repo.setComponents(
      lunch, [(env.food("Egg"), 1), (env.food("Honey"), 10), (env.food("Banana"), 50)])
    #expect(lunch.orderedComponents.count == 3)
    #expect(lunch.orderedComponents.prefix(2).map(\.uuid) == Array(ids.prefix(2)))
    #expect(throws: LibraryError.invalidQuantity) {
      try repo.setComponents(lunch, [(env.food("Egg"), 0)])
    }
  }

  @Test func removeKeepsLoggedHistory() throws {
    let env = try CoreEnv()
    let repo = MealRepository(context: env.context)
    let snack = env.meal("Snack")
    let entries = try env.service.logMeal(snack, on: CoreEnv.today)
    try repo.remove(snack)
    #expect(repo.all().count == 4)
    #expect(try env.count(MealComponent.self) == 12)
    #expect(entries.allSatisfy { $0.mealName == "Snack" })
    #expect(try env.count(LogEntry.self) == 2)
  }

  @Test func macrosUseTheMultiplier() throws {
    let env = try CoreEnv()
    let repo = MealRepository(context: env.context)
    let snack = env.meal("Snack")
    let one = repo.macros(of: snack)
    #expect(roughlyEqual(repo.macros(of: snack, multiplier: 2), one.scaled(by: 2), tolerance: 1e-9))
  }

  @Test func loggedMealIDsForADay() throws {
    let env = try CoreEnv()
    let repo = MealRepository(context: env.context)
    try env.service.logMeal(env.meal("Breakfast"), on: CoreEnv.today)
    try env.service.logMeal(env.meal("Dinner"), on: CoreEnv.today)
    try env.service.logMeal(env.meal("Lunch"), on: CoreEnv.today.adding(days: -1))
    try env.service.logFood(env.food("Banana"), quantity: 100, on: CoreEnv.today)
    #expect(
      repo.loggedMealIDs(on: CoreEnv.today) == [
        env.meal("Breakfast").uuid, env.meal("Dinner").uuid,
      ])
  }
}

@Suite("RecipeRepository")
@MainActor
struct RecipeRepositoryTests {
  @Test func cookedWeightMakesAPer100gFood() throws {
    let env = try CoreEnv()
    let repo = RecipeRepository(context: env.context)
    let recipe = try repo.save(
      name: "Chili",
      ingredients: [
        (env.food("Ground beef (10% fat, cooked)"), 500), (env.food("Rice (cooked)"), 600),
      ],
      cookedGrams: 1000, servings: nil)
    let food = try #require(recipe.resultFood)
    // (1085 + 780) kcal over 1000 g.
    #expect(food.basis == .per100g && food.unitName == "g" && food.origin == .recipe)
    #expect(roughlyEqual(food.kcal, 186.5) && roughlyEqual(food.protein, 14.62))
    #expect(food.name == "Chili")
    #expect(recipe.ingredients?.count == 2)
    #expect(repo.all().map(\.name) == ["Chili"])
  }

  @Test func servingsMakeAPerServingFood() throws {
    let env = try CoreEnv()
    let recipe = try RecipeRepository(context: env.context).save(
      name: "Overnight oats",
      ingredients: [(env.food("Oats (dry)"), 240), (env.food("Milk (full fat)"), 600)],
      cookedGrams: nil, servings: 3)
    let food = try #require(recipe.resultFood)
    #expect(food.basis == .perUnit && food.unitName == "serving")
    #expect(roughlyEqual(food.kcal, (900 + 384) / 3))
  }

  @Test func updatingKeepsTheFoodSoMealsKeepPointingAtIt() throws {
    let env = try CoreEnv()
    let repo = RecipeRepository(context: env.context)
    let beef = env.food("Ground beef (10% fat, cooked)")
    let recipe = try repo.save(
      name: "Mince", ingredients: [(beef, 1000)], cookedGrams: 1000, servings: nil)
    let food = try #require(recipe.resultFood)
    let meal = try MealRepository(context: env.context).create(
      name: "Bowl", components: [(food, 200)])
    let entry = try env.service.logFood(food, quantity: 200, on: CoreEnv.today)
    let updated = try repo.save(
      name: "Mince (lean)",
      ingredients: [(beef, 1000), (env.food("Frozen mixed vegetables"), 500)],
      cookedGrams: 1400, servings: nil, existing: recipe)
    #expect(updated.persistentModelID == recipe.persistentModelID)
    #expect(updated.resultFood?.persistentModelID == food.persistentModelID)
    #expect(food.name == "Mince (lean)")
    #expect(roughlyEqual(food.kcal, (2170 + 325) / 14))
    #expect(meal.orderedComponents.first?.food?.persistentModelID == food.persistentModelID)
    #expect(entry.kcal == 434 && entry.foodName == "Mince")
    #expect(try env.count(RecipeIngredient.self) == 2)
    #expect(try env.count(BatchRecipe.self) == 1)
  }

  @Test func changingTheBasisRetiresTheOldFood() throws {
    let env = try CoreEnv()
    let repo = RecipeRepository(context: env.context)
    let rice = env.food("Rice (cooked)")
    let recipe = try repo.save(
      name: "Rice batch", ingredients: [(rice, 1000)], cookedGrams: 1000, servings: nil)
    let old = try #require(recipe.resultFood)
    let meal = try MealRepository(context: env.context).create(
      name: "Rice bowl", components: [(old, 300)])
    try repo.save(
      name: "Rice batch", ingredients: [(rice, 1000)], cookedGrams: nil, servings: 4,
      existing: recipe)
    let new = try #require(recipe.resultFood)
    #expect(new.persistentModelID != old.persistentModelID)
    #expect(new.basis == .perUnit && old.archived && old.basis == .per100g)
    #expect(meal.orderedComponents.first?.food?.persistentModelID == old.persistentModelID)
  }

  @Test func rejectsInvalidRecipes() throws {
    let env = try CoreEnv()
    let repo = RecipeRepository(context: env.context)
    let rice = env.food("Rice (cooked)")
    #expect(throws: LibraryError.emptyName) {
      try repo.save(name: " ", ingredients: [(rice, 100)], cookedGrams: 100, servings: nil)
    }
    #expect(throws: LibraryError.noIngredients) {
      try repo.save(name: "X", ingredients: [], cookedGrams: 100, servings: nil)
    }
    #expect(throws: LibraryError.invalidQuantity) {
      try repo.save(name: "X", ingredients: [(rice, 0)], cookedGrams: 100, servings: nil)
    }
    let yields: [(Double?, Double?)] = [(nil, nil), (0, nil), (.nan, 2), (nil, 0), (nil, -1)]
    for (grams, servings) in yields {
      #expect(throws: LibraryError.invalidYield) {
        try repo.save(name: "X", ingredients: [(rice, 100)], cookedGrams: grams, servings: servings)
      }
    }
    #expect(throws: LibraryError.duplicateName) {
      try repo.save(name: "honey", ingredients: [(rice, 100)], cookedGrams: 100, servings: nil)
    }
    #expect(try env.count(BatchRecipe.self) == 0)
    #expect(try env.count(Food.self) == 16)
  }
}

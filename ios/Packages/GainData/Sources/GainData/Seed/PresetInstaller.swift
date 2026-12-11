import Foundation
import GainCore
import SwiftData

/// Adds meals and batch recipes from the preset library to the person's own library, after the
/// food questionnaire (F01) or from the Food tab (F06). Everything it adds is an ordinary food, meal or recipe that can be
/// edited or deleted like one the person made.
///
/// Safe to run twice: a meal or recipe whose name already exists is skipped, and a food that
/// already exists (by name) is reused, so nothing is duplicated and nothing is overwritten.
@MainActor
public enum PresetInstaller {
  /// What `install` added.
  public struct Outcome: Sendable, Hashable {
    public var meals = 0
    public var batches = 0
    public var foods = 0
  }

  /// The presets the person already has, by id: `install` would add nothing for them.
  public struct Present: Sendable, Hashable {
    public var mealIDs: Set<String> = []
    public var batchIDs: Set<String> = []
  }

  /// Matches by name, as `install` does. A batch also counts when a food already has its name,
  /// because saving the recipe would be refused.
  public static func present(in context: ModelContext) -> Present {
    let meals = MealRepository(context: context).all(includeArchived: true).map(\.name)
    let recipes = RecipeRepository(context: context).all().map(\.name)
    let foods = FoodRepository(context: context).all().map(\.name)
    func has(_ name: String, in names: [String]) -> Bool {
      names.contains { LibraryValidation.sameName($0, name) }
    }
    return Present(
      mealIDs: Set(PresetCatalog.allMeals.filter { has($0.name, in: meals) }.map(\.id)),
      batchIDs: Set(
        PresetCatalog.allBatches
          .filter { has($0.name, in: recipes) || has($0.name, in: foods) }.map(\.id)))
  }

  @discardableResult
  public static func install(_ suggestion: PresetSuggestion, in context: ModelContext) throws
    -> Outcome
  {
    var outcome = Outcome()
    let foodRepository = FoodRepository(context: context)
    var byName: [String: Food] = [:]
    for food in foodRepository.all() where byName[food.name] == nil { byName[food.name] = food }
    let existingMeals = MealRepository(context: context).all(includeArchived: true)

    // Foods first, so a failure later never leaves a meal pointing at nothing.
    let meals = suggestion.meals.filter { meal in
      !existingMeals.contains { LibraryValidation.sameName($0.name, meal.name) }
    }
    let needed = Set(
      meals.flatMap(\.components).map(\.food)
        + suggestion.batches.flatMap(\.components).map(\.food))
    let missing = PresetCatalog.allFoods.filter {
      needed.contains($0.name) && byName[$0.name] == nil
    }
    if !missing.isEmpty {
      try DataWrite.perform(context) {
        for preset in missing {
          let food = makeFood(preset)
          context.insert(food)
          byName[preset.name] = food
        }
      }
      outcome.foods = missing.count
    }

    if !meals.isEmpty {
      let firstOrder = (existingMeals.map(\.sortOrder).max() ?? -1) + 1
      try DataWrite.perform(context) {
        for (offset, preset) in meals.enumerated() {
          let meal = Meal(name: preset.name, sortOrder: firstOrder + offset)
          context.insert(meal)
          for (index, part) in preset.components.enumerated() {
            guard let food = byName[part.food] else { continue }
            let component = MealComponent(food: food, quantity: part.quantity, sortOrder: index)
            context.insert(component)
            component.meal = meal
          }
        }
      }
      outcome.meals = meals.count
    }

    let recipes = RecipeRepository(context: context)
    let existingRecipeNames = Set(recipes.all().map { $0.name.lowercased() })
    for preset in suggestion.batches where !existingRecipeNames.contains(preset.name.lowercased()) {
      let ingredients: [(Food, Double)] = preset.components.compactMap { part in
        byName[part.food].map { ($0, part.quantity) }
      }
      guard ingredients.count == preset.components.count else { continue }
      var cookedGrams: Double?
      var servings: Double?
      switch preset.yield {
      case .cookedFraction: cookedGrams = PresetCatalog.cookedGrams(of: preset)
      case .servings(let count): servings = count
      }
      do {
        let recipe = try recipes.save(
          name: preset.name, ingredients: ingredients, cookedGrams: cookedGrams,
          servings: servings)
        try DataWrite.perform(context) {
          recipe.resultFood?.categories = categories(for: preset.traits)
        }
        outcome.batches += 1
      } catch LibraryError.duplicateName {
        continue  // A food with that name exists already: leave it alone.
      }
    }
    return outcome
  }

  /// Gives the starter foods the diet categories the preset library knows for them (an egg is
  /// "egg", bread is "gluten"), so "never suggest" works for them too. Only adds categories,
  /// and only to foods the app seeded.
  public static func tagSeedFoods(in context: ModelContext) throws {
    let foods = FoodRepository(context: context).all(includeArchived: true)
    try DataWrite.perform(context) {
      for food in foods where food.origin == .seed {
        guard let preset = PresetCatalog.food(named: food.name) else { continue }
        let merged = Set(food.categories).union(categories(for: preset.traits))
        if merged != Set(food.categories) { food.categories = merged.sorted() }
      }
    }
  }

  /// The category strings stored for a set of traits.
  public static func categories(for traits: Set<FoodTrait>) -> [String] {
    traits.map(\.rawValue).sorted()
  }

  // MARK: Private

  private static func makeFood(_ preset: PresetFood) -> Food {
    let food = Food(
      name: preset.name, kcal: preset.macros.kcal, protein: preset.macros.protein,
      carbs: preset.macros.carbs, fat: preset.macros.fat, basis: preset.basis,
      unitName: preset.unitName, origin: .seed)
    food.gramsPerUnit = preset.gramsPerUnit
    food.isLiquid = preset.isLiquid
    food.isTopper = preset.isTopper
    food.maxPortion = preset.maxPortion
    food.categories = categories(for: preset.traits)
    return food
  }
}

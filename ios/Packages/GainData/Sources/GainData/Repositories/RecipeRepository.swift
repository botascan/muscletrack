import Foundation
import GainCore
import SwiftData

/// Batch-cook recipes (F07): ingredients and a cooked weight (or serving count) produce a
/// per-100 g (or per-serving) food.
@MainActor
public struct RecipeRepository {
  /// Unit name of a per-serving recipe food.
  public static let servingUnitName = "serving"

  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  /// Creates or updates a recipe and its result food. With `cookedGrams` the food is per 100 g;
  /// otherwise `servings` makes it per serving. The result food is updated in place, so meals
  /// keep pointing at it; past log entries keep their snapshots.
  @discardableResult
  public func save(
    name: String, ingredients: [(Food, Double)], cookedGrams: Double?, servings: Double?,
    existing: BatchRecipe? = nil
  ) throws -> BatchRecipe {
    let clean = LibraryValidation.trimmed(name)
    guard !clean.isEmpty else { throw LibraryError.emptyName }
    guard !ingredients.isEmpty else { throw LibraryError.noIngredients }
    guard ingredients.allSatisfy({ LibraryValidation.isValidQuantity($0.1) }) else {
      throw LibraryError.invalidQuantity
    }
    let parts = try ingredients.map { food, quantity in
      do {
        return try Nutrition.macros(
          perBasis: food.macrosPerBasis, basis: food.basis, quantity: quantity)
      } catch {
        throw LibraryError.invalidMacros
      }
    }
    let total = RecipeMath.total(parts)
    let perBasis: Macros
    let basis: FoodBasis
    let unitName: String
    if let cookedGrams {
      guard LibraryValidation.isValidQuantity(cookedGrams) else { throw LibraryError.invalidYield }
      perBasis = RecipeMath.perHundredGrams(total: total, cookedGrams: cookedGrams)
      basis = .per100g
      unitName = "g"
    } else if let servings, LibraryValidation.isValidQuantity(servings) {
      perBasis = RecipeMath.perServing(total: total, servings: servings)
      basis = .perUnit
      unitName = Self.servingUnitName
    } else {
      throw LibraryError.invalidYield
    }
    if nameIsTaken(clean, except: existing?.resultFood) { throw LibraryError.duplicateName }

    let recipe = existing ?? BatchRecipe(name: clean)
    let now = Date()
    try DataWrite.perform(context) {
      if existing == nil { context.insert(recipe) }
      recipe.name = clean
      recipe.cookedGrams = cookedGrams
      recipe.servings = cookedGrams == nil ? servings : nil
      recipe.updatedAt = now
      for old in recipe.ingredients ?? [] { context.delete(old) }
      for (index, item) in ingredients.enumerated() {
        let ingredient = RecipeIngredient(food: item.0, quantity: item.1, sortOrder: index)
        context.insert(ingredient)
        ingredient.recipe = recipe
      }
      let food: Food
      if let result = recipe.resultFood, result.basis == basis {
        food = result
      } else {
        // A new basis would turn meal quantities in grams into servings (or back), so the old
        // food is retired instead: archived if something uses it, else deleted.
        if let old = recipe.resultFood {
          let used = !(old.mealComponents ?? []).isEmpty || !(old.recipeIngredients ?? []).isEmpty
          if used { old.archived = true } else { context.delete(old) }
        }
        food = Food(
          name: clean, kcal: 0, protein: 0, carbs: 0, fat: 0, basis: basis, unitName: unitName,
          origin: .recipe)
        context.insert(food)
        recipe.resultFood = food
      }
      food.name = clean
      food.kcal = perBasis.kcal
      food.protein = perBasis.protein
      food.carbs = perBasis.carbs
      food.fat = perBasis.fat
      food.basis = basis
      food.unitName = unitName
      food.gramsPerUnit = nil
      food.origin = .recipe
      food.archived = false
    }
    return recipe
  }

  /// Recipes by name.
  public func all() -> [BatchRecipe] {
    let recipes = (try? context.fetch(FetchDescriptor<BatchRecipe>())) ?? []
    return recipes.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  private func nameIsTaken(_ name: String, except own: Food?) -> Bool {
    let foods =
      (try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate { !$0.archived })))
      ?? []
    return foods.contains { food in
      food.persistentModelID != own?.persistentModelID
        && LibraryValidation.sameName(food.name, name)
    }
  }
}

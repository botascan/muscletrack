import Foundation
import GainCore
import SwiftData

/// The prototype's 16 foods and 5 meals (`muscletrack/seed.py`), with exactly its names,
/// macros and units. Prices are left empty: the prototype's are an Austrian reference, not
/// universal (04 "Seed").
public enum Seeder {
  public static let foods: [SeedFood] = [
    grams("Oats (dry)", 375, 13, 60, 7, maxPortion: 100),
    grams("Milk (full fat)", 64, 3.3, 4.8, 3.6, liquid: true, maxPortion: 500, dairy: true),
    grams("Banana", 89, 1.1, 23, 0.3, maxPortion: 240),
    grams("Peanut butter", 588, 25, 20, 50, topper: true, maxPortion: 32),
    grams("Rice (cooked)", 130, 2.7, 28, 0.3, maxPortion: 250),
    grams("Ground beef (10% fat, cooked)", 217, 26, 0, 12, maxPortion: 200),
    grams("Ground turkey (cooked)", 203, 27.4, 0, 10.4, maxPortion: 200),
    grams("Quark (low fat)", 67, 12, 4, 0.3, maxPortion: 250, dairy: true),
    units("Egg", 78, 6.5, 0.5, 5.5, unit: "egg", gramsPerUnit: 50, maxPortion: 3),
    grams("Potatoes (boiled)", 87, 1.9, 20, 0.1, maxPortion: 300),
    grams("Canned tuna (in water, drained)", 116, 26, 0, 1, maxPortion: 150),
    units("Bread slice", 80, 3, 14, 1, unit: "slice", gramsPerUnit: 35, maxPortion: 3),
    grams("Cheese (Gouda)", 356, 25, 2, 28, topper: true, maxPortion: 40, dairy: true),
    grams("Honey", 304, 0.3, 82, 0, topper: true, maxPortion: 30),
    grams("Frozen mixed vegetables", 65, 2.6, 11, 0.5, maxPortion: 200),
    units(
      "Rapeseed oil", 124, 0, 0, 14, unit: "tbsp", gramsPerUnit: 14, topper: true, maxPortion: 2),
  ]

  /// Starter meals in display order. Quantities are grams for per-100 g foods and counts for
  /// unit foods, as in the prototype.
  public static let meals: [(name: String, components: [(food: String, quantity: Double)])] = [
    (
      "Breakfast",
      [("Oats (dry)", 80), ("Milk (full fat)", 500), ("Banana", 118), ("Peanut butter", 16)]
    ),
    (
      "Lunch",
      [("Rice (cooked)", 150), ("Ground beef (10% fat, cooked)", 150), ("Rapeseed oil", 1)]
    ),
    ("Snack", [("Quark (low fat)", 250), ("Honey", 21)]),
    (
      "Dinner",
      [("Potatoes (boiled)", 250), ("Egg", 2), ("Canned tuna (in water, drained)", 120)]
    ),
    ("Evening Snack", [("Bread slice", 2), ("Cheese (Gouda)", 50)]),
  ]

  /// Adds the 16 seed foods when the store has no foods at all. Returns whether it seeded.
  @MainActor
  @discardableResult
  public static func seedIfEmpty(_ context: ModelContext) throws -> Bool {
    guard try context.fetchCount(FetchDescriptor<Food>()) == 0 else { return false }
    try DataWrite.perform(context) {
      for seed in foods { context.insert(makeFood(seed)) }
    }
    return true
  }

  /// Adds the five starter meals (onboarding offers them). A meal whose name already exists is
  /// skipped, so this is safe to call twice. Missing seed foods are added first.
  @MainActor
  public static func addStarterMeals(_ context: ModelContext) throws {
    let existingMeals = try context.fetch(FetchDescriptor<Meal>())
    let missing = meals.filter { seedMeal in
      !existingMeals.contains { LibraryValidation.sameName($0.name, seedMeal.name) }
    }
    guard !missing.isEmpty else { return }
    let activeFoods = try context.fetch(
      FetchDescriptor<Food>(predicate: #Predicate { !$0.archived }))
    var foodsByName = Dictionary(activeFoods.map { ($0.name, $0) }) { first, _ in first }
    let firstOrder = (existingMeals.map(\.sortOrder).max() ?? -1) + 1
    try DataWrite.perform(context) {
      for (offset, seedMeal) in missing.enumerated() {
        let meal = Meal(name: seedMeal.name, sortOrder: firstOrder + offset)
        meal.isStarter = true
        context.insert(meal)
        for (index, part) in seedMeal.components.enumerated() {
          let food = foodsByName[part.food] ?? foods.first { $0.name == part.food }.map(makeFood)
          guard let food else { continue }
          if foodsByName[part.food] == nil {
            context.insert(food)
            foodsByName[part.food] = food
          }
          let component = MealComponent(food: food, quantity: part.quantity, sortOrder: index)
          context.insert(component)
          component.meal = meal
        }
      }
    }
  }

  // MARK: Private

  private static func makeFood(_ seed: SeedFood) -> Food {
    let food = Food(
      name: seed.name, kcal: seed.macros.kcal, protein: seed.macros.protein,
      carbs: seed.macros.carbs, fat: seed.macros.fat, basis: seed.basis,
      unitName: seed.unitName, origin: .seed)
    food.gramsPerUnit = seed.gramsPerUnit
    food.isLiquid = seed.isLiquid
    food.isTopper = seed.isTopper
    food.maxPortion = seed.maxPortion
    food.categories = seed.categories
    return food
  }

  private static func grams(
    _ name: String, _ kcal: Double, _ protein: Double, _ carbs: Double, _ fat: Double,
    liquid: Bool = false, topper: Bool = false, maxPortion: Double, dairy: Bool = false
  ) -> SeedFood {
    SeedFood(
      name: name, macros: Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat),
      basis: .per100g, unitName: "g", isLiquid: liquid, isTopper: topper,
      maxPortion: maxPortion, categories: dairy ? ["dairy"] : [])
  }

  private static func units(
    _ name: String, _ kcal: Double, _ protein: Double, _ carbs: Double, _ fat: Double,
    unit: String, gramsPerUnit: Double, topper: Bool = false, maxPortion: Double
  ) -> SeedFood {
    SeedFood(
      name: name, macros: Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat),
      basis: .perUnit, unitName: unit, gramsPerUnit: gramsPerUnit, isTopper: topper,
      maxPortion: maxPortion)
  }
}

import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("Seeder")
@MainActor
struct SeederTests {
  private func rounded(_ value: Double) -> Double {
    (value * 100).rounded() / 100
  }

  private func rounded(_ m: Macros) -> [Double] {
    [rounded(m.kcal), rounded(m.protein), rounded(m.carbs), rounded(m.fat)]
  }

  /// The prototype's SEED_FOODS, verbatim: (name, kcal, protein, carbs, fat, basis, unit).
  let prototype: [(String, Double, Double, Double, Double, String, String)] = [
    ("Oats (dry)", 375, 13, 60, 7, "100g", "g"),
    ("Milk (full fat)", 64, 3.3, 4.8, 3.6, "100g", "g"),
    ("Banana", 89, 1.1, 23, 0.3, "100g", "g"),
    ("Peanut butter", 588, 25, 20, 50, "100g", "g"),
    ("Rice (cooked)", 130, 2.7, 28, 0.3, "100g", "g"),
    ("Ground beef (10% fat, cooked)", 217, 26, 0, 12, "100g", "g"),
    ("Ground turkey (cooked)", 203, 27.4, 0, 10.4, "100g", "g"),
    ("Quark (low fat)", 67, 12, 4, 0.3, "100g", "g"),
    ("Egg", 78, 6.5, 0.5, 5.5, "unit", "egg"),
    ("Potatoes (boiled)", 87, 1.9, 20, 0.1, "100g", "g"),
    ("Canned tuna (in water, drained)", 116, 26, 0, 1, "100g", "g"),
    ("Bread slice", 80, 3, 14, 1, "unit", "slice"),
    ("Cheese (Gouda)", 356, 25, 2, 28, "100g", "g"),
    ("Honey", 304, 0.3, 82, 0, "100g", "g"),
    ("Frozen mixed vegetables", 65, 2.6, 11, 0.5, "100g", "g"),
    ("Rapeseed oil", 124, 0, 0, 14, "unit", "tbsp"),
  ]

  @Test func seedFoodsMatchThePrototypeExactly() {
    #expect(Seeder.foods.count == 16)
    for (seed, row) in zip(Seeder.foods, prototype) {
      #expect(seed.name == row.0)
      #expect(seed.macros == Macros(kcal: row.1, protein: row.2, carbs: row.3, fat: row.4))
      #expect(seed.basis == FoodBasis(cliValue: row.5))
      #expect(seed.unitName == row.6)
      #expect(seed.maxPortion.map { $0 > 0 } == true)
    }
  }

  @Test func seedFoodsCarryCoachFields() {
    let byName = Dictionary(uniqueKeysWithValues: Seeder.foods.map { ($0.name, $0) })
    #expect(Seeder.foods.filter(\.isLiquid).map(\.name) == ["Milk (full fat)"])
    #expect(
      Set(Seeder.foods.filter(\.isTopper).map(\.name)) == [
        "Peanut butter", "Honey", "Cheese (Gouda)", "Rapeseed oil",
      ])
    #expect(byName["Egg"]?.gramsPerUnit == 50)
    #expect(byName["Bread slice"]?.gramsPerUnit == 35)
    #expect(byName["Rapeseed oil"]?.gramsPerUnit == 14)
    #expect(Seeder.foods.filter { $0.basis == .per100g }.allSatisfy { $0.gramsPerUnit == nil })
    #expect(
      Set(Seeder.foods.filter { $0.categories == ["dairy"] }.map(\.name)) == [
        "Milk (full fat)", "Quark (low fat)", "Cheese (Gouda)",
      ])
    #expect(Seeder.foods.filter { !$0.categories.isEmpty }.count == 3)
  }

  @Test func seedIfEmptyInsertsTheFoodsOnce() throws {
    let env = try CoreEnv(seed: false)
    #expect(try Seeder.seedIfEmpty(env.context))
    #expect(try !Seeder.seedIfEmpty(env.context))
    let foods = try env.context.fetch(FetchDescriptor<Food>())
    #expect(foods.count == 16)
    #expect(foods.allSatisfy { $0.origin == .seed && $0.price == nil && $0.priceQuantity == nil })
    let milk = try #require(foods.first { $0.name == "Milk (full fat)" })
    #expect(milk.isLiquid && milk.categories == ["dairy"] && milk.maxPortion == 500)
    #expect(try env.count(Meal.self) == 0)
  }

  @Test func seedIfEmptyLeavesAnExistingLibraryAlone() throws {
    let env = try CoreEnv(seed: false)
    try FoodRepository(context: env.context).create(
      name: "Mine", macros: .zero, basis: .per100g, unitName: "g")
    #expect(try !Seeder.seedIfEmpty(env.context))
    #expect(try env.count(Food.self) == 1)
  }

  @Test func starterMealsAreAddedOnceInOrder() throws {
    let env = try CoreEnv(seed: false)
    try Seeder.seedIfEmpty(env.context)
    try Seeder.addStarterMeals(env.context)
    try Seeder.addStarterMeals(env.context)
    let meals = MealRepository(context: env.context).all()
    #expect(meals.map(\.name) == ["Breakfast", "Lunch", "Snack", "Dinner", "Evening Snack"])
    #expect(meals.map(\.sortOrder) == [0, 1, 2, 3, 4])
    #expect(meals.allSatisfy { $0.isStarter })
    #expect(try env.count(MealComponent.self) == 14)
    #expect(try env.count(Food.self) == 16)
    #expect(
      meals[2].orderedComponents.map { "\($0.food!.name) \($0.quantity)" } == [
        "Quark (low fat) 250.0", "Honey 21.0",
      ])
  }

  @Test func starterMealsAddMissingSeedFoodsAndSkipExistingNames() throws {
    let env = try CoreEnv(seed: false)
    try MealRepository(context: env.context).create(name: "lunch", components: [])
    try Seeder.addStarterMeals(env.context)
    let names = MealRepository(context: env.context).all().map(\.name)
    #expect(names == ["lunch", "Breakfast", "Snack", "Dinner", "Evening Snack"])
    // Lunch's foods were not needed; the other meals' 11 foods were added.
    #expect(try env.count(Food.self) == 11)
    #expect(try !Seeder.seedIfEmpty(env.context))
  }

  /// 02 §1 parity table, from the seeded store.
  @Test func seedMealMacrosMatchTheParityTable() throws {
    let env = try CoreEnv()
    let repo = MealRepository(context: env.context)
    let expected: [String: [Double]] = [
      "Breakfast": [819.10, 32.20, 102.34, 31.95],
      "Lunch": [644.50, 43.05, 42.00, 32.45],
      "Snack": [231.34, 30.06, 27.22, 0.75],
      "Dinner": [512.70, 48.95, 51.00, 12.45],
      "Evening Snack": [338.00, 18.50, 29.00, 16.00],
    ]
    var all = Macros.zero
    for meal in repo.all() {
      let macros = repo.macros(of: meal)
      #expect(rounded(macros) == expected[meal.name], "\(meal.name)")
      all += macros
    }
    #expect(rounded(all) == [2545.64, 172.76, 251.56, 93.60])
  }

  /// The same numbers through the log: logging all five meals snapshots the same totals.
  @Test func loggingAllFiveSeedMealsGivesTheParityTotal() throws {
    let env = try CoreEnv()
    for meal in MealRepository(context: env.context).all() {
      try env.service.logMeal(meal, on: CoreEnv.today)
    }
    let totals = JournalRepository(context: env.context).totals(on: CoreEnv.today)
    #expect(rounded(totals) == [2545.64, 172.76, 251.56, 93.60])
    #expect(env.entries().count == 14)
  }
}

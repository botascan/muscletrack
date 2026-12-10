import Foundation
import Testing

@testable import GainCore

/// 02 §1: reference values computed from the Python prototype (`muscletrack/models.py`).
///
/// The seed foods and meals below are copied literally from `muscletrack/seed.py`
/// (`SEED_FOODS`, `SEED_MEALS`). They are fixture data, so the test does not depend on how
/// `GainData` seeds its library.
@Suite("Parity with the prototype (02 §1)")
struct ParityTests {
  private struct SeedFood {
    let name: String
    let macros: Macros
    let basis: FoodBasis
  }

  // (name, kcal, protein, carbs, fat, basis) from seed.py `SEED_FOODS`.
  private static let foods: [String: SeedFood] = {
    let rows: [(String, Double, Double, Double, Double, String)] = [
      ("Oats (dry)", 375, 13, 60, 7, "100g"),
      ("Milk (full fat)", 64, 3.3, 4.8, 3.6, "100g"),
      ("Banana", 89, 1.1, 23, 0.3, "100g"),
      ("Peanut butter", 588, 25, 20, 50, "100g"),
      ("Rice (cooked)", 130, 2.7, 28, 0.3, "100g"),
      ("Ground beef (10% fat, cooked)", 217, 26, 0, 12, "100g"),
      ("Ground turkey (cooked)", 203, 27.4, 0, 10.4, "100g"),
      ("Quark (low fat)", 67, 12, 4, 0.3, "100g"),
      ("Egg", 78, 6.5, 0.5, 5.5, "unit"),
      ("Potatoes (boiled)", 87, 1.9, 20, 0.1, "100g"),
      ("Canned tuna (in water, drained)", 116, 26, 0, 1, "100g"),
      ("Bread slice", 80, 3, 14, 1, "unit"),
      ("Cheese (Gouda)", 356, 25, 2, 28, "100g"),
      ("Honey", 304, 0.3, 82, 0, "100g"),
      ("Frozen mixed vegetables", 65, 2.6, 11, 0.5, "100g"),
      ("Rapeseed oil", 124, 0, 0, 14, "unit"),
    ]
    var byName: [String: SeedFood] = [:]
    for (name, kcal, protein, carbs, fat, basis) in rows {
      byName[name] = SeedFood(
        name: name,
        macros: Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat),
        basis: FoodBasis(cliValue: basis)!)
    }
    return byName
  }()

  // seed.py `SEED_MEALS`: (food name, quantity in grams or units).
  private static let meals: [String: [(String, Double)]] = [
    "breakfast": [
      ("Oats (dry)", 80), ("Milk (full fat)", 500), ("Banana", 118), ("Peanut butter", 16),
    ],
    "lunch": [("Rice (cooked)", 150), ("Ground beef (10% fat, cooked)", 150), ("Rapeseed oil", 1)],
    "snack": [("Quark (low fat)", 250), ("Honey", 21)],
    "dinner": [
      ("Potatoes (boiled)", 250), ("Egg", 2), ("Canned tuna (in water, drained)", 120),
    ],
    "evening_snack": [("Bread slice", 2), ("Cheese (Gouda)", 50)],
  ]

  private static func mealMacros(_ name: String) throws -> Macros {
    var total = Macros.zero
    for (foodName, quantity) in meals[name]! {
      let food = foods[foodName]!
      total += try Nutrition.macros(perBasis: food.macros, basis: food.basis, quantity: quantity)
    }
    return total
  }

  /// Formats like the prototype's 2-decimal display, so the comparison is at 2 decimal places.
  private static func twoDecimals(_ m: Macros) -> [String] {
    [m.kcal, m.protein, m.carbs, m.fat].map { String(format: "%.2f", $0) }
  }

  @Test func carbsTargetAt3200Calories155Protein95Fat() {
    // (3200 - 155*4 - 95*9) / 4 = (3200 - 620 - 855) / 4 = 1725 / 4 = 431.25
    #expect(Nutrition.carbsTarget(calories: 3200, protein: 155, fat: 95) == 431.25)
    #expect(TargetValues.prototypeDefaults.carbs == 431.25)
  }

  @Test(arguments: [
    ("breakfast", ["819.10", "32.20", "102.34", "31.95"]),
    ("lunch", ["644.50", "43.05", "42.00", "32.45"]),
    ("snack", ["231.34", "30.06", "27.22", "0.75"]),
    ("dinner", ["512.70", "48.95", "51.00", "12.45"]),
    ("evening_snack", ["338.00", "18.50", "29.00", "16.00"]),
  ])
  func seedMealMacros(meal: String, expected: [String]) throws {
    #expect(Self.twoDecimals(try Self.mealMacros(meal)) == expected)
  }

  @Test func allFiveSeedMealsTogether() throws {
    let names = ["breakfast", "lunch", "snack", "dinner", "evening_snack"]
    let total = try names.map(Self.mealMacros).sum()
    #expect(Self.twoDecimals(total) == ["2545.64", "172.76", "251.56", "93.60"])
  }

  @Test func slopeOfThreeWeighIns() {
    let xs: [Double] = [0, 7, 13]
    let ys = [70.0, 70.35, 70.65]
    #expect(String(format: "%.4f", WeightMath.slope(xs: xs, ys: ys) * 7) == "0.3500")
    let points = zip(xs, ys).map { WeightPoint(day: Self.origin.adding(days: Int($0)), kg: $1) }
    #expect(String(format: "%.4f", WeightMath.weeklyRate(points)) == "0.3500")
  }

  @Test func slopeOfSixWeighIns() {
    let xs: [Double] = [0, 2, 4, 7, 9, 13]
    let ys = [70, 70.1, 69.9, 70.2, 70.2, 70.4]
    #expect(String(format: "%.4f", WeightMath.slope(xs: xs, ys: ys) * 7) == "0.2154")
    let points = zip(xs, ys).map { WeightPoint(day: Self.origin.adding(days: Int($0)), kg: $1) }
    #expect(String(format: "%.4f", WeightMath.weeklyRate(points)) == "0.2154")
  }

  @Test(arguments: [
    (3100.0, RangeStatus.inRange), (3400, .inRange),
    (3070, .close), (3430, .close),
    (3069, .below), (3431, .above),
  ])
  func rangeStatusFor3100To3400(value: Double, expected: RangeStatus) {
    #expect(Nutrition.rangeStatus(value: value, low: 3100, high: 3400) == expected)
  }

  private static let origin = DayKey("2026-11-01")!
}

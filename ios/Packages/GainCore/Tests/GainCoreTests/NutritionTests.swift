import Foundation
import Testing

@testable import GainCore

@Suite("Rounding")
struct RoundingTests {
  @Test(arguments: [
    (2974.99, 2950.0), (2975, 3000), (2975.01, 3000), (2999, 3000), (3000, 3000),
    (3024.99, 3000), (3025, 3050), (25, 50), (24.99, 0), (0, 0),
  ])
  func halfUpToFifty(value: Double, expected: Double) {
    #expect(Rounding.halfUp(value, toNearest: 50) == expected)
  }

  @Test func halfUpGoesTowardPositiveInfinityForNegatives() {
    #expect(Rounding.halfUp(-25, toNearest: 50) == 0)
    #expect(Rounding.halfUp(-25.01, toNearest: 50) == -50)
    #expect(Rounding.halfUp(-2.5, toNearest: 1) == -2)
  }

  @Test func halfUpToWholeGrams() {
    #expect(Rounding.halfUp(125.5, toNearest: 1) == 126)
    #expect(Rounding.halfUp(125.49, toNearest: 1) == 125)
    #expect(Rounding.halfUp(126, toNearest: 1) == 126)
  }

  @Test func halfUpAbsorbsBinaryNoiseAtTheHalfwayPoint() {
    // 2750 * 1.1 is 3025.0000000000005 in binary; 0.7 - 0.2 is 0.49999999999999994.
    #expect(Rounding.halfUp(2750 * 1.1, toNearest: 50) == 3050)
    #expect(Rounding.halfUp(3025 - 1e-12, toNearest: 50) == 3050)
    #expect(Rounding.halfUp(0.7 - 0.2, toNearest: 1) == 1)
    // Clearly below the halfway point still rounds down.
    #expect(Rounding.halfUp(3025 - 1e-6, toNearest: 50) == 3000)
  }

  @Test func nonPositiveOrNonFiniteStepLeavesValueUnchanged() {
    #expect(Rounding.halfUp(1234.5, toNearest: 0) == 1234.5)
    #expect(Rounding.halfUp(1234.5, toNearest: -50) == 1234.5)
    #expect(Rounding.halfUp(1234.5, toNearest: .infinity) == 1234.5)
    #expect(Rounding.halfUp(.infinity, toNearest: 50) == .infinity)
  }
}

@Suite("Nutrition")
struct NutritionTests {
  @Test func scaleFactorPer100gIsGramsOverHundred() throws {
    #expect(try Nutrition.scaleFactor(basis: .per100g, quantity: 250) == 2.5)
    #expect(try Nutrition.scaleFactor(basis: .per100g, quantity: 0) == 0)
  }

  @Test func scaleFactorPerUnitIsTheCount() throws {
    #expect(try Nutrition.scaleFactor(basis: .perUnit, quantity: 2) == 2)
    #expect(try Nutrition.scaleFactor(basis: .perUnit, quantity: 0.5) == 0.5)
  }

  @Test func negativeQuantityThrows() {
    #expect(throws: Nutrition.Error.negativeQuantity) {
      try Nutrition.scaleFactor(basis: .per100g, quantity: -0.01)
    }
    #expect(throws: Nutrition.Error.negativeQuantity) {
      try Nutrition.macros(
        perBasis: Macros(kcal: 1, protein: 1, carbs: 1, fat: 1), basis: .perUnit, quantity: -1)
    }
  }

  @Test(arguments: [Double.nan, .infinity, -.infinity])
  func nonFiniteQuantityThrows(_ quantity: Double) {
    #expect(throws: Nutrition.Error.nonFinite) {
      try Nutrition.scaleFactor(basis: .per100g, quantity: quantity)
    }
  }

  @Test func nonFiniteMacrosThrow() {
    let bad = Macros(kcal: .nan, protein: 1, carbs: 1, fat: 1)
    #expect(throws: Nutrition.Error.nonFinite) {
      try Nutrition.macros(perBasis: bad, basis: .per100g, quantity: 100)
    }
  }

  @Test func macrosScalesEveryField() throws {
    // 150 g of cooked rice: 130 * 1.5, 2.7 * 1.5, 28 * 1.5, 0.3 * 1.5.
    let rice = Macros(kcal: 130, protein: 2.7, carbs: 28, fat: 0.3)
    let m = try Nutrition.macros(perBasis: rice, basis: .per100g, quantity: 150)
    #expect(abs(m.kcal - 195) < 1e-9)
    #expect(abs(m.protein - 4.05) < 1e-9)
    #expect(abs(m.carbs - 42) < 1e-9)
    #expect(abs(m.fat - 0.45) < 1e-9)
  }

  @Test func carbsTargetNeverNegative() {
    // 1000 - 4*150 - 9*80 = -320 -> 0.
    #expect(Nutrition.carbsTarget(calories: 1000, protein: 150, fat: 80) == 0)
    // Exactly zero remainder.
    #expect(Nutrition.carbsTarget(calories: 1320, protein: 150, fat: 80) == 0)
    // 1324 leaves 4 kcal -> 1 g.
    #expect(Nutrition.carbsTarget(calories: 1324, protein: 150, fat: 80) == 1)
  }

  @Test func atwaterKcal() {
    // 4*10 + 4*20 + 9*5 = 40 + 80 + 45 = 165.
    #expect(Nutrition.atwaterKcal(Macros(kcal: 0, protein: 10, carbs: 20, fat: 5)) == 165)
    #expect(Nutrition.atwaterKcal(.zero) == 0)
  }

  @Test func rangeStatusCloseBandIsTenPercentOfSpan() {
    // Protein 150 to 160: span 10, close within 1 g outside.
    #expect(Nutrition.rangeStatus(value: 149, low: 150, high: 160) == .close)
    #expect(Nutrition.rangeStatus(value: 148.99, low: 150, high: 160) == .below)
    #expect(Nutrition.rangeStatus(value: 161, low: 150, high: 160) == .close)
    #expect(Nutrition.rangeStatus(value: 161.01, low: 150, high: 160) == .above)
    #expect(Nutrition.rangeStatus(value: 155, low: 150, high: 160) == .inRange)
  }

  @Test func rangeStatusZeroSpanUsesOneAsSpan() {
    // Prototype: `span = (high - low) or 1.0`, so close is within 0.1.
    #expect(Nutrition.rangeStatus(value: 100, low: 100, high: 100) == .inRange)
    #expect(Nutrition.rangeStatus(value: 99.9, low: 100, high: 100) == .close)
    #expect(Nutrition.rangeStatus(value: 99.8, low: 100, high: 100) == .below)
    #expect(Nutrition.rangeStatus(value: 100.1, low: 100, high: 100) == .close)
    #expect(Nutrition.rangeStatus(value: 100.2, low: 100, high: 100) == .above)
  }

  @Test func rangeStatusUsesConfiguredCloseFraction() {
    var config = CoachConfig.default
    #expect(config.rangeCloseFraction == 0.10)
    config.rangeCloseFraction = 0.20
    #expect(Nutrition.rangeStatus(value: 3040, low: 3100, high: 3400, config: config) == .close)
    #expect(Nutrition.rangeStatus(value: 3040, low: 3100, high: 3400) == .below)
  }

  @Test func rangeStatusOfNaNIsBelow() {
    #expect(Nutrition.rangeStatus(value: .nan, low: 0, high: 10) == .below)
  }
}

@Suite("TargetValues")
struct TargetValuesTests {
  @Test func prototypeDefaults() {
    let t = TargetValues.prototypeDefaults
    #expect([t.calories, t.caloriesMin, t.caloriesMax] == [3200, 3100, 3400])
    #expect([t.protein, t.proteinMin, t.proteinMax] == [155, 150, 160])
    #expect([t.fat, t.fatMin, t.fatMax] == [95, 80, 110])
  }

  @Test func carbsAreDerivedWithFifteenPercentSoftRange() {
    let t = TargetValues.prototypeDefaults
    // 431.25 * 0.85 = 366.5625; 431.25 * 1.15 = 495.9375.
    #expect(abs(t.carbsMin - 366.5625) < 1e-9)
    #expect(abs(t.carbsMax - 495.9375) < 1e-9)
  }

  @Test func carbsFollowCalories() {
    var t = TargetValues.prototypeDefaults
    t.calories = 3450
    // (3450 - 620 - 855) / 4 = 493.75.
    #expect(t.carbs == 493.75)
  }

  @Test func codableRoundTripKeepsStoredFieldsOnly() throws {
    let t = TargetValues.prototypeDefaults
    let data = try JSONEncoder().encode(t)
    let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    #expect(
      Set(object.keys) == [
        "calories", "caloriesMin", "caloriesMax", "protein", "proteinMin", "proteinMax",
        "fat", "fatMin", "fatMax",
      ])
    #expect(try JSONDecoder().decode(TargetValues.self, from: data) == t)
  }
}

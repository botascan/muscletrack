import Foundation

/// Daily targets. Carbs are derived from calories, protein and fat (as in the prototype),
/// so only the other nine values are stored and encoded.
public struct TargetValues: Sendable, Hashable, Codable {
  public var calories: Double
  public var caloriesMin: Double
  public var caloriesMax: Double
  public var protein: Double
  public var proteinMin: Double
  public var proteinMax: Double
  public var fat: Double
  public var fatMin: Double
  public var fatMax: Double

  public init(
    calories: Double, caloriesMin: Double, caloriesMax: Double,
    protein: Double, proteinMin: Double, proteinMax: Double,
    fat: Double, fatMin: Double, fatMax: Double
  ) {
    self.calories = calories
    self.caloriesMin = caloriesMin
    self.caloriesMax = caloriesMax
    self.protein = protein
    self.proteinMin = proteinMin
    self.proteinMax = proteinMax
    self.fat = fat
    self.fatMin = fatMin
    self.fatMax = fatMax
  }

  /// The prototype's `DEFAULT_TARGETS`.
  public static let prototypeDefaults = TargetValues(
    calories: 3200, caloriesMin: 3100, caloriesMax: 3400,
    protein: 155, proteinMin: 150, proteinMax: 160,
    fat: 95, fatMin: 80, fatMax: 110)

  /// Derived carbs target (g).
  public var carbs: Double {
    Nutrition.carbsTarget(calories: calories, protein: protein, fat: fat)
  }

  /// Soft lower bound: carbs minus `CoachConfig.default.carbsSoftRangeFraction`.
  public var carbsMin: Double {
    carbs * (1 - CoachConfig.default.carbsSoftRangeFraction)
  }

  /// Soft upper bound: carbs plus `CoachConfig.default.carbsSoftRangeFraction`.
  public var carbsMax: Double {
    carbs * (1 + CoachConfig.default.carbsSoftRangeFraction)
  }
}

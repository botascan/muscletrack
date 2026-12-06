import Foundation

/// Today's "fuel to go" (01 F02, 03 Today). Over target is stated neutrally.
public struct FuelStatus: Sendable, Hashable {
  /// `max(0, target - eaten)` kcal.
  public var kcalToGo: Double
  /// Eaten over target, clamped to `0...1`; 0 when the target is not positive.
  public var progress: Double
  /// Eaten at or above the calorie target.
  public var reachedTarget: Bool
  /// Eaten above the calorie maximum (stated neutrally, never as a failure).
  public var overMax: Bool
  /// `max(0, protein target - eaten)` g.
  public var proteinToGo: Double
  public var calories: RangeStatus
  public var protein: RangeStatus
  public var carbs: RangeStatus
  public var fat: RangeStatus

  public init(
    kcalToGo: Double, progress: Double, reachedTarget: Bool, overMax: Bool, proteinToGo: Double,
    calories: RangeStatus, protein: RangeStatus, carbs: RangeStatus, fat: RangeStatus
  ) {
    self.kcalToGo = kcalToGo
    self.progress = progress
    self.reachedTarget = reachedTarget
    self.overMax = overMax
    self.proteinToGo = proteinToGo
    self.calories = calories
    self.protein = protein
    self.carbs = carbs
    self.fat = fat
  }
}

public enum Fuel {
  public static func status(eaten: Macros, targets: TargetValues) -> FuelStatus {
    let progress =
      targets.calories > 0 ? min(max(eaten.kcal / targets.calories, 0), 1) : 0
    return FuelStatus(
      kcalToGo: max(0, targets.calories - eaten.kcal),
      progress: progress,
      reachedTarget: eaten.kcal >= targets.calories,
      overMax: eaten.kcal > targets.caloriesMax,
      proteinToGo: max(0, targets.protein - eaten.protein),
      calories: Nutrition.rangeStatus(
        value: eaten.kcal, low: targets.caloriesMin, high: targets.caloriesMax),
      protein: Nutrition.rangeStatus(
        value: eaten.protein, low: targets.proteinMin, high: targets.proteinMax),
      carbs: Nutrition.rangeStatus(
        value: eaten.carbs, low: targets.carbsMin, high: targets.carbsMax),
      fat: Nutrition.rangeStatus(value: eaten.fat, low: targets.fatMin, high: targets.fatMax))
  }
}

import Foundation

/// Macro arithmetic ported from the prototype (`muscletrack/models.py`).
public enum Nutrition {
  public enum Error: Swift.Error, Sendable, Hashable {
    case negativeQuantity
    case nonFinite
  }

  /// How much to multiply a food's stored per-basis macros by (prototype `scale_factor`).
  /// Grams over 100 for `per100g`, the unit count for `perUnit`.
  public static func scaleFactor(basis: FoodBasis, quantity: Double) throws -> Double {
    guard quantity.isFinite else { throw Error.nonFinite }
    guard quantity >= 0 else { throw Error.negativeQuantity }
    switch basis {
    case .per100g: return quantity / 100
    case .perUnit: return quantity
    }
  }

  /// Macros for `quantity` of a food (prototype `compute_macros`). Full precision.
  public static func macros(perBasis: Macros, basis: FoodBasis, quantity: Double) throws -> Macros {
    let values = [perBasis.kcal, perBasis.protein, perBasis.carbs, perBasis.fat]
    guard values.allSatisfy(\.isFinite) else { throw Error.nonFinite }
    return perBasis.scaled(by: try scaleFactor(basis: basis, quantity: quantity))
  }

  /// Carbs = calories left after protein (4 kcal/g) and fat (9 kcal/g), never negative
  /// (prototype `carbs_target`).
  public static func carbsTarget(calories: Double, protein: Double, fat: Double) -> Double {
    max(0, (calories - protein * 4 - fat * 9) / 4)
  }

  /// In range, close (outside by at most 10 % of the span), or below/above
  /// (prototype `status_symbol`). A zero span counts as 1, as in the prototype.
  public static func rangeStatus(value: Double, low: Double, high: Double) -> RangeStatus {
    rangeStatus(value: value, low: low, high: high, config: .default)
  }

  /// `rangeStatus(value:low:high:)` with the close fraction from `config`.
  public static func rangeStatus(
    value: Double, low: Double, high: Double, config: CoachConfig
  ) -> RangeStatus {
    guard !value.isNaN else { return .below }
    if low <= value && value <= high { return .inRange }
    let span = high - low == 0 ? 1 : high - low
    let closeDistance = config.rangeCloseFraction * span
    if value < low {
      return low - value <= closeDistance ? .close : .below
    }
    return value - high <= closeDistance ? .close : .above
  }

  /// Energy from macros by Atwater factors: 4 P + 4 C + 9 F.
  public static func atwaterKcal(_ m: Macros) -> Double {
    4 * m.protein + 4 * m.carbs + 9 * m.fat
  }
}

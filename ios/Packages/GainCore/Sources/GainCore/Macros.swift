import Foundation

/// Energy and macronutrients. Full precision is kept; round only for display.
public struct Macros: Hashable, Sendable, Codable {
  public var kcal: Double
  public var protein: Double
  public var carbs: Double
  public var fat: Double

  public init(kcal: Double, protein: Double, carbs: Double, fat: Double) {
    self.kcal = kcal
    self.protein = protein
    self.carbs = carbs
    self.fat = fat
  }

  public static let zero = Macros(kcal: 0, protein: 0, carbs: 0, fat: 0)

  public static func + (lhs: Macros, rhs: Macros) -> Macros {
    Macros(
      kcal: lhs.kcal + rhs.kcal,
      protein: lhs.protein + rhs.protein,
      carbs: lhs.carbs + rhs.carbs,
      fat: lhs.fat + rhs.fat
    )
  }

  public static func += (lhs: inout Macros, rhs: Macros) {
    lhs = lhs + rhs
  }

  public func scaled(by factor: Double) -> Macros {
    Macros(kcal: kcal * factor, protein: protein * factor, carbs: carbs * factor, fat: fat * factor)
  }
}

extension Sequence where Element == Macros {
  public func sum() -> Macros {
    reduce(.zero, +)
  }
}

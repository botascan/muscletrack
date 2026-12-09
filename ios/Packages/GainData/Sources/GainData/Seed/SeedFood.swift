import Foundation
import GainCore

/// A starter food: the prototype's values (`muscletrack/seed.py`) plus the fields the coach's
/// options need (02 §6).
public struct SeedFood: Sendable, Hashable {
  public var name: String
  /// Per 100 g, or per unit for unit foods.
  public var macros: Macros
  public var basis: FoodBasis
  public var unitName: String
  public var gramsPerUnit: Double?
  public var isLiquid: Bool
  public var isTopper: Bool
  /// Largest practical single add-on portion, in the food's quantity unit.
  public var maxPortion: Double?
  /// Exclusion categories, such as "dairy".
  public var categories: [String]

  public init(
    name: String, macros: Macros, basis: FoodBasis, unitName: String,
    gramsPerUnit: Double? = nil, isLiquid: Bool = false, isTopper: Bool = false,
    maxPortion: Double? = nil, categories: [String] = []
  ) {
    self.name = name
    self.macros = macros
    self.basis = basis
    self.unitName = unitName
    self.gramsPerUnit = gramsPerUnit
    self.isLiquid = isLiquid
    self.isTopper = isTopper
    self.maxPortion = maxPortion
    self.categories = categories
  }
}

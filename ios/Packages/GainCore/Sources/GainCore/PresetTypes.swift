import Foundation

/// A ready-made food in the preset library. Values are per 100 g, or per unit for unit foods
/// (egg, slice, tbsp), like every `Food`. They are typical reference values for the plain
/// ingredient, rounded, not a particular brand (see `docs/ios/07-research.md`, "Preset library").
public struct PresetFood: Sendable, Hashable {
  public var name: String
  public var macros: Macros
  public var basis: FoodBasis
  public var unitName: String
  public var gramsPerUnit: Double?
  public var isLiquid: Bool
  public var isTopper: Bool
  /// Largest practical single portion, in the food's quantity unit.
  public var maxPortion: Double
  public var traits: Set<FoodTrait>
  public var ingredient: FavouriteIngredient?

  public init(
    name: String, macros: Macros, basis: FoodBasis, unitName: String, gramsPerUnit: Double? = nil,
    isLiquid: Bool = false, isTopper: Bool = false, maxPortion: Double,
    traits: Set<FoodTrait> = [], ingredient: FavouriteIngredient? = nil
  ) {
    self.name = name
    self.macros = macros
    self.basis = basis
    self.unitName = unitName
    self.gramsPerUnit = gramsPerUnit
    self.isLiquid = isLiquid
    self.isTopper = isTopper
    self.maxPortion = maxPortion
    self.traits = traits
    self.ingredient = ingredient
  }

  /// Weight of `quantity` of this food in grams, when known.
  public func grams(of quantity: Double) -> Double? {
    switch basis {
    case .per100g: quantity
    case .perUnit: gramsPerUnit.map { $0 * quantity }
    }
  }
}

/// One ingredient line of a preset meal or batch: a food by name and a quantity in that food's
/// unit (grams, or a count for unit foods).
public struct PresetComponent: Sendable, Hashable {
  public var food: String
  public var quantity: Double

  public init(food: String, quantity: Double) {
    self.food = food
    self.quantity = quantity
  }
}

/// A saved meal in the preset library: a few foods logged together with one tap.
public struct PresetMeal: Sendable, Hashable, Identifiable {
  /// Stable slug.
  public var id: String
  public var name: String
  public var slot: MealSlot
  public var components: [PresetComponent]

  public init(id: String, name: String, slot: MealSlot, components: [PresetComponent]) {
    self.id = id
    self.name = name
    self.slot = slot
    self.components = components
  }
}

/// A batch-cook recipe in the preset library (01 F07): ingredients in, a per-100 g or
/// per-serving food out.
public struct PresetBatch: Sendable, Hashable, Identifiable {
  /// How the cooked amount is expressed.
  public enum Yield: Sendable, Hashable {
    /// Cooked weight as a fraction of the ingredients' total weight (water lost in cooking,
    /// 0.85 means 15 % lost). The result food is per 100 g.
    case cookedFraction(Double)
    /// A count of servings; the result food is per serving.
    case servings(Double)
  }

  public var id: String
  public var name: String
  public var components: [PresetComponent]
  public var yield: Yield

  public init(id: String, name: String, components: [PresetComponent], yield: Yield) {
    self.id = id
    self.name = name
    self.components = components
    self.yield = yield
  }
}

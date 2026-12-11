import Foundation

/// The preset library: foods, meals and batch recipes the app can offer, with everything about
/// them derived from the foods (macros, diet traits, favourite ingredients).
///
/// Pure data and arithmetic. The foods are in `PresetCatalogFoods.swift`, the meals and batches
/// in `PresetCatalogMeals.swift`.
public enum PresetCatalog {
  private static let byName: [String: PresetFood] = Dictionary(
    foods.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

  public static func food(named name: String) -> PresetFood? {
    byName[name]
  }

  public static var allFoods: [PresetFood] { foods }
  public static var allMeals: [PresetMeal] { meals }
  public static var allBatches: [PresetBatch] { batches }

  public static func meal(id: String) -> PresetMeal? {
    meals.first { $0.id == id }
  }

  // MARK: Derived facts

  /// Macros of the components, adding up each food's share. A component with an unknown food
  /// or an invalid quantity contributes nothing (the catalog tests rule that out).
  public static func macros(of components: [PresetComponent]) -> Macros {
    components.reduce(into: Macros.zero) { total, part in
      guard let food = byName[part.food],
        let macros = try? Nutrition.macros(
          perBasis: food.macros, basis: food.basis, quantity: part.quantity)
      else { return }
      total += macros
    }
  }

  /// Every trait of every food in the components.
  public static func traits(of components: [PresetComponent]) -> Set<FoodTrait> {
    components.reduce(into: Set<FoodTrait>()) { traits, part in
      if let food = byName[part.food] { traits.formUnion(food.traits) }
    }
  }

  /// The favourite-ingredient groups present in the components.
  public static func ingredients(of components: [PresetComponent]) -> Set<FavouriteIngredient> {
    components.reduce(into: Set<FavouriteIngredient>()) { found, part in
      if let ingredient = byName[part.food]?.ingredient { found.insert(ingredient) }
    }
  }

  /// Total weight of the components in grams. Nil when a food's weight is unknown.
  public static func grams(of components: [PresetComponent]) -> Double? {
    var total = 0.0
    for part in components {
      guard let grams = byName[part.food]?.grams(of: part.quantity) else { return nil }
      total += grams
    }
    return total
  }

  /// A batch's cooked weight in grams, or nil for a per-serving batch.
  public static func cookedGrams(of batch: PresetBatch) -> Double? {
    guard case .cookedFraction(let fraction) = batch.yield,
      let total = grams(of: batch.components)
    else { return nil }
    return (total * fraction).rounded()
  }

  /// A batch's result food, per 100 g of the cooked dish or per serving, as the recipe editor
  /// would compute it (`RecipeMath`).
  public static func resultMacros(of batch: PresetBatch) -> Macros {
    let total = macros(of: batch.components)
    switch batch.yield {
    case .cookedFraction:
      return RecipeMath.perHundredGrams(total: total, cookedGrams: cookedGrams(of: batch) ?? 0)
    case .servings(let servings):
      return RecipeMath.perServing(total: total, servings: servings)
    }
  }
}

extension PresetMeal {
  public var macros: Macros { PresetCatalog.macros(of: components) }
  public var traits: Set<FoodTrait> { PresetCatalog.traits(of: components) }
  public var ingredients: Set<FavouriteIngredient> { PresetCatalog.ingredients(of: components) }

  /// Whether none of `excluded` is in the meal.
  public func isAllowed(excluding excluded: Set<FoodTrait>) -> Bool {
    traits.isDisjoint(with: excluded)
  }
}

extension PresetBatch {
  public var traits: Set<FoodTrait> { PresetCatalog.traits(of: components) }
  public var ingredients: Set<FavouriteIngredient> { PresetCatalog.ingredients(of: components) }

  public func isAllowed(excluding excluded: Set<FoodTrait>) -> Bool {
    traits.isDisjoint(with: excluded)
  }
}

import Foundation

/// What a food contains that someone may avoid. The raw values are stored as food categories
/// and as `Profile.exclusions` ("never suggest"), so they never change.
///
/// Traits are applied conservatively: when a food may contain something (oats and gluten,
/// soy sauce and wheat), it carries the trait. A meal's traits are the union of its foods'
/// traits, so diet rules are derived from ingredients and never labelled by hand.
public enum FoodTrait: String, CaseIterable, Sendable, Codable, Hashable {
  /// Red meat: beef, lamb, game.
  case meat
  case poultry
  case pork
  case fish
  case shellfish
  case egg
  case dairy
  case honey
  case gluten
  case peanut
  /// Tree nuts: almond, walnut, cashew, hazelnut.
  case treenut
  case soy
  case sesame
}

/// A way of eating or a thing to avoid, chosen in the food questionnaire. Each one means "never
/// suggest foods with these traits" and nothing else (06: no diet advice, no judgement).
public enum DietaryRestriction: String, CaseIterable, Sendable, Codable, Hashable {
  case vegetarian, vegan, pescatarian
  case glutenFree, dairyFree, eggFree
  case peanutFree, treeNutFree, soyFree, sesameFree
  case fishFree, shellfishFree, noPork

  /// The traits a food must not have.
  public var excludedTraits: Set<FoodTrait> {
    switch self {
    case .vegetarian: [.meat, .poultry, .pork, .fish, .shellfish]
    case .vegan: [.meat, .poultry, .pork, .fish, .shellfish, .egg, .dairy, .honey]
    case .pescatarian: [.meat, .poultry, .pork]
    case .glutenFree: [.gluten]
    case .dairyFree: [.dairy]
    case .eggFree: [.egg]
    case .peanutFree: [.peanut]
    case .treeNutFree: [.treenut]
    case .soyFree: [.soy]
    case .sesameFree: [.sesame]
    case .fishFree: [.fish]
    case .shellfishFree: [.shellfish]
    case .noPork: [.pork]
    }
  }

  /// Eating patterns that replace one another; the rest are allergens and can be combined.
  public var isEatingPattern: Bool {
    switch self {
    case .vegetarian, .vegan, .pescatarian: true
    default: false
    }
  }
}

/// A broad ingredient someone might love, offered as a chip in the food questionnaire.
/// Each preset food names at most one.
public enum FavouriteIngredient: String, CaseIterable, Sendable, Codable, Hashable {
  case chicken, turkey, beef, pork
  case salmon, whiteFish, tuna, shrimp
  case eggs, tofu, beans
  case rice, pasta, potatoes, oats, bread
  case yogurt, cheese
  case banana, berries, avocado, nuts
}

/// The five places meals sit in a day, matching the starter meals (03 Today).
public enum MealSlot: String, CaseIterable, Sendable, Codable, Hashable {
  case breakfast, lunch, snack, dinner, eveningSnack
}

/// The answers of the food questionnaire.
public struct FoodPreferences: Sendable, Hashable {
  public var restrictions: Set<DietaryRestriction>
  public var favouriteIngredients: Set<FavouriteIngredient>
  /// Ids of `PresetMeal`s the person picked as favourites.
  public var favouriteMealIDs: Set<String>

  public init(
    restrictions: Set<DietaryRestriction> = [],
    favouriteIngredients: Set<FavouriteIngredient> = [],
    favouriteMealIDs: Set<String> = []
  ) {
    self.restrictions = restrictions
    self.favouriteIngredients = favouriteIngredients
    self.favouriteMealIDs = favouriteMealIDs
  }

  /// Every trait ruled out by the restrictions.
  public var excludedTraits: Set<FoodTrait> {
    restrictions.reduce(into: Set<FoodTrait>()) { $0.formUnion($1.excludedTraits) }
  }

  public var isEmpty: Bool {
    restrictions.isEmpty && favouriteIngredients.isEmpty && favouriteMealIDs.isEmpty
  }
}

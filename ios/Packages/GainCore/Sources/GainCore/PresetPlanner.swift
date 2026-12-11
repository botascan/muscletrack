import Foundation

/// The meals and batch recipes picked for one person.
public struct PresetSuggestion: Sendable, Hashable {
  /// In day order (breakfast first), best first within a slot.
  public var meals: [PresetMeal]
  public var batches: [PresetBatch]

  public init(meals: [PresetMeal], batches: [PresetBatch]) {
    self.meals = meals
    self.batches = batches
  }
}

/// Picks a subset of the preset library from the food questionnaire.
///
/// Dietary restrictions are hard rules: a meal or batch with any excluded trait is never
/// offered, and neither is a favourite that has one. Everything else only ranks. Deterministic:
/// ties go to the order of the catalog.
public enum PresetPlanner {
  // MARK: What is allowed

  /// The traits ruled out by stored "never suggest" categories (`Profile.exclusions`).
  /// Categories that are not trait names, such as ones from an import, are ignored.
  public static func excludedTraits(fromCategories categories: [String]) -> Set<FoodTrait> {
    Set(categories.compactMap(FoodTrait.init(rawValue:)))
  }

  public static func allowedMeals(excluding excluded: Set<FoodTrait>) -> [PresetMeal] {
    PresetCatalog.allMeals.filter { $0.isAllowed(excluding: excluded) }
  }

  public static func allowedBatches(excluding excluded: Set<FoodTrait>) -> [PresetBatch] {
    PresetCatalog.allBatches.filter { $0.isAllowed(excluding: excluded) }
  }

  /// Ingredients that appear in at least one allowed meal or batch, so the questionnaire never
  /// offers a favourite it cannot honour. In the order of `FavouriteIngredient.allCases`.
  public static func availableIngredients(excluding excluded: Set<FoodTrait>)
    -> [FavouriteIngredient]
  {
    var found = Set<FavouriteIngredient>()
    for meal in allowedMeals(excluding: excluded) { found.formUnion(meal.ingredients) }
    for batch in allowedBatches(excluding: excluded) { found.formUnion(batch.ingredients) }
    return FavouriteIngredient.allCases.filter { found.contains($0) }
  }

  // MARK: Suggestion

  /// The subset to offer. `calorieTarget` (kcal a day), when known, nudges the choice towards
  /// meals of a fitting size; without it only preferences rank.
  public static func suggest(
    _ preferences: FoodPreferences, calorieTarget: Double? = nil,
    config: CoachConfig = .default
  ) -> PresetSuggestion {
    let excluded = preferences.excludedTraits
    let meals = allowedMeals(excluding: excluded)
    let ranked = meals.enumerated().map { index, meal in
      (
        meal: meal, index: index,
        score: score(meal, preferences, calorieTarget: calorieTarget, config: config)
      )
    }

    var chosen: [(meal: PresetMeal, index: Int, score: Double)] = []
    for slot in MealSlot.allCases {
      let inSlot = ranked.filter { $0.meal.slot == slot }.sorted(by: better)
      chosen.append(contentsOf: inSlot.prefix(max(0, config.presetMealsPerSlot)))
    }
    // Favourite meals are always offered, within the overall cap.
    let chosenIDs = Set(chosen.map(\.meal.id))
    let extraFavourites =
      ranked
      .filter {
        preferences.favouriteMealIDs.contains($0.meal.id) && !chosenIDs.contains($0.meal.id)
      }
      .sorted(by: better)
    chosen.append(contentsOf: extraFavourites)
    if chosen.count > config.presetMaxMeals {
      // Keep favourites first, then the best of the rest, within the cap.
      let favourites = chosen.filter { preferences.favouriteMealIDs.contains($0.meal.id) }
        .sorted(by: better).prefix(max(0, config.presetMaxMeals))
      let others = chosen.filter { !preferences.favouriteMealIDs.contains($0.meal.id) }
        .sorted(by: better)
      chosen = Array(favourites) + others.prefix(max(0, config.presetMaxMeals - favourites.count))
    }
    let ordered = chosen.sorted {
      let lhs = slotOrder($0.meal.slot)
      let rhs = slotOrder($1.meal.slot)
      return lhs != rhs ? lhs < rhs : better($0, $1)
    }

    let batches = allowedBatches(excluding: excluded).enumerated()
      .map { index, batch in
        (
          batch: batch, index: index,
          score: config.presetIngredientWeight
            * Double(batch.ingredients.intersection(preferences.favouriteIngredients).count)
        )
      }
      .sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }
      .prefix(max(0, config.presetBatchCount))
      .map(\.batch)

    return PresetSuggestion(meals: ordered.map(\.meal), batches: Array(batches))
  }

  // MARK: Private

  private static func better(
    _ lhs: (meal: PresetMeal, index: Int, score: Double),
    _ rhs: (meal: PresetMeal, index: Int, score: Double)
  ) -> Bool {
    lhs.score != rhs.score ? lhs.score > rhs.score : lhs.index < rhs.index
  }

  private static func slotOrder(_ slot: MealSlot) -> Int {
    MealSlot.allCases.firstIndex(of: slot) ?? 0
  }

  private static func score(
    _ meal: PresetMeal, _ preferences: FoodPreferences, calorieTarget: Double?,
    config: CoachConfig
  ) -> Double {
    var total = 0.0
    if preferences.favouriteMealIDs.contains(meal.id) { total += config.presetFavouriteMealWeight }
    total +=
      config.presetIngredientWeight
      * Double(meal.ingredients.intersection(preferences.favouriteIngredients).count)
    if let target = calorieTarget, target > 0 {
      let share =
        slotOrder(meal.slot) < config.presetSlotShares.count
        ? config.presetSlotShares[slotOrder(meal.slot)] : 0
      if share > 0 {
        let ratio = meal.macros.kcal / (target * share)
        total += config.presetEnergyFitWeight * max(0, 1 - abs(1 - ratio))
      }
    }
    return total
  }
}

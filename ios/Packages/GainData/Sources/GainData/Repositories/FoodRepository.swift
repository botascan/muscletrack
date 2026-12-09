import Foundation
import GainCore
import SwiftData

/// The food library (F04, F06). Log entries keep their own snapshots, so nothing here ever
/// rewrites history.
@MainActor
public struct FoodRepository {
  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  /// Foods by name (localized, case-insensitive order).
  public func all(includeArchived: Bool = false) -> [Food] {
    let descriptor =
      includeArchived
      ? FetchDescriptor<Food>()
      : FetchDescriptor<Food>(predicate: #Predicate { !$0.archived })
    return byName((try? context.fetch(descriptor)) ?? [])
  }

  /// Active foods whose name contains `query`, ignoring case and diacritics. An empty query
  /// returns every active food.
  public func search(_ query: String) -> [Food] {
    let text = LibraryValidation.trimmed(query)
    guard !text.isEmpty else { return all() }
    let descriptor = FetchDescriptor<Food>(
      predicate: #Predicate { !$0.archived && $0.name.localizedStandardContains(text) })
    return byName((try? context.fetch(descriptor)) ?? [])
  }

  /// Active foods most recently logged on their own, newest first.
  public func recents(limit: Int = 10) -> [Food] {
    guard limit > 0 else { return [] }
    var descriptor = FetchDescriptor<Food>(
      predicate: #Predicate { !$0.archived && $0.lastUsedAt != nil },
      sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)])
    descriptor.fetchLimit = limit
    return (try? context.fetch(descriptor)) ?? []
  }

  /// Active favourite foods by name.
  public func favourites() -> [Food] {
    let descriptor = FetchDescriptor<Food>(predicate: #Predicate { !$0.archived && $0.favourite })
    return byName((try? context.fetch(descriptor)) ?? [])
  }

  /// The food with this UUID, archived or not.
  public func food(uuid: UUID) -> Food? {
    var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.uuid == uuid })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  /// Creates a food. Trims the name and unit; rejects an empty name, negative or non-finite
  /// macros, a per-unit food without a unit name, invalid grams per unit, and a name already
  /// used by another active food (case-insensitive).
  @discardableResult
  public func create(
    name: String, macros: Macros, basis: FoodBasis, unitName: String,
    gramsPerUnit: Double? = nil, origin: FoodOrigin = .user
  ) throws -> Food {
    let food = Food(
      name: name, kcal: macros.kcal, protein: macros.protein, carbs: macros.carbs,
      fat: macros.fat, basis: basis, unitName: unitName, origin: origin)
    food.gramsPerUnit = gramsPerUnit
    try validate(food, isNew: true)
    try DataWrite.perform(context) { context.insert(food) }
    return food
  }

  /// Saves edits made to foods (and anything else pending). Edited foods are validated like
  /// `create`; on a validation error nothing is saved and the edits stay pending, so the
  /// editor can correct them.
  public func save() throws {
    let edited = (context.insertedModelsArray + context.changedModelsArray).compactMap {
      $0 as? Food
    }
    for food in edited where !food.isDeleted {
      try validate(food, isNew: false)
      if isInUse(food), let saved = savedBasis(of: food), saved != food.basis {
        throw LibraryError.basisInUse
      }
    }
    try DataWrite.save(context)
  }

  /// Whether a meal, a recipe ingredient or a recipe result uses the food. Such a food is
  /// archived instead of deleted, and its basis cannot change.
  public func isInUse(_ food: Food) -> Bool {
    !(food.mealComponents ?? []).isEmpty || !(food.recipeIngredients ?? []).isEmpty
      || food.sourceRecipe != nil
  }

  /// The basis as last saved, read from a fresh context. Nil for a food never saved.
  private func savedBasis(of food: Food) -> FoodBasis? {
    let fresh = ModelContext(context.container)
    let id = food.persistentModelID
    var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.persistentModelID == id })
    descriptor.fetchLimit = 1
    return (try? fresh.fetch(descriptor))?.first?.basis
  }

  /// Removes a food from the library: archived if a meal, a recipe ingredient or a recipe
  /// result uses it, otherwise deleted. Log entries keep their snapshots either way.
  public func remove(_ food: Food) throws {
    let used = isInUse(food)
    try DataWrite.perform(context) {
      if used {
        food.archived = true
      } else {
        context.delete(food)
      }
    }
  }

  // MARK: Private

  private func byName(_ foods: [Food]) -> [Food] {
    foods.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  /// Normalises (trims) and checks a food. `isNew` foods are not yet in the context.
  private func validate(_ food: Food, isNew: Bool) throws {
    food.name = LibraryValidation.trimmed(food.name)
    food.unitName = LibraryValidation.trimmed(food.unitName)
    guard !food.name.isEmpty else { throw LibraryError.emptyName }
    try LibraryValidation.validateMacros([food.kcal, food.protein, food.carbs, food.fat])
    switch food.basis {
    case .perUnit:
      guard !food.unitName.isEmpty else { throw LibraryError.missingUnitName }
    case .per100g:
      if food.unitName.isEmpty { food.unitName = "g" }
    }
    if let grams = food.gramsPerUnit, !LibraryValidation.isValidQuantity(grams) {
      throw LibraryError.invalidGramsPerUnit
    }
    if !food.archived, nameIsTaken(food.name, by: food, isNew: isNew) {
      throw LibraryError.duplicateName
    }
  }

  private func nameIsTaken(_ name: String, by food: Food, isNew: Bool) -> Bool {
    let others =
      (try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate { !$0.archived })))
      ?? []
    return others.contains { other in
      (isNew || other.persistentModelID != food.persistentModelID)
        && LibraryValidation.sameName(other.name, name)
    }
  }
}

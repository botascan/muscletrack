import Foundation
import GainCore
import SwiftData

/// Saved meals (F03, F06).
@MainActor
public struct MealRepository {
  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  /// Meals by sort order, then name.
  public func all(includeArchived: Bool = false) -> [Meal] {
    let sort = [SortDescriptor(\Meal.sortOrder), SortDescriptor(\Meal.name)]
    let descriptor =
      includeArchived
      ? FetchDescriptor<Meal>(sortBy: sort)
      : FetchDescriptor<Meal>(predicate: #Predicate { !$0.archived }, sortBy: sort)
    return (try? context.fetch(descriptor)) ?? []
  }

  public func meal(uuid: UUID) -> Meal? {
    var descriptor = FetchDescriptor<Meal>(predicate: #Predicate { $0.uuid == uuid })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  /// Creates a meal after the existing ones. Quantities must be finite and greater than zero.
  @discardableResult
  public func create(name: String, components: [(Food, Double)]) throws -> Meal {
    let clean = LibraryValidation.trimmed(name)
    guard !clean.isEmpty else { throw LibraryError.emptyName }
    try Self.validate(components)
    let meal = Meal(name: clean, sortOrder: nextSortOrder())
    try DataWrite.perform(context) {
      context.insert(meal)
      for (index, item) in components.enumerated() {
        let component = MealComponent(food: item.0, quantity: item.1, sortOrder: index)
        context.insert(component)
        component.meal = meal
      }
    }
    return meal
  }

  /// Replaces a meal's components. Existing component records are reused by position, so their
  /// UUIDs stay stable where possible.
  public func setComponents(_ meal: Meal, _ components: [(Food, Double)]) throws {
    try Self.validate(components)
    let existing = meal.orderedComponents
    try DataWrite.perform(context) {
      for (index, item) in components.enumerated() {
        if index < existing.count {
          let component = existing[index]
          component.food = item.0
          component.quantity = item.1
          component.sortOrder = index
        } else {
          let component = MealComponent(food: item.0, quantity: item.1, sortOrder: index)
          context.insert(component)
          component.meal = meal
        }
      }
      for component in existing.dropFirst(components.count) {
        context.delete(component)
      }
    }
  }

  /// Deletes a meal and its components. Log entries keep their meal ID and name.
  public func remove(_ meal: Meal) throws {
    try DataWrite.perform(context) { context.delete(meal) }
  }

  /// The macros of one serving of the meal times `multiplier`, from the foods as they are now.
  /// Components without a food are skipped.
  public func macros(of meal: Meal, multiplier: Double = 1) -> Macros {
    meal.orderedComponents.compactMap { component -> Macros? in
      guard let food = component.food else { return nil }
      return try? Nutrition.macros(
        perBasis: food.macrosPerBasis, basis: food.basis, quantity: component.quantity * multiplier)
    }.sum()
  }

  /// The IDs of saved meals logged on `day`.
  public func loggedMealIDs(on day: DayKey) -> Set<UUID> {
    let key = day.rawValue
    var descriptor = FetchDescriptor<LogEntry>(
      predicate: #Predicate { $0.dayKey == key && $0.mealID != nil })
    descriptor.propertiesToFetch = [\.mealID]
    let entries = (try? context.fetch(descriptor)) ?? []
    return Set(entries.compactMap(\.mealID))
  }

  // MARK: Private

  private static func validate(_ components: [(Food, Double)]) throws {
    guard components.allSatisfy({ LibraryValidation.isValidQuantity($0.1) }) else {
      throw LibraryError.invalidQuantity
    }
  }

  private func nextSortOrder() -> Int {
    var descriptor = FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.sortOrder, order: .reverse)])
    descriptor.fetchLimit = 1
    guard let last = try? context.fetch(descriptor).first else { return 0 }
    return last.sortOrder + 1
  }
}

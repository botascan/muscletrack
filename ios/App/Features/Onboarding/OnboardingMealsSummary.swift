import Foundation
import GainCore
import GainData
import SwiftData

/// What the meals add up to, for step 7 ("The starter meals add up to about 2,550 of
/// 3,200 kcal") and the first-week state (03).
enum OnboardingMealsSummary {
  /// A food's macros per basis, as the starter meals would use it.
  struct FoodFacts: Hashable {
    var macros: Macros
    var basis: FoodBasis
  }

  /// The five starter meals before they exist: each component uses the library's active food
  /// with exactly that name (as `Seeder.addStarterMeals` does), otherwise the seed values.
  static func starterMeals(lookup: (String) -> FoodFacts?) -> Macros {
    var total = Macros.zero
    for meal in Seeder.meals {
      for component in meal.components {
        let facts =
          lookup(component.food)
          ?? Seeder.foods.first { $0.name == component.food }.map {
            FoodFacts(macros: $0.macros, basis: $0.basis)
          }
        guard let facts,
          let macros = try? Nutrition.macros(
            perBasis: facts.macros, basis: facts.basis, quantity: component.quantity)
        else { continue }
        total += macros
      }
    }
    return total
  }

  @MainActor
  static func starterMeals(in context: ModelContext) -> Macros {
    let active =
      (try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate { !$0.archived }))) ?? []
    var byName: [String: FoodFacts] = [:]
    for food in active where byName[food.name] == nil {
      byName[food.name] = FoodFacts(macros: food.macrosPerBasis, basis: food.basis)
    }
    return starterMeals { byName[$0] }
  }

  /// The person's existing meals (an import), once each.
  @MainActor
  static func existingMeals(in context: ModelContext) -> Macros {
    let repository = MealRepository(context: context)
    return repository.all().reduce(Macros.zero) { $0 + repository.macros(of: $1) }
  }

  /// Words instead of figures for numbers-light mode (06).
  static func shareDescription(_ kcal: Double, of target: Double) -> String {
    guard target > 0 else {
      return String(
        localized: "The meals give you a simple start.", comment: "Numbers-light meal summary.")
    }
    let share = kcal / target
    switch share {
    case ..<0.4:
      return String(
        localized: "The meals cover part of your daily target.",
        comment: "Numbers-light meal summary.")
    case ..<0.65:
      return String(
        localized: "The meals cover about half of your daily target.",
        comment: "Numbers-light meal summary.")
    case ..<0.95:
      return String(
        localized: "The meals cover most of your daily target.",
        comment: "Numbers-light meal summary.")
    default:
      return String(
        localized: "The meals cover your daily target.", comment: "Numbers-light meal summary.")
    }
  }
}

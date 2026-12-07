import Foundation
import GainCore
import GainData

/// One food and its typed amount in a meal or recipe editor.
struct LibraryComponentDraft: Identifiable {
  let id: UUID
  let food: Food
  var quantity: String

  init(id: UUID = UUID(), food: Food, quantity: String) {
    self.id = id
    self.food = food
    self.quantity = quantity
  }

  /// The unit the amount is typed in: grams for per-100 g foods, the food's unit otherwise.
  var unitLabel: String {
    food.basis == .per100g ? FoodUnitText.grams() : food.unitName
  }

  /// The typed amount, if it is a number above zero.
  func amount(locale: Locale = .autoupdatingCurrent) -> Double? {
    guard let value = FoodDecimal.parse(quantity, locale: locale), value > 0 else { return nil }
    return value
  }

  /// The macros of the typed amount, from the food as it is now; nil if the amount is unusable.
  func macros(locale: Locale = .autoupdatingCurrent) -> Macros? {
    guard let amount = amount(locale: locale) else { return nil }
    return try? Nutrition.macros(perBasis: food.macrosPerBasis, basis: food.basis, quantity: amount)
  }

  /// The amount a newly added food starts with: the last logged amount, else 100 g or 1 unit.
  static func defaultQuantity(for food: Food) -> Double {
    if let last = food.lastQuantity, last > 0, last.isFinite { return last }
    return food.basis == .per100g ? 100 : 1
  }
}

/// Problems the meal and recipe editors find before asking the repositories.
enum LibraryDraftProblem: Error, Equatable {
  case emptyName
  case noComponents
  case invalidAmount(foodName: String)
  case invalidYield

  var message: String {
    switch self {
    case .emptyName:
      String(localized: "Give it a name.", comment: "Meal and recipe editors: the name is empty.")
    case .noComponents:
      String(
        localized: "Add at least one food.",
        comment: "Meal and recipe editors: there are no foods yet.")
    case .invalidAmount(let foodName):
      String(
        localized: "Check the amount for \(foodName): it needs to be more than zero.",
        comment:
          "Meal and recipe editors: one amount is zero or not a number. The argument is the food's name."
      )
    case .invalidYield:
      FoodLibraryCopy.message(for: LibraryError.invalidYield)
    }
  }
}

/// Editing operations shared by meals and recipes.
extension Array where Element == LibraryComponentDraft {
  /// Adds `food` with its default amount.
  mutating func appendFood(_ food: Food, locale: Locale = .autoupdatingCurrent) {
    let amount = LibraryComponentDraft.defaultQuantity(for: food)
    append(
      LibraryComponentDraft(
        food: food, quantity: FoodDecimal.text(amount, locale: locale)))
  }

  /// Moves the item with `id` one place up (-1) or down (+1). Out-of-range moves do nothing.
  mutating func moveItem(_ id: UUID, by offset: Int) {
    guard let index = firstIndex(where: { $0.id == id }) else { return }
    let target = index + offset
    guard indices.contains(target) else { return }
    swapAt(index, target)
  }

  /// The foods and amounts to store, in order, or the first problem.
  func validatedComponents(locale: Locale = .autoupdatingCurrent) throws(LibraryDraftProblem)
    -> [(Food, Double)]
  {
    guard !isEmpty else { throw .noComponents }
    var result: [(Food, Double)] = []
    for item in self {
      guard let amount = item.amount(locale: locale) else {
        throw .invalidAmount(foodName: item.food.name)
      }
      result.append((item.food, amount))
    }
    return result
  }

  /// The total of every item with a usable amount, as `MealRepository.macros` computes it.
  func total(locale: Locale = .autoupdatingCurrent) -> Macros {
    compactMap { $0.macros(locale: locale) }.sum()
  }
}

/// The editable state of a saved meal (F06).
struct MealDraft {
  var name = ""
  var components: [LibraryComponentDraft] = []

  init() {}

  init(meal: Meal, locale: Locale = .autoupdatingCurrent) {
    name = meal.name
    components = meal.orderedComponents.compactMap { component in
      guard let food = component.food else { return nil }
      return LibraryComponentDraft(
        food: food, quantity: FoodDecimal.text(component.quantity, locale: locale))
    }
  }

  /// The trimmed name and the components, or the first problem.
  func validated(locale: Locale = .autoupdatingCurrent) throws(LibraryDraftProblem) -> (
    name: String, components: [(Food, Double)]
  ) {
    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !clean.isEmpty else { throw .emptyName }
    return (clean, try components.validatedComponents(locale: locale))
  }
}

/// How a batch recipe's yield is given (F07).
enum RecipeYieldMode: String, CaseIterable, Identifiable {
  /// The cooked total weight; the result is a per-100 g food.
  case cookedWeight
  /// A serving count; the result is a per-serving food.
  case servings

  var id: String { rawValue }
}

/// The editable state of a batch recipe (F07).
struct RecipeDraft {
  var name = ""
  var ingredients: [LibraryComponentDraft] = []
  var yieldMode: RecipeYieldMode = .cookedWeight
  var cookedGrams = ""
  var servings = ""

  init() {}

  init(recipe: BatchRecipe, locale: Locale = .autoupdatingCurrent) {
    name = recipe.name
    ingredients = (recipe.ingredients ?? []).sorted { $0.sortOrder < $1.sortOrder }
      .compactMap { ingredient in
        guard let food = ingredient.food else { return nil }
        return LibraryComponentDraft(
          food: food, quantity: FoodDecimal.text(ingredient.quantity, locale: locale))
      }
    if let grams = recipe.cookedGrams {
      yieldMode = .cookedWeight
      cookedGrams = FoodDecimal.text(grams, locale: locale)
    } else {
      yieldMode = .servings
      servings = FoodDecimal.text(recipe.servings, locale: locale)
    }
  }

  /// What the saved food will look like.
  struct Preview: Equatable {
    var basis: FoodBasis
    var perBasis: Macros
    var total: Macros
  }

  /// The resulting food per 100 g or per serving, live while typing. Nil until there is at
  /// least one usable ingredient and a usable yield.
  func preview(locale: Locale = .autoupdatingCurrent) -> Preview? {
    let parts = ingredients.compactMap { $0.macros(locale: locale) }
    guard !parts.isEmpty, let yield = yieldAmount(locale: locale) else { return nil }
    let total = RecipeMath.total(parts)
    switch yieldMode {
    case .cookedWeight:
      return Preview(
        basis: .per100g, perBasis: RecipeMath.perHundredGrams(total: total, cookedGrams: yield),
        total: total)
    case .servings:
      return Preview(
        basis: .perUnit, perBasis: RecipeMath.perServing(total: total, servings: yield),
        total: total)
    }
  }

  /// Arguments for `RecipeRepository.save`, or the first problem.
  func validated(locale: Locale = .autoupdatingCurrent) throws(LibraryDraftProblem) -> (
    name: String, ingredients: [(Food, Double)], cookedGrams: Double?, servings: Double?
  ) {
    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !clean.isEmpty else { throw .emptyName }
    let items = try ingredients.validatedComponents(locale: locale)
    guard let yield = yieldAmount(locale: locale) else { throw .invalidYield }
    switch yieldMode {
    case .cookedWeight: return (clean, items, yield, nil)
    case .servings: return (clean, items, nil, yield)
    }
  }

  private func yieldAmount(locale: Locale) -> Double? {
    let text = yieldMode == .cookedWeight ? cookedGrams : servings
    guard let value = FoodDecimal.parse(text, locale: locale), value > 0 else { return nil }
    return value
  }
}

import Foundation

/// Validation errors from the food, meal, recipe and target repositories. Nothing is written
/// when one is thrown.
public enum LibraryError: Error, Equatable, Sendable {
  /// A name that is empty after trimming.
  case emptyName
  /// Another active food already has this name (compared case-insensitively).
  case duplicateName
  /// Macros that are negative or not finite.
  case invalidMacros
  /// A per-unit food without a unit name.
  case missingUnitName
  /// Grams per unit that are not finite or not greater than zero.
  case invalidGramsPerUnit
  /// A meal component or recipe ingredient quantity that is not finite or not greater than zero.
  case invalidQuantity
  /// A recipe without ingredients.
  case noIngredients
  /// A recipe without a valid cooked weight or serving count.
  case invalidYield
  /// Target values or band bounds that are negative or not finite.
  case invalidTargets
  /// A food's basis (per 100 g or per unit) cannot change while a meal or recipe uses it: their
  /// quantities are in that basis.
  case basisInUse
}

enum LibraryValidation {
  static func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func isValidQuantity(_ quantity: Double) -> Bool {
    quantity.isFinite && quantity > 0
  }

  static func validateMacros(_ m: [Double]) throws {
    guard m.allSatisfy({ $0.isFinite && $0 >= 0 }) else { throw LibraryError.invalidMacros }
  }

  static func sameName(_ a: String, _ b: String) -> Bool {
    a.compare(b, options: [.caseInsensitive]) == .orderedSame
  }
}

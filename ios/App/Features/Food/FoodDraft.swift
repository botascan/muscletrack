import Foundation
import GainCore
import GainData
import GainUI
import SwiftUI

/// Reads and writes the numbers people type in the library and weigh-in editors.
///
/// Both "70.5" and "70,5" are read as seventy and a half, whatever the locale, because a
/// hardware keyboard and the decimal pad can disagree. A separator followed by exactly three
/// digits ("1,200") is ambiguous; there the locale decides. Repeated separators are grouping.
enum FoodDecimal {
  /// The number in `text`, or nil when it is empty, not a number, or not finite.
  static func parse(_ text: String, locale: Locale = .autoupdatingCurrent) -> Double? {
    let cleaned = text.filter { !$0.isWhitespace }
    guard !cleaned.isEmpty,
      cleaned.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") })
    else { return nil }

    let decimal = locale.decimalSeparator == "," ? "," : "."
    let dots = cleaned.filter { $0 == "." }.count
    let commas = cleaned.filter { $0 == "," }.count
    var normalized = cleaned
    switch (dots, commas) {
    case (0, 0):
      break
    case (_, 0), (0, _):
      let separator: Character = dots > 0 ? "." : ","
      let count = max(dots, commas)
      let tail = cleaned.split(separator: separator, omittingEmptySubsequences: false).last ?? ""
      let isDecimal: Bool
      if count > 1 {
        isDecimal = false
      } else if tail.count == 3 {
        isDecimal = String(separator) == decimal
      } else {
        isDecimal = true
      }
      normalized =
        isDecimal
        ? cleaned.replacingOccurrences(of: String(separator), with: ".")
        : cleaned.replacingOccurrences(of: String(separator), with: "")
    default:
      // Both kinds: the last one is the decimal separator.
      let lastDot = cleaned.lastIndex(of: ".")!
      let lastComma = cleaned.lastIndex(of: ",")!
      let decimalSeparator = lastDot > lastComma ? "." : ","
      let groupingSeparator = decimalSeparator == "." ? "," : "."
      normalized = cleaned.replacingOccurrences(of: groupingSeparator, with: "")
        .replacingOccurrences(of: decimalSeparator, with: ".")
    }
    guard let value = Double(normalized), value.isFinite else { return nil }
    return value
  }

  /// `value` with up to `fractionDigits` decimals and no grouping, for an editable field.
  static func text(
    _ value: Double?, fractionDigits: Int = 2, locale: Locale = .autoupdatingCurrent
  ) -> String {
    guard let value, value.isFinite else { return "" }
    return value.formatted(
      .number.precision(.fractionLength(0...fractionDigits)).grouping(.never).locale(locale))
  }
}

/// The editable state of a food (F06), kept apart from the stored `Food` so nothing reaches
/// the shared context until the person taps Save (DECISIONS: editors use local state).
struct FoodDraft: Equatable {
  var name = ""
  var basis: FoodBasis = .per100g
  var unitName = ""
  var gramsPerUnit = ""
  var kcal = ""
  var protein = ""
  var carbs = ""
  var fat = ""
  var isLiquid = false
  var isTopper = false
  var maxPortion = ""
  var neverSuggest = false
  var categories: [String] = []
  var favourite = false
  /// The stored basis, when a meal or recipe uses the food: it cannot change then
  /// (`LibraryError.basisInUse`), so the editor locks the picker and says why.
  private(set) var lockedBasis: FoodBasis?

  /// How far the entered kcal may differ from 4 P + 4 C + 9 F before the editor mentions it
  /// (04 Barcode: "more than 15 %").
  static let atwaterTolerance = 0.15

  init() {}

  /// - Parameter inUse: a meal or recipe uses the food (`FoodRepository.isInUse`).
  init(food: Food, inUse: Bool = false, locale: Locale = .autoupdatingCurrent) {
    name = food.name
    basis = food.basis
    lockedBasis = inUse ? food.basis : nil
    unitName = food.basis == .perUnit ? food.unitName : ""
    gramsPerUnit = FoodDecimal.text(food.gramsPerUnit, locale: locale)
    kcal = FoodDecimal.text(food.kcal, locale: locale)
    protein = FoodDecimal.text(food.protein, locale: locale)
    carbs = FoodDecimal.text(food.carbs, locale: locale)
    fat = FoodDecimal.text(food.fat, locale: locale)
    isLiquid = food.isLiquid
    isTopper = food.isTopper
    maxPortion = FoodDecimal.text(food.maxPortion, locale: locale)
    neverSuggest = food.neverSuggest
    categories = food.categories.sorted()
    favourite = food.favourite
  }

  /// Values ready to store.
  struct Values: Equatable {
    var name: String
    var basis: FoodBasis
    var unitName: String
    var gramsPerUnit: Double?
    var macros: Macros
    var isLiquid: Bool
    var isTopper: Bool
    var maxPortion: Double?
    var neverSuggest: Bool
    var categories: [String]
    var favourite: Bool

    /// Writes every value to `food`. Validation happens in `FoodRepository.save()`.
    func apply(to food: Food) {
      food.name = name
      food.basis = basis
      food.unitName = unitName
      food.gramsPerUnit = gramsPerUnit
      food.kcal = macros.kcal
      food.protein = macros.protein
      food.carbs = macros.carbs
      food.fat = macros.fat
      applyDetails(to: food)
    }

    /// Writes the values `FoodRepository.create` does not take.
    func applyDetails(to food: Food) {
      food.isLiquid = isLiquid
      food.isTopper = isTopper
      food.maxPortion = maxPortion
      food.neverSuggest = neverSuggest
      food.categories = categories
      food.favourite = favourite
    }
  }

  /// What keeps the draft from being saved, in plain words.
  enum Problem: Error, Equatable {
    case emptyName
    case missingEnergy
    case unreadableNumber(Nutrient)
    case missingUnitName
    case invalidGramsPerUnit
    case invalidMaxPortion
    case basisInUse

    enum Nutrient: Equatable {
      case kcal, protein, carbs, fat
    }

    var message: String {
      switch self {
      case .emptyName:
        String(localized: "Give the food a name.", comment: "Food editor: the name is empty.")
      case .missingEnergy:
        String(
          localized: "Enter the energy in kcal. Use 0 for foods without any.",
          comment: "Food editor: the kcal field is empty.")
      case .unreadableNumber(let nutrient):
        switch nutrient {
        case .kcal:
          String(
            localized: "Check the energy: it needs to be a number of 0 or more.",
            comment: "Food editor: the kcal field is not a number.")
        case .protein:
          String(
            localized: "Check the protein: it needs to be a number of 0 or more.",
            comment: "Food editor: the protein field is not a number.")
        case .carbs:
          String(
            localized: "Check the carbs: they need to be a number of 0 or more.",
            comment: "Food editor: the carbs field is not a number.")
        case .fat:
          String(
            localized: "Check the fat: it needs to be a number of 0 or more.",
            comment: "Food editor: the fat field is not a number.")
        }
      case .missingUnitName:
        FoodLibraryCopy.message(for: LibraryError.missingUnitName)
      case .invalidGramsPerUnit:
        FoodLibraryCopy.message(for: LibraryError.invalidGramsPerUnit)
      case .invalidMaxPortion:
        String(
          localized: "The largest portion needs to be more than zero, or left empty.",
          comment: "Food editor: the largest add-on portion is zero, negative or not a number.")
      case .basisInUse:
        FoodLibraryCopy.message(for: LibraryError.basisInUse)
      }
    }
  }

  /// Whether the basis picker is locked because a meal or recipe uses the food.
  var isBasisLocked: Bool { lockedBasis != nil }

  /// The footer under a locked basis picker (02 §10: describe the situation).
  static var basisLockedNote: String {
    String(
      localized:
        "A meal or recipe uses this food, so its values stay per 100 g or per unit as they are. To switch, create a new food.",
      comment: "Food editor footer: why the basis picker cannot be changed.")
  }

  /// The values to store, or the first problem found.
  func validated(locale: Locale = .autoupdatingCurrent) throws(Problem) -> Values {
    let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleanName.isEmpty else { throw .emptyName }
    if let lockedBasis, basis != lockedBasis { throw .basisInUse }

    guard !kcal.trimmingCharacters(in: .whitespaces).isEmpty else { throw .missingEnergy }
    let energy = try Self.amount(kcal, .kcal, locale: locale)
    let proteinGrams = try Self.amount(protein, .protein, locale: locale)
    let carbsGrams = try Self.amount(carbs, .carbs, locale: locale)
    let fatGrams = try Self.amount(fat, .fat, locale: locale)
    let macros = Macros(kcal: energy, protein: proteinGrams, carbs: carbsGrams, fat: fatGrams)

    var unit = "g"
    var grams: Double?
    if basis == .perUnit {
      unit = unitName.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !unit.isEmpty else { throw .missingUnitName }
      if !gramsPerUnit.trimmingCharacters(in: .whitespaces).isEmpty {
        guard let value = FoodDecimal.parse(gramsPerUnit, locale: locale), value > 0 else {
          throw .invalidGramsPerUnit
        }
        grams = value
      }
    }

    var portion: Double?
    if !maxPortion.trimmingCharacters(in: .whitespaces).isEmpty {
      guard let value = FoodDecimal.parse(maxPortion, locale: locale), value > 0 else {
        throw .invalidMaxPortion
      }
      portion = value
    }

    return Values(
      name: cleanName, basis: basis, unitName: unit, gramsPerUnit: grams, macros: macros,
      isLiquid: isLiquid, isTopper: isTopper, maxPortion: portion, neverSuggest: neverSuggest,
      categories: Self.normalizedCategories(categories), favourite: favourite)
  }

  /// The kcal from protein, carbs and fat, when it differs from the entered kcal by more than
  /// `atwaterTolerance`. Nil until all four numbers are filled in, and when they agree.
  func atwaterMismatch(locale: Locale = .autoupdatingCurrent) -> (
    entered: Double, computed: Double
  )? {
    guard let entered = FoodDecimal.parse(kcal, locale: locale),
      let p = FoodDecimal.parse(protein, locale: locale),
      let c = FoodDecimal.parse(carbs, locale: locale),
      let f = FoodDecimal.parse(fat, locale: locale)
    else { return nil }
    let computed = Nutrition.atwaterKcal(Macros(kcal: entered, protein: p, carbs: c, fat: f))
    let differs =
      computed == 0 ? entered > 0 : abs(entered - computed) > Self.atwaterTolerance * computed
    return differs ? (entered, computed) : nil
  }

  /// Adds a category typed by the person: trimmed and lowercased, once.
  mutating func addCategory(_ text: String) {
    guard let category = Self.normalizedCategory(text), !categories.contains(category) else {
      return
    }
    categories.append(category)
    categories.sort()
  }

  /// Switches a category on or off.
  mutating func setCategory(_ category: String, enabled: Bool) {
    categories.removeAll { $0 == category }
    if enabled {
      categories.append(category)
      categories.sort()
    }
  }

  static func normalizedCategory(_ text: String) -> String? {
    let clean = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return clean.isEmpty ? nil : clean
  }

  private static func normalizedCategories(_ list: [String]) -> [String] {
    Array(Set(list.compactMap(normalizedCategory))).sorted()
  }

  private static func amount(_ text: String, _ nutrient: Problem.Nutrient, locale: Locale)
    throws(Problem) -> Double
  {
    if text.trimmingCharacters(in: .whitespaces).isEmpty { return 0 }
    guard let value = FoodDecimal.parse(text, locale: locale), value >= 0 else {
      throw .unreadableNumber(nutrient)
    }
    return value
  }
}

/// Plain, kind copy for library errors (02 §10: describe the situation).
nonisolated enum FoodLibraryCopy {
  static func message(for error: any Error) -> String {
    if let problem = error as? FoodDraft.Problem { return problem.message }
    if let problem = error as? LibraryDraftProblem { return problem.message }
    guard let error = error as? LibraryError else {
      return String(
        localized: "That couldn't be saved just now. Try again.",
        comment: "Library editors: an unexpected error while saving.")
    }
    switch error {
    case .emptyName:
      return String(localized: "Give it a name.", comment: "Library editors: the name is empty.")
    case .duplicateName:
      return String(
        localized: "Another food already has this name. Try a different one.",
        comment: "Library editors: a food or recipe name is already used.")
    case .invalidMacros:
      return String(
        localized: "Check the numbers: each needs to be 0 or more.",
        comment: "Library editors: negative or unreadable macros.")
    case .missingUnitName:
      return String(
        localized: "Name the unit, for example egg or slice.",
        comment: "Food editor: a per-unit food without a unit name.")
    case .invalidGramsPerUnit:
      return String(
        localized: "Grams per unit needs to be more than zero, or left empty.",
        comment: "Food editor: grams per unit is zero, negative or not a number.")
    case .invalidQuantity:
      return String(
        localized: "Each amount needs to be more than zero.",
        comment: "Meal and recipe editors: a component amount is zero or not a number.")
    case .noIngredients:
      return String(
        localized: "Add at least one ingredient.",
        comment: "Recipe editor: no ingredients.")
    case .invalidYield:
      return String(
        localized: "Enter the cooked weight or the number of servings.",
        comment: "Recipe editor: no valid cooked weight or serving count.")
    case .invalidTargets:
      return String(
        localized: "Check the target numbers: each needs to be 0 or more.",
        comment: "Targets: negative or unreadable numbers.")
    case .basisInUse:
      return String(
        localized:
          "A meal or recipe uses this food, so it stays per 100 g or per unit as it is. To switch, create a new food.",
        comment: "Food editor: the basis cannot change while a meal or recipe uses the food.")
    }
  }
}

/// Text that is quieter than body text but still at least 4.5 : 1 on the system backgrounds
/// (03 Accessibility): the shared ``GainColor/secondaryText`` token.
enum SubtleText {
  static let color: Color = GainColor.secondaryText
}

/// Localised unit symbols shown next to number fields ("g", "kcal", "kg", "lb"), from
/// Foundation's measurement formatting as elsewhere in the app, never hard-coded.
enum FoodUnitText {
  static func grams(_ locale: Locale = .autoupdatingCurrent) -> String {
    symbol(UnitMass.grams, locale: locale)
  }

  static func kcal(_ locale: Locale = .autoupdatingCurrent) -> String {
    symbol(UnitEnergy.kilocalories, locale: locale)
  }

  /// "kg" for metric, "lb" for imperial.
  static func weight(_ unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent) -> String {
    symbol(unitSystem == .metric ? UnitMass.kilograms : UnitMass.pounds, locale: locale)
  }

  /// The unit part of an abbreviated measurement in `locale` ("g", "кг"). Falls back to
  /// Foundation's symbol if the formatter marks no unit.
  private static func symbol<U: Dimension>(_ unit: U, locale: Locale) -> String {
    let text = Measurement(value: 2, unit: unit).formatted(
      .measurement(width: .abbreviated, usage: .asProvided).locale(locale).attributed)
    let symbol = text.runs.filter { $0.measurement == .unit }
      .map { String(text[$0.range].characters) }.joined()
    return symbol.isEmpty ? unit.symbol : symbol
  }
}

import Foundation
import GainCore
import GainData

// Small, pure pieces of the Log sheet's logic, kept out of the views so they can be tested.

// MARK: - Quantities

/// The amount a quantity field opens with (03 Log sheet: "Quantity entry opens with the last
/// used amount selected").
enum QuantityDefaults {
  /// Grams for a per-100 g food without history.
  static let grams: Double = 100
  /// Units for a unit food without history.
  static let units: Double = 1

  /// The food's last logged quantity, or 100 g / 1 unit.
  static func initial(basis: FoodBasis, lastQuantity: Double?) -> Double {
    if let lastQuantity, lastQuantity.isFinite, lastQuantity > 0 {
      return lastQuantity
    }
    return basis == .per100g ? grams : units
  }

  /// The unit shown next to the field: "g" for per-100 g foods, else the food's unit.
  static func unitLabel(basis: FoodBasis, unitName: String) -> String {
    let trimmed = unitName.trimmingCharacters(in: .whitespacesAndNewlines)
    if basis == .per100g || trimmed.isEmpty {
      return String(localized: "g", comment: "Unit label next to a quantity in grams.")
    }
    return trimmed
  }
}

/// Typing and showing quantities and nutrient amounts.
enum QuantityText {
  /// A number for a text field: no grouping, up to two decimals ("100", "1.5", "117.25").
  static func editing(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    guard value.isFinite else { return "" }
    return value.formatted(
      .number.precision(.fractionLength(0...2)).grouping(.never).locale(locale))
  }

  /// Reads a typed number. Accepts the locale's decimal separator, "." and ",". Returns nil
  /// for empty, malformed, negative or non-finite input.
  static func parse(_ text: String, locale: Locale = .autoupdatingCurrent) -> Double? {
    var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: " ", with: "")
      .replacingOccurrences(of: "\u{00A0}", with: "")
    guard !cleaned.isEmpty else { return nil }
    if let separator = locale.decimalSeparator, separator != "." {
      cleaned = cleaned.replacingOccurrences(of: separator, with: ".")
    }
    cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
    guard cleaned.filter({ $0 == "." }).count <= 1,
      cleaned.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
      cleaned != ".",
      let value = Double(cleaned), value.isFinite, value >= 0
    else { return nil }
    return value
  }

  /// A positive quantity, or nil.
  static func positive(_ text: String, locale: Locale = .autoupdatingCurrent) -> Double? {
    guard let value = parse(text, locale: locale), value > 0 else { return nil }
    return value
  }
}

/// The VoiceOver label of a quantity field. The field's value is the typed number, so the
/// unit goes in the label: "Amount in grams", "Oats (dry), in grams".
enum QuantityFieldLabel {
  static func text(unit: String, name: String? = nil) -> String {
    let gramsLabel = String(localized: "g", comment: "Unit label next to a quantity in grams.")
    let spoken =
      unit == gramsLabel || unit == "g"
      ? String(localized: "grams", comment: "Spoken unit of a quantity field in grams.")
      : unit
    if let name {
      return String(
        localized: "\(name), in \(spoken)",
        comment: "VoiceOver label of a component's quantity field, like Oats (dry), in grams.")
    }
    return String(
      localized: "Amount in \(spoken)",
      comment: "VoiceOver label of a quantity field, like Amount in grams or Amount in egg.")
  }
}

/// Live kcal and protein while a quantity is typed.
enum LivePreview {
  /// The macros of `quantity` of a food, or nil when the quantity is not usable.
  static func macros(perBasis: Macros, basis: FoodBasis, quantity: Double?) -> Macros? {
    guard let quantity, quantity > 0 else { return nil }
    return try? Nutrition.macros(perBasis: perBasis, basis: basis, quantity: quantity)
  }

  /// A logged entry's snapshot scaled to a new quantity, as `LogService.updateQuantity` does.
  static func scaled(snapshot: Macros, from old: Double, to new: Double?) -> Macros? {
    guard let new, new > 0, old > 0, old.isFinite else { return nil }
    return snapshot.scaled(by: new / old)
  }
}

// MARK: - Quick add

/// The quick-add form (F24): kcal, optional protein, carbs and fat, and an optional name.
struct QuickAddDraft: Hashable {
  var name = ""
  var kcal = ""
  var protein = ""
  var carbs = ""
  var fat = ""

  init(
    name: String = "", kcal: String = "", protein: String = "", carbs: String = "", fat: String = ""
  ) {
    self.name = name
    self.kcal = kcal
    self.protein = protein
    self.carbs = carbs
    self.fat = fat
  }

  /// Prefills from a logged estimate, for editing.
  init(name: String, macros: Macros, locale: Locale = .autoupdatingCurrent) {
    self.name = name
    self.kcal = QuantityText.editing(macros.kcal, locale: locale)
    self.protein = macros.protein > 0 ? QuantityText.editing(macros.protein, locale: locale) : ""
    self.carbs = macros.carbs > 0 ? QuantityText.editing(macros.carbs, locale: locale) : ""
    self.fat = macros.fat > 0 ? QuantityText.editing(macros.fat, locale: locale) : ""
  }

  /// The macros to log: kcal above zero is required; empty optional fields count as zero.
  /// Nil when anything typed cannot be read.
  func macros(locale: Locale = .autoupdatingCurrent) -> Macros? {
    guard let kcal = QuantityText.positive(self.kcal, locale: locale) else { return nil }
    guard let protein = Self.optional(protein, locale: locale),
      let carbs = Self.optional(carbs, locale: locale),
      let fat = Self.optional(fat, locale: locale)
    else { return nil }
    return Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat)
  }

  /// The trimmed name; empty means `LogService` stores its default.
  var trimmedName: String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// An optional field: empty counts as zero; nil when the text cannot be read.
  private static func optional(_ text: String, locale: Locale) -> Double? {
    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return 0 }
    return QuantityText.parse(text, locale: locale)
  }
}

// MARK: - Meals

/// Portion multipliers on a saved meal's long-press menu (F03).
enum MealMultiplier: Double, CaseIterable, Identifiable {
  case half = 0.5
  case oneAndHalf = 1.5
  case double = 2

  var id: Double { rawValue }

  /// "½×", "1.5×", "2×".
  var label: String {
    switch self {
    case .half: String(localized: "½×", comment: "Half a portion of a saved meal.")
    case .oneAndHalf: String(localized: "1.5×", comment: "One and a half portions of a meal.")
    case .double: String(localized: "2×", comment: "Two portions of a saved meal.")
    }
  }

  /// The menu item: "Log 2×".
  var menuTitle: String {
    String(
      localized: "Log \(label)",
      comment: "Long-press menu item on a saved meal. The argument is like ½× or 2×.")
  }

  /// What VoiceOver reads for the menu item.
  var spokenTitle: String {
    switch self {
    case .half:
      String(localized: "Log a half portion", comment: "VoiceOver: the ½× meal option.")
    case .oneAndHalf:
      String(
        localized: "Log one and a half portions", comment: "VoiceOver: the 1.5× meal option.")
    case .double:
      String(localized: "Log a double portion", comment: "VoiceOver: the 2× meal option.")
    }
  }

  /// Stable for UI tests.
  var identifier: String {
    switch self {
    case .half: "meal-multiplier-half"
    case .oneAndHalf: "meal-multiplier-one-and-half"
    case .double: "meal-multiplier-double"
    }
  }
}

/// Builds the `quantityOverrides` for "Edit this time" (F03): only components whose quantity
/// changed, keyed by `MealComponent.uuid`. The saved meal is never changed.
enum MealOverrides {
  /// - Parameters:
  ///   - original: each component's saved quantity.
  ///   - edited: what is typed for each component; missing means unchanged.
  /// - Returns: the overrides, or nil if anything typed cannot be read. Zero skips a component.
  static func make(
    original: [UUID: Double], edited: [UUID: String], locale: Locale = .autoupdatingCurrent
  ) -> [UUID: Double]? {
    var overrides: [UUID: Double] = [:]
    for (id, saved) in original {
      guard let text = edited[id] else { continue }
      guard let value = QuantityText.parse(text, locale: locale) else { return nil }
      if abs(value - saved) > 1e-9 { overrides[id] = value }
    }
    return overrides
  }

  /// Whether anything would still be logged: at least one component above zero.
  static func logsSomething(
    original: [UUID: Double], overrides: [UUID: Double]
  ) -> Bool {
    original.contains { id, saved in (overrides[id] ?? saved) > 0 }
  }
}

/// Saved-meal figures shared by Today and the Log sheet.
enum MealFigures {
  /// The mean kcal of saved meals that have any, or nil.
  static func averageKcal(_ meals: [Macros]) -> Double? {
    let sizes = meals.map(\.kcal).filter { $0 > 0 && $0.isFinite }
    guard !sizes.isEmpty else { return nil }
    return sizes.reduce(0, +) / Double(sizes.count)
  }
}

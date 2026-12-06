import Foundation
import GainCore

/// Display formatting for numbers, energy, macros and body weight.
///
/// Storage keeps full precision and metric units (04-architecture.md); these functions round
/// only for display. Rounding is half away from zero. Units are never converted implicitly:
/// kcal stays kcal in every locale (`usage: .asProvided`), and weight switches between kg and
/// lb only by the profile's ``UnitSystem``.
///
/// The `…Spoken` variants spell units out for VoiceOver ("1,464 kilocalories").
public enum GainFormat {
  /// Pounds per kilogram (international avoirdupois pound, 0.45359237 kg).
  public static let poundsPerKilogram = 1 / 0.453_592_37

  // MARK: Numbers

  /// A whole number with grouping: `1,464`. Non-finite values show as an en dash.
  public static func number(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    guard value.isFinite else { return placeholder }
    return roundedWhole(value).formatted(
      .number.precision(.fractionLength(0)).grouping(.automatic).locale(locale))
  }

  /// A fraction as a whole percentage: `46%`.
  public static func percent(_ fraction: Double, locale: Locale = .autoupdatingCurrent) -> String {
    guard fraction.isFinite else { return placeholder }
    let whole = roundedWhole(fraction * 100) / 100
    return whole.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  // MARK: Energy

  /// Energy with grouping and no decimals: `1,464 kcal`.
  public static func kcal(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    measurement(value, UnitEnergy.kilocalories, width: .abbreviated, digits: 0, locale: locale)
  }

  /// Energy for VoiceOver: `1,464 kilocalories`.
  public static func kcalSpoken(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    measurement(value, UnitEnergy.kilocalories, width: .wide, digits: 0, locale: locale)
  }

  /// `value` rounded half-up to the nearest 50 kcal, as used for "about" figures.
  public static func roundedToFifty(_ value: Double) -> Double {
    guard value.isFinite else { return value }
    return roundedWhole((value / 50).rounded(.toNearestOrAwayFromZero) * 50)
  }

  /// An approximate energy figure, rounded to 50: `about 2,550 kcal` (03 Voice).
  public static func aboutKcal(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    let amount = kcal(roundedToFifty(value), locale: locale)
    return String(
      localized: "about \(amount)", bundle: .module, locale: locale,
      comment:
        "Approximate energy, mid-sentence. The argument is a figure with its unit, like 2,550 kcal."
    )
  }

  // MARK: Macros

  /// Grams with no decimals: `75 g`.
  public static func grams(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    measurement(value, UnitMass.grams, width: .abbreviated, digits: 0, locale: locale)
  }

  /// Grams for VoiceOver: `75 grams`.
  public static func gramsSpoken(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    measurement(value, UnitMass.grams, width: .wide, digits: 0, locale: locale)
  }

  // MARK: Body weight

  /// Body weight with one decimal in the person's unit system: `70.2 kg` or `154.8 lb`.
  /// `kg` is the stored metric value.
  public static func weight(
    kg: Double, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent
  ) -> String {
    weight(kg: kg, unitSystem: unitSystem, width: .abbreviated, locale: locale)
  }

  /// Body weight for VoiceOver: `70.2 kilograms` or `154.8 pounds`.
  public static func weightSpoken(
    kg: Double, unitSystem: UnitSystem, locale: Locale = .autoupdatingCurrent
  ) -> String {
    weight(kg: kg, unitSystem: unitSystem, width: .wide, locale: locale)
  }

  /// The display value of a stored weight: kg, or pounds for imperial.
  public static func displayWeight(kg: Double, unitSystem: UnitSystem) -> Double {
    switch unitSystem {
    case .metric: kg
    case .imperial: kg * poundsPerKilogram
    }
  }

  // MARK: Composites

  /// `1,464 / 3,200 kcal`: an amount against a target, the unit written once.
  public static func ratio(
    _ value: Double, of target: Double, unit: NutrientUnit, locale: Locale = .autoupdatingCurrent
  ) -> String {
    let eaten = number(value, locale: locale)
    let goal = format(target, unit: unit, spoken: false, locale: locale)
    return String(
      localized: "\(eaten) / \(goal)", bundle: .module, locale: locale,
      comment:
        "An amount against a target, like 1,464 / 3,200 kcal. The second argument has the unit."
    )
  }

  /// `1,464 of 3,200 kilocalories`: the VoiceOver reading of ``ratio(_:of:unit:locale:)``.
  public static func ratioSpoken(
    _ value: Double, of target: Double, unit: NutrientUnit, locale: Locale = .autoupdatingCurrent
  ) -> String {
    let eaten = number(value, locale: locale)
    let goal = format(target, unit: unit, spoken: true, locale: locale)
    return String(
      localized: "\(eaten) of \(goal)", bundle: .module, locale: locale,
      comment: "VoiceOver: an amount against a target, like 1,464 of 3,200 kilocalories."
    )
  }

  /// A value in `unit`, abbreviated (`75 g`) or spoken (`75 grams`).
  public static func format(
    _ value: Double, unit: NutrientUnit, spoken: Bool = false,
    locale: Locale = .autoupdatingCurrent
  ) -> String {
    switch (unit, spoken) {
    case (.kcal, false): kcal(value, locale: locale)
    case (.kcal, true): kcalSpoken(value, locale: locale)
    case (.grams, false): grams(value, locale: locale)
    case (.grams, true): gramsSpoken(value, locale: locale)
    }
  }

  // MARK: Private

  /// Shown for non-finite values.
  static let placeholder = "–"

  /// Rounds half away from zero to a whole number and never returns negative zero.
  static func roundedWhole(_ value: Double) -> Double {
    let rounded = value.rounded(.toNearestOrAwayFromZero)
    return rounded == 0 ? 0 : rounded
  }

  /// Rounds half away from zero to one decimal and never returns negative zero.
  static func roundedTenth(_ value: Double) -> Double {
    let rounded = (value * 10).rounded(.toNearestOrAwayFromZero) / 10
    return rounded == 0 ? 0 : rounded
  }

  private static func weight(
    kg: Double, unitSystem: UnitSystem, width: Measurement<UnitMass>.FormatStyle.UnitWidth,
    locale: Locale
  ) -> String {
    let unit: UnitMass = unitSystem == .metric ? .kilograms : .pounds
    let value = displayWeight(kg: kg, unitSystem: unitSystem)
    return measurement(value, unit, width: width, digits: 1, locale: locale)
  }

  private static func measurement<U: Dimension>(
    _ value: Double, _ unit: U, width: Measurement<U>.FormatStyle.UnitWidth, digits: Int,
    locale: Locale
  ) -> String {
    guard value.isFinite else { return placeholder }
    let rounded = digits == 0 ? roundedWhole(value) : roundedTenth(value)
    let style = Measurement<U>.FormatStyle.measurement(
      width: width, usage: .asProvided,
      numberFormatStyle: .number.precision(.fractionLength(digits)).grouping(.automatic)
    )
    return Measurement(value: rounded, unit: unit).formatted(style.locale(locale))
  }
}

/// The unit a nutrient amount is shown in.
public enum NutrientUnit: String, Sendable, Hashable, CaseIterable {
  case kcal
  case grams
}

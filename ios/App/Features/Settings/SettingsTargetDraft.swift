import Foundation
import GainCore
import GainData

/// Editable targets, used by onboarding (step 6) and Settings (manual changes).
///
/// Rules (02 §2, §4; 06 "Hard limits"):
/// - The calorie target, its minimum and its maximum move together; protein and fat ranges move
///   with their targets too. A range bound can be adjusted on its own but never crosses its target.
/// - Calories never go below the BMR estimate (rounded up to 50 kcal). Without an estimate the
///   floor is `fallbackCaloriesFloor`. A stored target that is already lower can be kept but not
///   lowered further. The calorie minimum has the same floor (or its stored value, if lower).
/// - Calories and the calorie maximum never go above the formula maintenance estimate plus
///   `CoachConfig.upperLimitAboveExpenditure` (rounded down to 50 kcal) when the estimate is
///   known; without it the limit is `caloriesUpperBound`. Stored values that are already higher
///   can be kept but not raised further.
/// - The fat maximum is capped at `CoachConfig.fatMaxPerKgWidened` g per kg of body weight when
///   the weight is known (or at the fat target, or its stored value, if higher).
/// - The band's maximum stays strictly below `CoachConfig.fastGainKgPerWeek`, the 06 doctor
///   prompt threshold; in percent mode when the body weight is known.
/// - Carbs are always derived (`TargetValues.carbs`).
/// - Changing the band mode resets the band to that mode's defaults.
struct SettingsTargetDraft: Hashable {
  private(set) var values: TargetValues
  private(set) var bandMode: BandMode
  private(set) var bandMin: Double
  private(set) var bandMax: Double
  /// The lowest calorie target offered.
  let caloriesLowerBound: Double
  /// The lowest calorie minimum offered.
  let caloriesMinLowerBound: Double
  /// The highest calorie target offered.
  let caloriesUpperLimit: Double
  /// The highest calorie maximum offered.
  let caloriesMaxUpperLimit: Double
  /// The highest fat maximum offered, apart from the fat target itself.
  let fatMaxUpperLimit: Double
  /// Body weight (kg) used for the fat and percent-band limits, when known.
  let weightKg: Double?

  static let calorieStep = 50.0
  static let gramStep = 5.0
  static let bandStep = 0.05
  static let caloriesUpperBound = 8000.0
  static let gramsUpperBound = 600.0
  static let bandLowerBound = 0.05
  static let bandUpperBound = 1.0
  /// Used when no BMR estimate is possible (no weight, height or birth year yet).
  static let fallbackCaloriesFloor = 1200.0

  /// - Parameters:
  ///   - bmr: The BMR estimate, for the calorie floor.
  ///   - maintenance: The formula maintenance estimate, for the calorie ceiling.
  ///   - weightKg: Body weight, for the fat maximum and the percent band.
  init(
    values: TargetValues, bandMode: BandMode, bandMin: Double, bandMax: Double, bmr: Double?,
    maintenance: Double? = nil, weightKg: Double? = nil, config: CoachConfig = .default
  ) {
    self.values = values
    self.bandMode = bandMode
    self.bandMin = bandMin
    self.bandMax = bandMax
    let floor = Self.caloriesFloor(bmr: bmr)
    self.caloriesLowerBound = min(floor, values.calories)
    self.caloriesMinLowerBound = max(0, min(caloriesLowerBound, values.caloriesMin))
    let ceiling = Self.caloriesCeiling(maintenance: maintenance, config: config)
    self.caloriesUpperLimit = max(ceiling, caloriesLowerBound, values.calories)
    self.caloriesMaxUpperLimit = max(ceiling, caloriesUpperLimit, values.caloriesMax)
    let kg = weightKg.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    self.weightKg = kg
    // Whole grams, never above the widened limit.
    let fatCap = kg.map { ($0 * config.fatMaxPerKgWidened).rounded(.down) }
    self.fatMaxUpperLimit = fatCap.map { max($0, values.fatMax) } ?? Self.gramsUpperBound
  }

  init(proposal: TargetProposal, weightKg: Double? = nil) {
    self.init(
      values: proposal.values, bandMode: proposal.bandMode, bandMin: proposal.bandMin,
      bandMax: proposal.bandMax, bmr: proposal.bmr, maintenance: proposal.maintenance,
      weightKg: weightKg)
  }

  init(targetSet: TargetSet, bmr: Double?, maintenance: Double? = nil, weightKg: Double? = nil) {
    self.init(
      values: targetSet.values, bandMode: targetSet.bandMode, bandMin: targetSet.bandMin,
      bandMax: targetSet.bandMax, bmr: bmr, maintenance: maintenance, weightKg: weightKg)
  }

  /// The BMR estimate rounded up to the calorie step, or the fallback floor.
  static func caloriesFloor(bmr: Double?) -> Double {
    guard let bmr, bmr.isFinite, bmr > 0 else { return fallbackCaloriesFloor }
    return (bmr / calorieStep).rounded(.up) * calorieStep
  }

  /// The maintenance estimate plus the 02 §4 upper limit, rounded down to the calorie step, or
  /// `caloriesUpperBound` without an estimate.
  static func caloriesCeiling(maintenance: Double?, config: CoachConfig = .default) -> Double {
    guard let maintenance, maintenance.isFinite, maintenance > 0 else { return caloriesUpperBound }
    let limit = maintenance + config.upperLimitAboveExpenditure
    return min(caloriesUpperBound, (limit / calorieStep).rounded(.down) * calorieStep)
  }

  /// BMR for a stored profile and a body weight, when every input is known.
  static func bmr(profile: Profile?, weightKg: Double?, today: DayKey) -> Double? {
    guard let profile, let weightKg, weightKg > 0, profile.heightCm > 0, profile.birthYear > 0
    else { return nil }
    return StartingTargets.bmr(
      weightKg: weightKg, heightCm: profile.heightCm,
      age: Safety.minimumAge(birthYear: profile.birthYear, today: today), sex: profile.sex)
  }

  /// The formula maintenance estimate (BMR times the activity multiplier), when every input is
  /// known.
  static func maintenance(profile: Profile?, weightKg: Double?, today: DayKey) -> Double? {
    guard let profile, let bmr = bmr(profile: profile, weightKg: weightKg, today: today) else {
      return nil
    }
    return StartingTargets.maintenance(bmr: bmr, activity: profile.activity)
  }

  /// The highest band maximum offered: one step below the fast-gain doctor prompt threshold
  /// (06), so the band itself never asks for a rate the app would call too fast. In percent
  /// mode this needs the body weight; without it the general upper bound applies.
  static func bandMaxLimit(
    mode: BandMode, weightKg: Double?, config: CoachConfig = .default
  ) -> Double {
    let threshold: Double
    switch mode {
    case .kgPerWeek:
      threshold = config.fastGainKgPerWeek
    case .percentPerWeek:
      guard let weightKg, weightKg.isFinite, weightKg > 0 else { return bandUpperBound }
      threshold = config.fastGainKgPerWeek / weightKg * 100
    }
    // The largest multiple of the step strictly below the threshold.
    var limit = hundredths(((threshold / bandStep).rounded(.up) - 1) * bandStep)
    if limit >= threshold { limit = hundredths(limit - bandStep) }
    return max(bandLowerBound, min(bandUpperBound, limit))
  }

  // MARK: Ranges for steppers

  var caloriesRange: ClosedRange<Double> {
    caloriesLowerBound...max(caloriesUpperLimit, values.calories)
  }
  var caloriesMinRange: ClosedRange<Double> {
    min(caloriesMinLowerBound, values.calories)...values.calories
  }
  var caloriesMaxRange: ClosedRange<Double> {
    values.calories...max(caloriesMaxUpperLimit, values.calories)
  }
  var gramsRange: ClosedRange<Double> { 0...Self.gramsUpperBound }
  var proteinMinRange: ClosedRange<Double> { 0...values.protein }
  var proteinMaxRange: ClosedRange<Double> {
    values.protein...max(Self.gramsUpperBound, values.proteinMax)
  }
  var fatMinRange: ClosedRange<Double> { 0...values.fat }
  var fatMaxRange: ClosedRange<Double> { values.fat...max(fatMaxUpperLimit, values.fat) }
  /// The highest band maximum for the current mode (`bandMaxLimit`).
  var bandMaxLimit: Double { Self.bandMaxLimit(mode: bandMode, weightKg: weightKg) }
  var bandMinRange: ClosedRange<Double> {
    Self.bandLowerBound...max(Self.bandLowerBound, min(bandMax, bandMaxLimit))
  }
  var bandMaxRange: ClosedRange<Double> {
    min(bandMin, bandMaxLimit)...bandMaxLimit
  }

  // MARK: Edits

  mutating func setCalories(_ value: Double) {
    let new = Self.clamp(value, caloriesRange)
    let delta = new - values.calories
    values.calories = new
    values.caloriesMin = min(new, max(caloriesMinLowerBound, values.caloriesMin + delta))
    values.caloriesMax = max(new, min(caloriesMaxUpperLimit, values.caloriesMax + delta))
  }

  mutating func setCaloriesMin(_ value: Double) {
    values.caloriesMin = Self.clamp(value, caloriesMinRange)
  }

  mutating func setCaloriesMax(_ value: Double) {
    values.caloriesMax = Self.clamp(value, caloriesMaxRange)
  }

  mutating func setProtein(_ value: Double) {
    let new = Self.clamp(value, gramsRange)
    let delta = new - values.protein
    values.protein = new
    values.proteinMin = min(new, max(0, values.proteinMin + delta))
    values.proteinMax = max(new, values.proteinMax + delta)
  }

  mutating func setProteinMin(_ value: Double) {
    values.proteinMin = Self.clamp(value, proteinMinRange)
  }

  mutating func setProteinMax(_ value: Double) {
    values.proteinMax = Self.clamp(value, proteinMaxRange)
  }

  mutating func setFat(_ value: Double) {
    let new = Self.clamp(value, gramsRange)
    let delta = new - values.fat
    values.fat = new
    values.fatMin = min(new, max(0, values.fatMin + delta))
    values.fatMax = max(new, min(fatMaxUpperLimit, values.fatMax + delta))
  }

  mutating func setFatMin(_ value: Double) {
    values.fatMin = Self.clamp(value, fatMinRange)
  }

  mutating func setFatMax(_ value: Double) {
    values.fatMax = Self.clamp(value, fatMaxRange)
  }

  mutating func setBandMode(_ mode: BandMode, config: CoachConfig = .default) {
    guard mode != bandMode else { return }
    bandMode = mode
    switch mode {
    case .kgPerWeek:
      bandMin = config.bandKgMin
      bandMax = config.bandKgMax
    case .percentPerWeek:
      bandMin = config.bandPercentMin
      bandMax = config.bandPercentMax
    }
    // A heavy person's default percent band can reach the fast-gain threshold.
    bandMax = min(bandMax, bandMaxLimit)
    bandMin = min(bandMin, bandMax)
  }

  mutating func setBandMin(_ value: Double) {
    bandMin = Self.hundredths(Self.clamp(value, bandMinRange))
  }

  mutating func setBandMax(_ value: Double) {
    bandMax = Self.hundredths(Self.clamp(value, bandMaxRange))
  }

  // MARK: Helpers

  private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
    guard value.isFinite else { return range.lowerBound }
    return min(max(value, range.lowerBound), range.upperBound)
  }

  /// Steppers add 0.05 repeatedly; keep band values exact to two decimals.
  static func hundredths(_ value: Double) -> Double {
    (value * 100).rounded() / 100
  }
}

/// Stored target reasons. GainData stores reasons as plain text (exports carry them); the UI
/// shows localised text for the reasons the app writes itself and the person's own note as typed
/// (DECISIONS.md, "Stored English defaults are display keys, not copy").
enum SettingsTargetReason {
  static let onboarding = "Starting targets from onboarding"
  static let settings = "Changed in Settings"
  static let startingInSettings = "Starting targets set in Settings"
  /// `AppModel.applySkipOnboarding` (UI tests).
  static let skipOnboarding = "Prototype defaults (-skip-onboarding)"

  static func display(_ stored: String) -> String {
    switch stored {
    case onboarding:
      String(localized: "Starting targets from setup", comment: "Reason shown in target history.")
    case settings:
      String(localized: "Changed in Settings", comment: "Reason shown in target history.")
    case startingInSettings:
      String(
        localized: "Starting targets set in Settings", comment: "Reason shown in target history.")
    case CLIImporter.targetReason:
      String(
        localized: "Imported from the command-line app", comment: "Reason shown in target history.")
    case skipOnboarding:
      String(localized: "Prototype defaults", comment: "Reason shown in target history.")
    default:
      stored
    }
  }

  static func source(_ source: TargetSource) -> String {
    switch source {
    case .onboarding: String(localized: "Setup", comment: "Source of a target change.")
    case .manual: String(localized: "You", comment: "Source of a target change: the person.")
    case .coach: String(localized: "Coach", comment: "Source of a target change.")
    case .importCLI: String(localized: "Import", comment: "Source of a target change.")
    case .restore: String(localized: "Restore", comment: "Source of a target change.")
    }
  }
}

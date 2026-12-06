import Foundation

/// What onboarding asks to compute starting targets (02 §2).
public struct BodyInputs: Sendable, Hashable {
  public var weightKg: Double
  public var heightCm: Double
  public var age: Int
  public var sex: SexOption
  public var activity: ActivityLevel
  public var experience: TrainingExperience

  public init(
    weightKg: Double, heightCm: Double, age: Int, sex: SexOption, activity: ActivityLevel,
    experience: TrainingExperience
  ) {
    self.weightKg = weightKg
    self.heightCm = heightCm
    self.age = age
    self.sex = sex
    self.activity = activity
    self.experience = experience
  }
}

/// Proposed starting targets, shown in onboarding with a one-line reason each, all editable.
public struct TargetProposal: Sendable, Hashable, Codable {
  public var values: TargetValues
  public var bandMode: BandMode
  public var bandMin: Double
  public var bandMax: Double
  /// Mifflin-St Jeor estimate (kcal).
  public var bmr: Double
  /// BMR times the activity multiplier (kcal).
  public var maintenance: Double
  /// Advanced lifters: mention in one line that the percent band may suit them better.
  /// Never switches the band for them.
  public var suggestPercentBand: Bool

  public init(
    values: TargetValues, bandMode: BandMode, bandMin: Double, bandMax: Double, bmr: Double,
    maintenance: Double, suggestPercentBand: Bool
  ) {
    self.values = values
    self.bandMode = bandMode
    self.bandMin = bandMin
    self.bandMax = bandMax
    self.bmr = bmr
    self.maintenance = maintenance
    self.suggestPercentBand = suggestPercentBand
  }
}

public enum StartingTargets {
  /// Mifflin-St Jeor sex constants (kcal). These belong to the published equation, so they
  /// are not tunable thresholds. "Prefer not to say" uses the midpoint of the two, rounded.
  static func sexOffset(_ sex: SexOption) -> Double {
    switch sex {
    case .male: 5
    case .female: -161
    case .preferNotToSay: -78
    }
  }

  /// Mifflin-St Jeor: `10 * kg + 6.25 * cm - 5 * age + s`.
  public static func bmr(weightKg: Double, heightCm: Double, age: Int, sex: SexOption) -> Double {
    10 * weightKg + 6.25 * heightCm - 5 * Double(age) + sexOffset(sex)
  }

  /// BMR times 1.2, 1.375, 1.55 or 1.725 by activity level.
  public static func maintenance(bmr: Double, activity: ActivityLevel) -> Double {
    bmr * activity.multiplier
  }

  /// Starting targets (02 §2). Calories: maintenance times the surplus for the experience
  /// level, rounded half-up to `calorieRounding`, range -100/+200. Protein 1.8 g/kg
  /// (1.6 to 2.2) and fat 1.0 g/kg (plus or minus 15 g), each rounded half-up to whole grams.
  /// Carbs are derived. The band uses the defaults for `bandMode`.
  public static func propose(
    _ inputs: BodyInputs, bandMode: BandMode = .kgPerWeek, config: CoachConfig = .default
  ) -> TargetProposal {
    let bmr = bmr(
      weightKg: inputs.weightKg, heightCm: inputs.heightCm, age: inputs.age, sex: inputs.sex)
    let maintenance = maintenance(bmr: bmr, activity: inputs.activity)
    let surplus =
      inputs.experience == .advanced ? config.surplusAdvanced : config.surplusNoviceIntermediate
    let calories = Rounding.halfUp(maintenance * surplus, toNearest: config.calorieRounding)

    func grams(_ value: Double) -> Double { Rounding.halfUp(value, toNearest: 1) }
    let kg = inputs.weightKg
    let fat = grams(config.fatPerKg * kg)
    let values = TargetValues(
      calories: calories,
      caloriesMin: calories - config.caloriesRangeBelow,
      caloriesMax: calories + config.caloriesRangeAbove,
      protein: grams(config.proteinPerKg * kg),
      proteinMin: grams(config.proteinMinPerKg * kg),
      proteinMax: grams(config.proteinMaxPerKg * kg),
      fat: fat,
      fatMin: max(0, fat - config.fatRangeGrams),
      fatMax: fat + config.fatRangeGrams)

    let band: (min: Double, max: Double) =
      switch bandMode {
      case .kgPerWeek: (config.bandKgMin, config.bandKgMax)
      case .percentPerWeek: (config.bandPercentMin, config.bandPercentMax)
      }
    return TargetProposal(
      values: values,
      bandMode: bandMode,
      bandMin: band.min,
      bandMax: band.max,
      bmr: bmr,
      maintenance: maintenance,
      suggestPercentBand: inputs.experience == .advanced && bandMode == .kgPerWeek)
  }
}

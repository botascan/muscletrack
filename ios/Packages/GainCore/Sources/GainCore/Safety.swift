import Foundation

/// What 06-safety-privacy.md allows for this person. 06 overrides every other document.
public struct SafetyState: Sendable, Hashable {
  public var isAdult: Bool
  public var screening: ScreeningAnswer
  public var coachingPaused: Bool

  public init(isAdult: Bool, screening: ScreeningAnswer, coachingPaused: Bool) {
    self.isAdult = isAdult
    self.screening = screening
    self.coachingPaused = coachingPaused
  }

  /// Under 18 can log food but gets no targets.
  public var targetsVisible: Bool { isAdult }

  /// Under 18 gets no coach or check-ins. Pausing hides prompts (see `coachPromptsAllowed`)
  /// but keeps the coach screen and logging.
  public var coachVisible: Bool { isAdult }

  /// The coach may propose target changes: adult, not a positive eating-disorder screen,
  /// coaching not paused.
  public var targetChangesAllowed: Bool {
    isAdult && screening != .yes && !coachingPaused
  }

  /// Waist measurement may be offered: adult, not a positive eating-disorder screen.
  public var waistAllowed: Bool {
    isAdult && screening != .yes
  }

  /// Coach prompts (check-in reminders, plan cues, doctor prompts from the coach) may be shown:
  /// adult and coaching not paused ("Pause coaching" silences all coach prompts).
  public var coachPromptsAllowed: Bool {
    isAdult && !coachingPaused
  }

  /// Weight-rate verdicts ("in band", "below band") may be shown: adults only.
  public var weightRateVerdictsVisible: Bool { isAdult }
}

/// Calm, dismissible prompts to talk to a doctor (06).
public enum DoctorPrompt: String, Sendable, CaseIterable {
  case lowBMI
  case medicalCondition
  case unplannedLoss
  case fastGain
}

public enum Safety {
  /// Conservative: the youngest the person can be (birth year only). 0 = unknown -> 0.
  /// Never negative.
  public static func minimumAge(birthYear: Int, today: DayKey) -> Int {
    guard birthYear != 0 else { return 0 }
    return max(0, today.year - birthYear - 1)
  }

  /// At least `adultAge` by the conservative minimum age. An unknown birth year is not adult.
  public static func isAdult(
    birthYear: Int, today: DayKey, config: CoachConfig = .default
  ) -> Bool {
    birthYear != 0 && minimumAge(birthYear: birthYear, today: today) >= config.adultAge
  }

  /// kg / m^2, or nil when weight or height is not positive and finite.
  public static func bmi(weightKg: Double, heightCm: Double) -> Double? {
    guard weightKg > 0, weightKg.isFinite, heightCm > 0, heightCm.isFinite else { return nil }
    let meters = heightCm / 100
    return weightKg / (meters * meters)
  }

  /// Prompts to show before first use: BMI under `lowBMI`, and a reported medical condition.
  public static func onboardingPrompts(
    bmi: Double?, medicalCondition: Bool, config: CoachConfig = .default
  ) -> [DoctorPrompt] {
    var prompts: [DoctorPrompt] = []
    if let bmi, bmi < config.lowBMI { prompts.append(.lowBMI) }
    if medicalCondition { prompts.append(.medicalCondition) }
    return prompts
  }
}

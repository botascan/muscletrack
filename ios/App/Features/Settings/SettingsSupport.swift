import Foundation
import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Writes profile fields. `ProfileRepository` only creates and finds the profile, so feature
/// code changes fields on it and saves in one step: on failure every unsaved change is rolled
/// back (DECISIONS.md, "A failed save rolls back the whole main context"), and on success other
/// processes and `AppModel.storeRevision` hear about it through the cross-process signal.
@MainActor
struct SettingsProfileWriter {
  let context: ModelContext

  func update(_ change: (Profile) -> Void) throws {
    let profile = try ProfileRepository(context: context).ensure()
    change(profile)
    do {
      try context.save()
    } catch {
      context.rollback()
      throw error
    }
    CrossProcessSignal.post()
  }
}

/// What 06 allows for a stored profile on a given day.
enum SettingsSafety {
  static func state(profile: Profile?, today: DayKey) -> SafetyState {
    guard let profile else {
      return SafetyState(isAdult: false, screening: .unanswered, coachingPaused: false)
    }
    return SafetyState(
      isAdult: Safety.isAdult(birthYear: profile.birthYear, today: today),
      screening: profile.screening,
      coachingPaused: profile.coachingPaused)
  }

  /// The first calendar year in which a person born in `birthYear` is certainly 18 by the
  /// conservative birth-year rule (`Safety.minimumAge`).
  static func adultFromYear(birthYear: Int, config: CoachConfig = .default) -> Int {
    birthYear + config.adultAge + 1
  }

  /// Applies a screening answer with its 06 consequences. A "yes" turns numbers-light on (the
  /// person can change it); target changes and waist measurement follow from `SafetyState`.
  /// Changing away from "yes" leaves numbers-light as it is.
  static func applyScreening(_ answer: ScreeningAnswer, to profile: Profile) {
    profile.screening = answer
    if answer == .yes {
      profile.numbersLight = true
    }
  }
}

/// The low-BMI doctor prompt outside onboarding (06): when starting targets are first set in
/// Settings and after a height change. The same check as onboarding (`Safety.onboardingPrompts`,
/// adults only), shown once: a dismissal is recorded in `Profile.dismissedPrompts`, as
/// onboarding records it, and a recorded dismissal is not asked again.
enum SettingsDoctorPrompts {
  static func lowBMI(
    profile: Profile?, weightKg: Double?, heightCm: Double?, today: DayKey,
    config: CoachConfig = .default
  ) -> DoctorPrompt? {
    guard let profile, let weightKg, let heightCm,
      Safety.isAdult(birthYear: profile.birthYear, today: today, config: config),
      !profile.dismissedPrompts.contains(DoctorPrompt.lowBMI.rawValue)
    else { return nil }
    let bmi = Safety.bmi(weightKg: weightKg, heightCm: heightCm)
    let prompts = Safety.onboardingPrompts(bmi: bmi, medicalCondition: false, config: config)
    return prompts.contains(.lowBMI) ? .lowBMI : nil
  }

  /// Records a dismissal on the profile; the caller saves.
  static func recordDismissal(_ prompt: DoctorPrompt, in profile: Profile) {
    guard !profile.dismissedPrompts.contains(prompt.rawValue) else { return }
    profile.dismissedPrompts.append(prompt.rawValue)
  }
}

/// Copy shared by onboarding and Settings (02 §10, 06).
enum SettingsCopy {
  static var notMedicalAdviceTitle: String {
    String(
      localized: "Not medical advice", comment: "Title of the plain not-medical-advice statement.")
  }

  static var notMedicalAdvice: String {
    String(
      localized: """
        MuscleTrack is not medical advice. It helps you log food and estimates starting targets \
        from general formulas. It does not diagnose or treat anything, and it does not replace a \
        doctor or a dietitian. If you have a medical condition, are unsure whether gaining weight \
        is right for you, or eating feels hard in a way that worries you, please talk to a \
        professional.
        """,
      comment: "The plain not-medical-advice statement (06), shown from onboarding and Settings.")
  }

  static var safetyNote: String {
    String(
      localized: """
        MuscleTrack is made for adults who want to gain. It never suggests skipping meals or \
        eating less of a food, and it has no body photos, ratings or streaks. If tracking food \
        starts to feel stressful, turn on numbers-light mode or pause coaching, and consider \
        talking to someone you trust or a professional.
        """,
      comment: "The safety note in Settings, About.")
  }

  static var screeningQuestion: String {
    String(
      localized: "Have you been treated for or worried about an eating disorder?",
      comment: "Optional screening question (06). Answers: Yes, No, Skip.")
  }

  static var screeningYesMessage: String {
    String(
      localized: """
        Thank you for telling us. An app that tracks food may not be right for you at the \
        moment, and talking to a doctor or an eating-disorder specialist can help. If you \
        continue, calorie figures are hidden (numbers-light mode, which you can change) and the \
        coach won't change your targets.
        """,
      comment: "Shown after a yes to the eating-disorder screening question (06).")
  }

  static var medicalQuestion: String {
    String(
      localized: "Do you have a medical condition that affects eating or weight?",
      comment: "Optional question that leads to a doctor prompt (06).")
  }

  static var medicalYesMessage: String {
    String(
      localized: "Thanks. Please check with your doctor before following targets from this app.",
      comment: "Shown after a yes to the medical-condition question.")
  }

  static func notAdultYetMessage(adultFromYear: Int) -> String {
    let year = String(adultFromYear)
    return String(
      localized: """
        You can use MuscleTrack to log food and meals. Targets and coaching start once we can \
        confirm you're 18, from January \(year).
        """,
      comment: """
        Shown when the birth year does not confirm the person is 18 (06). Never a judgement. \
        The argument is a year, like 2029.
        """)
  }

  static var targetsWaitForAdult: String {
    String(
      localized: "Targets and coaching start once we can confirm you're 18.",
      comment: "Settings row shown instead of targets when the person may be under 18 (06).")
  }

  // MARK: Profile choices

  static func sex(_ option: SexOption) -> String {
    switch option {
    case .male: String(localized: "Male", comment: "Sex option.")
    case .female: String(localized: "Female", comment: "Sex option.")
    case .preferNotToSay: String(localized: "Prefer not to say", comment: "Sex option.")
    }
  }

  /// Activity described by daily life, not adjectives (02 §2).
  static func activity(_ level: ActivityLevel) -> String {
    switch level {
    case .sedentary:
      String(localized: "Desk job, little training so far", comment: "Activity level situation.")
    case .light:
      String(
        localized: "Desk job, lifting about 3 times a week", comment: "Activity level situation.")
    case .moderate:
      String(
        localized: "On my feet much of the day, or training 5 or more times a week",
        comment: "Activity level situation.")
    case .high:
      String(
        localized: "Physical work, plus regular training", comment: "Activity level situation.")
    }
  }

  static func experience(_ level: TrainingExperience) -> String {
    switch level {
    case .novice: String(localized: "New to lifting", comment: "Training experience option.")
    case .intermediate:
      String(localized: "Some experience", comment: "Training experience option.")
    case .advanced: String(localized: "Experienced", comment: "Training experience option.")
    }
  }

  static func experienceDetail(_ level: TrainingExperience) -> String {
    switch level {
    case .novice:
      String(localized: "Under a year of regular training", comment: "Training experience detail.")
    case .intermediate:
      String(localized: "1 to 3 years of regular training", comment: "Training experience detail.")
    case .advanced:
      String(
        localized: "More than 3 years of regular training", comment: "Training experience detail.")
    }
  }

  static func units(_ system: UnitSystem) -> String {
    switch system {
    case .metric: String(localized: "Metric (kg, cm)", comment: "Unit system option.")
    case .imperial: String(localized: "Imperial (lb, ft, in)", comment: "Unit system option.")
    }
  }

  static func answer(_ answer: ScreeningAnswer) -> String {
    switch answer {
    case .yes: String(localized: "Yes", comment: "Answer to an optional question.")
    case .no: String(localized: "No", comment: "Answer to an optional question.")
    case .skipped, .unanswered:
      String(localized: "Skip", comment: "Answer to an optional question: no answer.")
    }
  }

  /// Exclusion category names. Unknown categories show as stored.
  static func category(_ raw: String) -> String {
    switch raw {
    case "dairy": String(localized: "Dairy", comment: "Food exclusion category.")
    case "meat": String(localized: "Meat", comment: "Food exclusion category.")
    case "poultry": String(localized: "Poultry", comment: "Food exclusion category.")
    case "pork": String(localized: "Pork", comment: "Food exclusion category.")
    case "fish": String(localized: "Fish", comment: "Food exclusion category.")
    case "shellfish": String(localized: "Shellfish", comment: "Food exclusion category.")
    case "egg": String(localized: "Egg", comment: "Food exclusion category.")
    case "honey": String(localized: "Honey", comment: "Food exclusion category.")
    case "gluten": String(localized: "Gluten", comment: "Food exclusion category.")
    case "peanut": String(localized: "Peanuts", comment: "Food exclusion category.")
    case "treenut": String(localized: "Tree nuts", comment: "Food exclusion category.")
    case "soy": String(localized: "Soy", comment: "Food exclusion category.")
    case "sesame": String(localized: "Sesame", comment: "Food exclusion category.")
    default: raw.capitalized
    }
  }
}

/// One option in a single-choice list: a full-width row with a checkmark, selected trait and a
/// stable identifier. Used instead of segmented controls so long labels wrap at every text size.
struct SettingsChoiceRow: View {
  let title: String
  var detail: String?
  let isSelected: Bool
  let identifier: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .foregroundStyle(.primary)
          if let detail {
            Text(detail)
              .font(.subheadline)
              .foregroundStyle(.primary)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        Image(systemName: "checkmark")
          .font(.body.weight(.semibold))
          .foregroundStyle(GainColor.accentFuel)
          .opacity(isSelected ? 1 : 0)
          .accessibilityHidden(true)
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    .accessibilityIdentifier(identifier)
  }
}

/// A short paragraph in a list row, in the primary colour (text contrast ≥ 4.5 : 1, 03).
struct SettingsNote: View {
  let text: String
  var systemImage: String?

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      if let systemImage {
        Image(systemName: systemImage)
          .foregroundStyle(GainColor.accentFuel)
          .accessibilityHidden(true)
      }
      Text(text)
        .font(.subheadline)
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}

/// Parses a number typed by the person: digits with an optional "." or "," decimal mark.
enum SettingsNumberParser {
  static func double(_ text: String) -> Double? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: ",", with: ".")
    guard !trimmed.isEmpty, let value = Double(trimmed), value.isFinite else { return nil }
    return value
  }

  static func int(_ text: String) -> Int? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.allSatisfy(\.isASCII), let value = Int(trimmed) else {
      return nil
    }
    return value
  }

  /// Values this large or larger (or not finite) give an empty field instead of trapping in
  /// `Int(_:)`. No field in the app holds a plausible value anywhere near it.
  static let textLimit = 1e15

  /// A value for a text field: whole numbers without decimals, otherwise one decimal. Infinite,
  /// NaN or absurdly large values give an empty field.
  static func text(_ value: Double) -> String {
    guard value.isFinite, abs(value) < textLimit else { return "" }
    let rounded = (value * 10).rounded() / 10
    if rounded == rounded.rounded() {
      return String(Int(rounded))
    }
    return String(format: "%.1f", rounded)
  }
}

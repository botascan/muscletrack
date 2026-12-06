import Foundation
import Testing

@testable import GainCore

@Suite("Recipe math")
struct RecipeMathTests {
  /// 500 g ground beef, 300 g cooked rice and 1 tbsp rapeseed oil (seed values):
  /// beef 1085 kcal, 130 P, 0 C, 60 F; rice 390, 8.1, 84, 0.9; oil 124, 0, 0, 14.
  /// Total 1599 kcal, 138.1 P, 84 C, 74.9 F.
  private func chili() throws -> Macros {
    RecipeMath.total([
      try Nutrition.macros(
        perBasis: Macros(kcal: 217, protein: 26, carbs: 0, fat: 12), basis: .per100g, quantity: 500),
      try Nutrition.macros(
        perBasis: Macros(kcal: 130, protein: 2.7, carbs: 28, fat: 0.3), basis: .per100g,
        quantity: 300),
      try Nutrition.macros(
        perBasis: Macros(kcal: 124, protein: 0, carbs: 0, fat: 14), basis: .perUnit, quantity: 1),
    ])
  }

  private func close(_ a: Macros, _ b: Macros) -> Bool {
    abs(a.kcal - b.kcal) < 1e-9 && abs(a.protein - b.protein) < 1e-9
      && abs(a.carbs - b.carbs) < 1e-9 && abs(a.fat - b.fat) < 1e-9
  }

  @Test func totalSumsIngredients() throws {
    #expect(close(try chili(), Macros(kcal: 1599, protein: 138.1, carbs: 84, fat: 74.9)))
    #expect(RecipeMath.total([]) == .zero)
  }

  @Test func perHundredGramsOfCookedWeight() throws {
    // Cooked 1300 g: x 100/1300 -> 123 kcal, 10.6231 P, 6.4615 C, 5.7615 F.
    let per100 = RecipeMath.perHundredGrams(total: try chili(), cookedGrams: 1300)
    #expect(close(per100, Macros(kcal: 123, protein: 138.1 / 13, carbs: 84.0 / 13, fat: 74.9 / 13)))
  }

  @Test func perServing() throws {
    // 4 servings: 399.75 kcal, 34.525 P, 21 C, 18.725 F.
    let serving = RecipeMath.perServing(total: try chili(), servings: 4)
    #expect(close(serving, Macros(kcal: 399.75, protein: 34.525, carbs: 21, fat: 18.725)))
    #expect(
      close(RecipeMath.perServing(total: try chili(), servings: 0.5), try chili().scaled(by: 2)))
  }

  @Test(arguments: [0.0, -100, .nan, .infinity])
  func nonPositiveOrNonFiniteCookedWeightGivesZero(_ grams: Double) throws {
    #expect(RecipeMath.perHundredGrams(total: try chili(), cookedGrams: grams) == .zero)
  }

  @Test(arguments: [0.0, -2, .nan, .infinity])
  func nonPositiveOrNonFiniteServingsGiveZero(_ servings: Double) throws {
    #expect(RecipeMath.perServing(total: try chili(), servings: servings) == .zero)
  }
}

@Suite("Units")
struct UnitsTests {
  @Test func poundDefinition() {
    // 1 lb = 0.45359237 kg exactly.
    #expect(Units.kg(fromPounds: 1) == 0.45359237)
    #expect(abs(Units.pounds(fromKg: 1) - 2.204_622_621_848_775_6) < 1e-12)
    #expect(abs(Units.pounds(fromKg: 70) - 154.323_583_529_414_3) < 1e-9)
  }

  @Test(arguments: [0.0, 45.5, 70, 82.3, 120, 250])
  func kilogramRoundTrip(_ kg: Double) {
    #expect(abs(Units.kg(fromPounds: Units.pounds(fromKg: kg)) - kg) < 1e-12)
  }

  @Test(arguments: [0.0, 100, 154.3, 200])
  func poundRoundTrip(_ lb: Double) {
    #expect(abs(Units.pounds(fromKg: Units.kg(fromPounds: lb)) - lb) < 1e-12)
  }

  @Test func feetAndInches() {
    // 180 cm / 2.54 = 70.866 in = 5 ft 10.866 in.
    let h = Units.feetInches(fromCm: 180)
    #expect(h.feet == 5)
    #expect(abs(h.inches - (180 / 2.54 - 60)) < 1e-12)
    // 5 ft 10 in = 70 in = 177.8 cm.
    #expect(abs(Units.cm(feet: 5, inches: 10) - 177.8) < 1e-12)
  }

  @Test func exactFootBoundary() {
    // 182.88 cm is exactly 72 in: 6 ft 0 in, never 5 ft 12 in.
    let h = Units.feetInches(fromCm: 182.88)
    #expect(h.feet == 6)
    #expect(abs(h.inches) < 1e-9)
    #expect(h.inches >= 0)
    // A hair below 6 ft (binary noise from earlier arithmetic, 71.99999999999999 in) would
    // split into 5 ft 11.99999999999999 in and display as "5 ft 12 in"; it is 6 ft 0 in.
    let noisy = Units.feetInches(fromCm: 182.87999999999997)
    #expect(noisy.feet == 6)
    #expect(noisy.inches == 0)
  }

  @Test func heightRoundTrip() {
    for tenths in stride(from: 1200, through: 2200, by: 7) {
      let cm = Double(tenths) / 10
      let h = Units.feetInches(fromCm: cm)
      #expect(h.inches >= 0 && h.inches < 12)
      #expect(abs(Units.cm(feet: h.feet, inches: h.inches) - cm) < 1e-9)
    }
  }

  @Test func nonPositiveHeightIsZero() {
    #expect(Units.feetInches(fromCm: 0) == (0, 0))
    #expect(Units.feetInches(fromCm: -5) == (0, 0))
    #expect(Units.feetInches(fromCm: .nan) == (0, 0))
  }
}

@Suite("Safety (06)")
struct SafetyTests {
  private static let today = DayKey("2026-12-06")!

  @Test func minimumAgeAssumesBirthdayNotYetPassed() {
    // Only the year is known: 2026 - 2008 - 1 = 17 (could already be 18).
    #expect(Safety.minimumAge(birthYear: 2008, today: Self.today) == 17)
    #expect(Safety.minimumAge(birthYear: 2007, today: Self.today) == 18)
    #expect(Safety.minimumAge(birthYear: 1990, today: Self.today) == 35)
  }

  @Test func unknownOrFutureBirthYearIsZero() {
    #expect(Safety.minimumAge(birthYear: 0, today: Self.today) == 0)
    #expect(Safety.minimumAge(birthYear: 2026, today: Self.today) == 0)
    #expect(Safety.minimumAge(birthYear: 2030, today: Self.today) == 0)
  }

  @Test func adultBoundary() {
    #expect(!Safety.isAdult(birthYear: 2008, today: Self.today))
    #expect(Safety.isAdult(birthYear: 2007, today: Self.today))
    #expect(!Safety.isAdult(birthYear: 0, today: Self.today))
  }

  @Test func adultStatusChangesOnNewYearsDay() {
    #expect(!Safety.isAdult(birthYear: 2008, today: DayKey("2026-12-31")!))
    #expect(Safety.isAdult(birthYear: 2008, today: DayKey("2027-01-01")!))
  }

  @Test func adultAgeComesFromConfig() {
    var config = CoachConfig.default
    config.adultAge = 21
    // 2026 - 2005 - 1 = 20; 2026 - 2004 - 1 = 21.
    #expect(!Safety.isAdult(birthYear: 2005, today: Self.today, config: config))
    #expect(Safety.isAdult(birthYear: 2004, today: Self.today, config: config))
  }

  @Test func bmi() throws {
    // 70 / 1.75^2 = 22.857...
    #expect(abs(try #require(Safety.bmi(weightKg: 70, heightCm: 175)) - 70 / (1.75 * 1.75)) < 1e-12)
    #expect(Safety.bmi(weightKg: 70, heightCm: 0) == nil)
    #expect(Safety.bmi(weightKg: 70, heightCm: -170) == nil)
    #expect(Safety.bmi(weightKg: 0, heightCm: 175) == nil)
    #expect(Safety.bmi(weightKg: .nan, heightCm: 175) == nil)
    #expect(Safety.bmi(weightKg: 70, heightCm: .infinity) == nil)
  }

  @Test func lowBMIPromptBelowEighteenPointFive() {
    #expect(Safety.onboardingPrompts(bmi: 18.49, medicalCondition: false) == [.lowBMI])
    #expect(Safety.onboardingPrompts(bmi: 18.5, medicalCondition: false) == [])
    #expect(Safety.onboardingPrompts(bmi: 25, medicalCondition: false) == [])
    #expect(Safety.onboardingPrompts(bmi: nil, medicalCondition: false) == [])
  }

  @Test func medicalConditionPrompt() {
    #expect(Safety.onboardingPrompts(bmi: 22, medicalCondition: true) == [.medicalCondition])
    #expect(Safety.onboardingPrompts(bmi: nil, medicalCondition: true) == [.medicalCondition])
    #expect(
      Safety.onboardingPrompts(bmi: 17, medicalCondition: true) == [.lowBMI, .medicalCondition])
  }

  @Test func lowBMIThresholdComesFromConfig() {
    var config = CoachConfig.default
    config.lowBMI = 20
    #expect(Safety.onboardingPrompts(bmi: 19, medicalCondition: false, config: config) == [.lowBMI])
  }

  @Test func doctorPromptCases() {
    #expect(
      DoctorPrompt.allCases.map(\.rawValue) == [
        "lowBMI", "medicalCondition", "unplannedLoss", "fastGain",
      ])
  }

  @Test(arguments: [true, false], ScreeningAnswer.allCases)
  func gates(isAdult: Bool, screening: ScreeningAnswer) {
    for paused in [false, true] {
      let s = SafetyState(isAdult: isAdult, screening: screening, coachingPaused: paused)
      // Under 18: logging only. No targets, coach, check-ins, waist or rate verdicts.
      #expect(s.targetsVisible == isAdult)
      #expect(s.coachVisible == isAdult)
      #expect(s.weightRateVerdictsVisible == isAdult)
      // Target changes off for minors, a positive screen, or paused coaching.
      #expect(s.targetChangesAllowed == (isAdult && screening != .yes && !paused))
      // Waist hidden for minors and after a positive screen.
      #expect(s.waistAllowed == (isAdult && screening != .yes))
      // Pause silences coach prompts and keeps logging.
      #expect(s.coachPromptsAllowed == (isAdult && !paused))
    }
  }

  @Test func positiveScreenKeepsTargetsAndCoachVisible() {
    let s = SafetyState(isAdult: true, screening: .yes, coachingPaused: false)
    #expect(s.targetsVisible)
    #expect(s.coachVisible)
    #expect(!s.targetChangesAllowed)
    #expect(!s.waistAllowed)
  }
}

import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// Onboarding rules (F01, 02 §2, 06): target proposal, the under-18 path, the screening path
/// and the imported-targets path.
@MainActor
struct OnboardingModelTests {
  private static let today = DayKey(year: 2026, month: 12, day: 6)

  private func makeAppModel() throws -> AppModel {
    try AppModel(launch: LaunchOptions(arguments: ["app", "-ui-testing", "-today", "2026-12-06"]))
  }

  /// An adult (born 1990), 180 cm, 70 kg, male, desk job lifting 3 times a week, novice.
  private func adultAnswers(_ onboarding: OnboardingModel) {
    onboarding.birthYearText = "1990"
    onboarding.setUnitSystem(.metric)
    onboarding.heightCmText = "180"
    onboarding.weightText = "70"
    onboarding.sex = .male
    onboarding.activity = .light
    onboarding.experience = .novice
  }

  private func walk(_ onboarding: OnboardingModel, through last: OnboardingStep) {
    var step = OnboardingStep.welcome
    while step != last, let next = onboarding.next(after: step) {
      onboarding.advance(from: step)
      step = next
    }
  }

  // MARK: Proposal

  @Test func adultProposalFollowsStartingTargets() throws {
    let onboarding = OnboardingModel(today: Self.today, locale: Locale(identifier: "de_AT"))
    adultAnswers(onboarding)
    #expect(onboarding.isAdult)
    #expect(onboarding.steps.contains(.targets))
    walk(onboarding, through: .targets)
    #expect(onboarding.path.last == .targets)

    let draft = try #require(onboarding.draft)
    // BMR 10*70 + 6.25*180 - 5*35 + 5 = 1655; x1.375 = 2275.6; x1.15 = 2617 -> 2600.
    let expected = StartingTargets.propose(
      BodyInputs(
        weightKg: 70, heightCm: 180, age: 35, sex: .male, activity: .light, experience: .novice))
    #expect(draft.values == expected.values)
    #expect(draft.values.calories == 2600)
    #expect(draft.values.protein == 126)
    #expect(draft.values.fat == 70)
    #expect(draft.bandMode == .kgPerWeek)
    #expect(draft.bandMin == 0.25)
    #expect(draft.bandMax == 0.50)
    // Never below the BMR estimate, rounded up to 50 (06 hard limits).
    #expect(draft.caloriesLowerBound == 1700)
    #expect(onboarding.proposal?.suggestPercentBand == false)
  }

  @Test func ageUsesTheConservativeMinimum() {
    let onboarding = OnboardingModel(today: Self.today)
    onboarding.birthYearText = "1990"
    // 2026 - 1990 - 1 = 35.
    adultAnswers(onboarding)
    #expect(onboarding.bodyInputs?.age == 35)
  }

  @Test func editsSurviveGoingBackUnlessAnswersChange() throws {
    let onboarding = OnboardingModel(today: Self.today)
    adultAnswers(onboarding)
    walk(onboarding, through: .targets)
    var draft = try #require(onboarding.draft)
    draft.setCalories(2800)
    onboarding.draft = draft

    onboarding.prepareProposal()
    #expect(onboarding.draft?.values.calories == 2800)

    onboarding.weightText = "75"
    onboarding.prepareProposal()
    #expect(onboarding.draft?.values.calories != 2800)
    #expect(onboarding.draft?.values.protein == 135)
  }

  @Test func advancedLiftersGetThePercentBandHint() {
    let onboarding = OnboardingModel(today: Self.today)
    adultAnswers(onboarding)
    onboarding.experience = .advanced
    onboarding.prepareProposal()
    #expect(onboarding.proposal?.suggestPercentBand == true)
    #expect(onboarding.draft?.bandMode == .kgPerWeek)
  }

  @Test func continueNeedsTheAnswersTargetsDependOn() {
    let onboarding = OnboardingModel(today: Self.today)
    #expect(!onboarding.canContinue(from: .age))
    onboarding.birthYearText = "19"
    #expect(!onboarding.canContinue(from: .age))
    onboarding.birthYearText = "1990"
    #expect(onboarding.canContinue(from: .age))

    #expect(!onboarding.canContinue(from: .body))
    onboarding.heightCmText = "180"
    onboarding.weightText = "70"
    #expect(!onboarding.canContinue(from: .body))
    onboarding.sex = .preferNotToSay
    #expect(onboarding.canContinue(from: .body))
    onboarding.heightCmText = "18"
    #expect(!onboarding.canContinue(from: .body))

    #expect(!onboarding.canContinue(from: .dailyLife))
    onboarding.activity = .moderate
    onboarding.experience = .intermediate
    #expect(onboarding.canContinue(from: .dailyLife))
  }

  @Test func continueWithAnAnswerMissingStaysAndSaysWhy() {
    let onboarding = OnboardingModel(today: Self.today)
    onboarding.advance(from: .welcome)
    #expect(onboarding.path == [.age])
    #expect(onboarding.missingHint(for: .age) == nil)

    onboarding.advance(from: .age)
    #expect(onboarding.path == [.age])
    #expect(onboarding.incompleteStep == .age)
    let hint = onboarding.missingHint(for: .age)
    #expect(hint == "Enter the year you were born to continue.")
    #expect(onboarding.missingHint(for: .body) == nil)

    // The hint goes as soon as the answer is there.
    onboarding.birthYearText = "1990"
    #expect(onboarding.missingHint(for: .age) == nil)
    onboarding.advance(from: .age)
    #expect(onboarding.path == [.age, .body])
    #expect(onboarding.incompleteStep == nil)
  }

  @Test func imperialAnswersAreStoredMetric() throws {
    let onboarding = OnboardingModel(today: Self.today, locale: Locale(identifier: "en_US"))
    #expect(onboarding.unitSystem == .imperial)
    onboarding.heightFeetText = "5"
    onboarding.heightInchesText = "11"
    onboarding.weightText = "154"
    let cm = try #require(onboarding.heightCm)
    let kg = try #require(onboarding.weightKg)
    #expect(abs(cm - 180.34) < 0.001)
    #expect(abs(kg - 69.853_224_98) < 0.000_001)

    onboarding.setUnitSystem(.metric)
    #expect(onboarding.heightCmText == "180")
    #expect(onboarding.weightText == "69.9")
    onboarding.setUnitSystem(.imperial)
    #expect(onboarding.heightFeetText == "5")
    #expect(onboarding.heightInchesText == "11")
  }

  // MARK: Finish (adult)

  @Test func finishWritesTargetsProfileMealsAndWeighIn() throws {
    let app = try makeAppModel()
    let today = app.today()
    let onboarding = OnboardingModel(today: today)
    onboarding.refresh(from: app.context, today: today)
    adultAnswers(onboarding)
    walk(onboarding, through: .done)
    onboarding.setScreening(.no)
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())

    let targets = TargetRepository(context: app.context).history()
    #expect(targets.count == 1)
    let set = try #require(targets.first)
    #expect(set.source == .onboarding)
    #expect(set.effectiveDayKey == today.rawValue)
    #expect(set.calories == 2600)
    #expect(set.reason == SettingsTargetReason.onboarding)

    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.birthYear == 1990)
    #expect(profile.sex == .male)
    #expect(profile.heightCm == 180)
    #expect(profile.activity == .light)
    #expect(profile.experience == .novice)
    #expect(profile.unitSystem == .metric)
    #expect(profile.screening == .no)
    #expect(profile.numbersLight == false)
    #expect(profile.coachingStartDayKey == today.rawValue)
    #expect(profile.onboardingCompletedAt != nil)
    #expect(profile.disclaimerSeenAt != nil)

    #expect(MealRepository(context: app.context).all().count == Seeder.meals.count)
    #expect(WeighInRepository(context: app.context).weighIn(on: today)?.kg == 70)
  }

  @Test func finishingTwiceWritesTargetsOnce() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    #expect(TargetRepository(context: app.context).history().count == 1)
    #expect(try app.context.fetchCount(FetchDescriptor<Profile>()) == 1)
    #expect(MealRepository(context: app.context).all().count == Seeder.meals.count)
  }

  @Test func buildOwnMealsAddsNoStarterMeals() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.mealChoice = .buildOwn
    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    #expect(MealRepository(context: app.context).all().isEmpty)
  }

  // MARK: Under 18

  @Test func underEighteenGetsNoTargetsStepAndNoTargets() throws {
    let app = try makeAppModel()
    let today = app.today()
    let onboarding = OnboardingModel(today: today)
    onboarding.birthYearText = String(today.year - 18)  // may have turned 18 this year
    #expect(!onboarding.isAdult)
    #expect(onboarding.adultFromYear == today.year + 1)
    #expect(!onboarding.steps.contains(.targets))
    #expect(onboarding.next(after: .questions) == .diet)
    // Body and daily life are optional without targets.
    #expect(onboarding.canContinue(from: .body))
    #expect(onboarding.canContinue(from: .dailyLife))

    walk(onboarding, through: .done)
    #expect(!onboarding.path.contains(.targets))
    #expect(onboarding.draft == nil)
    #expect(onboarding.comparisonCalories == nil)
    #expect(!onboarding.safety.targetsVisible)
    #expect(!onboarding.safety.coachVisible)

    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    #expect(TargetRepository(context: app.context).history().isEmpty)
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.coachingStartDayKey == nil)
    #expect(profile.onboardingCompletedAt != nil)
    #expect(!Safety.isAdult(birthYear: profile.birthYear, today: today))
  }

  @Test func lowBMIPromptIsForAdultsOnly() {
    let adult = OnboardingModel(today: Self.today)
    adultAnswers(adult)
    adult.weightText = "55"  // 55 / 1.8^2 = 17.0
    #expect(adult.pendingPrompts == [.lowBMI])

    let teen = OnboardingModel(today: Self.today)
    teen.birthYearText = "2012"
    teen.heightCmText = "180"
    teen.weightText = "55"
    #expect(teen.pendingPrompts.isEmpty)
  }

  @Test func promptsAreDismissedAndRecorded() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.weightText = "55"
    onboarding.medicalCondition = .yes
    #expect(onboarding.pendingPrompts == [.lowBMI, .medicalCondition])
    #expect(!onboarding.canContinue(from: .done))
    onboarding.dismiss(.lowBMI)
    onboarding.dismiss(.medicalCondition)
    #expect(onboarding.pendingPrompts.isEmpty)
    #expect(onboarding.canContinue(from: .done))

    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.medicalConditionReported)
    #expect(Set(profile.dismissedPrompts) == ["lowBMI", "medicalCondition"])
  }

  // MARK: Screening

  @Test func screeningYesTurnsNumbersLightOnAndTargetChangesOff() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.setScreening(.yes)
    #expect(onboarding.numbersLight)
    #expect(!onboarding.safety.targetChangesAllowed)
    #expect(onboarding.safety.targetsVisible)

    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.screening == .yes)
    #expect(profile.numbersLight)
    let safety = SettingsSafety.state(profile: profile, today: app.today())
    #expect(!safety.targetChangesAllowed)
    #expect(!safety.waistAllowed)
    // Targets still exist: the gauges need them (numbers-light hides the figures).
    #expect(TargetRepository(context: app.context).history().count == 1)
  }

  @Test func numbersLightStaysChangeableAfterAYes() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.setScreening(.yes)
    onboarding.numbersLight = false
    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.screening == .yes)
    #expect(!profile.numbersLight)
  }

  @Test func unansweredScreeningIsStoredAsSkipped() throws {
    let app = try makeAppModel()
    let onboarding = OnboardingModel(today: app.today())
    adultAnswers(onboarding)
    onboarding.prepareProposal()
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    #expect(ProfileRepository(context: app.context).current()?.screening == .skipped)
  }

  // MARK: Imported targets

  @Test func importedTargetsAndMealsAreKept() throws {
    let app = try makeAppModel()
    let today = app.today()
    let importStart = today.adding(days: -40)
    try TargetRepository(context: app.context).apply(
      .prototypeDefaults, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5,
      effective: importStart, source: .importCLI, reason: CLIImporter.targetReason)
    let oats = try #require(FoodRepository(context: app.context).search("Oats").first)
    try MealRepository(context: app.context).create(name: "Porridge", components: [(oats, 100)])
    try app.logService.recordWeighIn(
      kg: 68.4, on: today.adding(days: -2), measuredAt: app.clock.now(), source: .importCLI)
    let profile = try ProfileRepository(context: app.context).ensure()
    profile.coachingStartDayKey = importStart.rawValue
    try app.context.save()

    let onboarding = OnboardingModel(today: today)
    onboarding.refresh(from: app.context, today: today)
    #expect(onboarding.hasImportedTargets)
    #expect(onboarding.existingMealCount == 1)
    #expect(onboarding.weightText == "68.4")
    #expect(onboarding.comparisonCalories == nil)  // age not asked yet

    // Age and screening are still asked.
    onboarding.birthYearText = "1990"
    // Meals already exist, so the tastes questions (which only choose preset meals) are skipped.
    #expect(onboarding.steps == OnboardingStep.allCases.filter { $0 != .tastes })
    #expect(!onboarding.needsProposal)
    #expect(onboarding.comparisonCalories == 3200)
    onboarding.heightCmText = "180"
    #expect(onboarding.canContinue(from: .body))
    #expect(onboarding.canContinue(from: .dailyLife))
    onboarding.setScreening(.no)
    walk(onboarding, through: .done)
    #expect(onboarding.draft == nil)

    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    let history = TargetRepository(context: app.context).history()
    #expect(history.count == 1)
    #expect(history.first?.source == .importCLI)
    #expect(history.first?.values == .prototypeDefaults)
    #expect(MealRepository(context: app.context).all().map(\.name) == ["Porridge"])
    let saved = try #require(ProfileRepository(context: app.context).current())
    #expect(saved.coachingStartDayKey == importStart.rawValue)
    #expect(saved.birthYear == 1990)
    #expect(saved.screening == .no)
    #expect(saved.onboardingCompletedAt != nil)
    // The imported weigh-in from two days ago pre-filled the field but is not today's (C5).
    #expect(WeighInRepository(context: app.context).weighIn(on: today) == nil)
  }

  // MARK: Pre-filled weight (C5)

  @Test func anOldWeighInIsAHintNotAPrefill() throws {
    let app = try makeAppModel()
    let today = app.today()
    let old = today.adding(days: -(OnboardingModel.prefillMaxAgeDays + 1))
    try app.logService.recordWeighIn(kg: 72.4, on: old, measuredAt: app.clock.now())

    let onboarding = OnboardingModel(today: today)
    onboarding.refresh(from: app.context, today: today)
    #expect(onboarding.weightText.isEmpty)
    #expect(onboarding.olderWeighIn == OnboardingModel.StoredWeighIn(kg: 72.4, day: old))
    #expect(!onboarding.recordsWeighIn)

    // Typing a weight records it as today's weigh-in.
    adultAnswers(onboarding)
    #expect(onboarding.recordsWeighIn)
    walk(onboarding, through: .done)
    onboarding.setScreening(.no)
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    #expect(WeighInRepository(context: app.context).weighIn(on: today)?.kg == 70)
    #expect(WeighInRepository(context: app.context).weighIn(on: old)?.kg == 72.4)
  }

  @Test func aRecentWeighInPrefillsButIsNotSavedAsToday() throws {
    let app = try makeAppModel()
    let today = app.today()
    let recent = today.adding(days: -OnboardingModel.prefillMaxAgeDays)
    try app.logService.recordWeighIn(kg: 71.2, on: recent, measuredAt: app.clock.now())

    let onboarding = OnboardingModel(today: today)
    onboarding.refresh(from: app.context, today: today)
    #expect(onboarding.weightText == "71.2")
    #expect(onboarding.olderWeighIn == nil)
    #expect(!onboarding.recordsWeighIn)
    // Switching units keeps it a pre-fill.
    onboarding.setUnitSystem(.imperial)
    #expect(!onboarding.recordsWeighIn)
    onboarding.setUnitSystem(.metric)
    #expect(!onboarding.recordsWeighIn)

    onboarding.birthYearText = "1990"
    onboarding.heightCmText = "180"
    onboarding.sex = .male
    onboarding.activity = .light
    onboarding.experience = .novice
    walk(onboarding, through: .done)
    onboarding.setScreening(.no)
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    // The proposal used the pre-filled weight; no weigh-in was invented for today.
    #expect(TargetRepository(context: app.context).history().count == 1)
    #expect(WeighInRepository(context: app.context).weighIn(on: today) == nil)
  }

  @Test func anEditedPrefillIsSavedAsToday() throws {
    let app = try makeAppModel()
    let today = app.today()
    try app.logService.recordWeighIn(
      kg: 71.2, on: today.adding(days: -1), measuredAt: app.clock.now())
    let onboarding = OnboardingModel(today: today)
    onboarding.refresh(from: app.context, today: today)
    #expect(onboarding.weightText == "71.2")
    onboarding.weightText = "71.6"
    #expect(onboarding.recordsWeighIn)
    // A later refresh keeps what the person typed.
    onboarding.refresh(from: app.context, today: today)
    #expect(onboarding.weightText == "71.6")
  }

  @Test func todaysWeighInPrefillsAndStaysAsItIs() throws {
    let app = try makeAppModel()
    let today = app.today()
    try app.logService.recordWeighIn(kg: 69.8, on: today, measuredAt: app.clock.now())
    let onboarding = OnboardingModel(today: today)
    onboarding.refresh(from: app.context, today: today)
    #expect(onboarding.weightText == "69.8")
    #expect(onboarding.recordsWeighIn)
    adultAnswers(onboarding)
    onboarding.weightText = "69.8"
    walk(onboarding, through: .done)
    onboarding.setScreening(.no)
    try onboarding.finish(context: app.context, logService: app.logService, now: app.clock.now())
    #expect(WeighInRepository(context: app.context).weighIn(on: today)?.kg == 69.8)
  }

  @Test func theOlderWeighInHintNamesWeightAndDay() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let hint = OnboardingBodyStep.lastWeighInHint(
      kg: 72.4, day: DayKey(year: 2026, month: 10, day: 3), unitSystem: .metric,
      calendar: calendar, locale: Locale(identifier: "en_GB"))
    #expect(hint.hasPrefix("Last weigh-in: 72.4"))
    #expect(hint.contains("kg"))
    #expect(hint.contains("3 Oct"))
  }

  // MARK: Meals summary

  @Test func starterMealsAddUpToThePrototypeTotal() throws {
    let app = try makeAppModel()
    let total = OnboardingMealsSummary.starterMeals(in: app.context)
    // 02 §1 parity: all five seed meals are 2545.64 kcal and 172.76 g protein.
    #expect(abs(total.kcal - 2545.64) < 0.01)
    #expect(abs(total.protein - 172.76) < 0.01)
    let fromSeed = OnboardingMealsSummary.starterMeals { _ in nil }
    #expect(abs(fromSeed.kcal - total.kcal) < 0.000_001)

    try Seeder.addStarterMeals(app.context)
    let existing = OnboardingMealsSummary.existingMeals(in: app.context)
    #expect(abs(existing.kcal - total.kcal) < 0.01)
  }

  @Test func numbersLightSummaryUsesWords() {
    let text = OnboardingMealsSummary.shareDescription(2546, of: 3200)
    let hasDigits = text.contains { $0.isNumber }
    #expect(!hasDigits)
  }
}

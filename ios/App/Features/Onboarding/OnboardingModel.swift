import Foundation
import GainCore
import GainData
import Observation
import SwiftData

/// The steps of onboarding (03 Onboarding). Welcome is the root; the others are pushed.
/// `diet` and `tastes` are the food questionnaire: what to leave out, then what the person likes.
enum OnboardingStep: String, Hashable, CaseIterable {
  case welcome, age, body, dailyLife, questions, targets, diet, tastes, meals, done
}

/// The meals step: what to do about meals. `picked` adds the preset meals chosen from the food
/// questionnaire; `starter` adds the prototype's five meals.
enum OnboardingMealChoice: String, CaseIterable {
  case picked, starter, buildOwn, later
}

enum OnboardingError: Error, Equatable {
  case incomplete
}

/// Onboarding state and rules, kept apart from the views so they can be tested (F01, 06).
///
/// - Age is asked for everyone and is conservative (`Safety.isAdult`). If the person may be
///   under 18, there are no targets: the targets step is skipped and nothing is written.
/// - The screening question is optional. "Yes" turns numbers-light on (changeable); target
///   changes are then off through `SafetyState`.
/// - After a CLI import that created targets or meals, those are kept instead of proposing new
///   ones (02 §2: imported users keep their targets and band exactly).
/// - Nothing is written until `finish`, which writes targets, meals, the first weigh-in and the
///   profile, and sets `onboardingCompletedAt` last.
@Observable
@MainActor
final class OnboardingModel {
  /// The day onboarding runs on (the app's clock and day-start hour).
  private(set) var today: DayKey
  /// Pushed steps after Welcome.
  var path: [OnboardingStep] = []

  // MARK: Answers

  var birthYearText = ""
  private(set) var unitSystem: UnitSystem
  var heightCmText = ""
  var heightFeetText = ""
  var heightInchesText = ""
  var weightText = ""
  var sex: SexOption?
  var activity: ActivityLevel?
  var experience: TrainingExperience?
  private(set) var screening: ScreeningAnswer = .unanswered
  var medicalCondition: ScreeningAnswer = .unanswered
  var numbersLight = false
  var mealChoice: OnboardingMealChoice = .starter {
    didSet { if oldValue != mealChoice { mealChoiceTouched = true } }
  }
  /// Set when the person picked a meals option themselves, so answering the food questionnaire
  /// never overrides their choice.
  private var mealChoiceTouched = false
  /// Food questionnaire: foods to leave out, ingredients and meals the person likes.
  private(set) var restrictions: Set<DietaryRestriction> = []
  private(set) var favouriteIngredients: Set<FavouriteIngredient> = []
  private(set) var favouriteMealIDs: Set<String> = []
  /// Targets step: figures stay hidden in numbers-light mode until the person asks.
  var revealNumbers = false
  /// The proposal, as edited. Nil until the targets step is reached.
  var draft: SettingsTargetDraft?
  /// Doctor prompts the person has dismissed (recorded in `Profile.dismissedPrompts`).
  private(set) var dismissedPrompts: [DoctorPrompt] = []

  // MARK: From the store

  /// Targets created by a CLI import before or during onboarding.
  private(set) var importedTarget: TargetSnapshot?
  /// Meals that already exist (a CLI import).
  private(set) var existingMealCount = 0
  /// The latest weigh-in, when it is too old to pre-fill the weight field: shown as a hint.
  private(set) var olderWeighIn: StoredWeighIn?
  /// The weight text pre-filled from a stored weigh-in, and whether that weigh-in is today's.
  /// A pre-filled weight is only recorded as today's weigh-in if the person changed it.
  private var prefill: (text: String, isToday: Bool)?

  /// A stored weigh-in as plain values.
  struct StoredWeighIn: Hashable {
    var kg: Double
    var day: DayKey
  }

  /// Targets as plain values, so the model never holds a SwiftData object.
  struct TargetSnapshot: Hashable {
    var values: TargetValues
    var bandMode: BandMode
    var bandMin: Double
    var bandMax: Double
  }

  /// The inputs the current draft was proposed from; a new proposal replaces edits only when
  /// these change.
  private var draftInputs: BodyInputs?
  /// Set once targets are written, so retrying a failed finish never writes them twice.
  private var targetsWritten = false

  static let heightRangeCm: ClosedRange<Double> = 100...250
  /// A weigh-in pre-fills the weight field only if it is at most this many days old; an older
  /// one is shown as a hint instead, so an old weight is never saved as today's.
  static let prefillMaxAgeDays = 3
  static let oldestAge = 110

  init(today: DayKey, locale: Locale = .autoupdatingCurrent) {
    self.today = today
    self.unitSystem = locale.measurementSystem == .us ? .imperial : .metric
  }

  /// Reads what a CLI import (or an earlier, interrupted onboarding) left in the store.
  func refresh(from context: ModelContext, today: DayKey) {
    self.today = today
    let targets = TargetRepository(context: context)
    if let set = targets.active(on: today) ?? targets.history().first {
      importedTarget = TargetSnapshot(
        values: set.values, bandMode: set.bandMode, bandMin: set.bandMin, bandMax: set.bandMax)
    } else {
      importedTarget = nil
    }
    existingMealCount = MealRepository(context: context).all().count
    refreshWeight(from: WeighInRepository(context: context))
    if let profile = ProfileRepository(context: context).current() {
      if heightCmText.isEmpty, heightFeetText.isEmpty, profile.heightCm > 0 {
        setHeight(cm: profile.heightCm)
      }
    }
  }

  /// Pre-fills the weight from a recent weigh-in (on or after `today - prefillMaxAgeDays`), or
  /// keeps the latest older one as a hint. Never replaces what the person typed.
  private func refreshWeight(from weighIns: WeighInRepository) {
    let recent = weighIns.all(from: today.adding(days: -Self.prefillMaxAgeDays), through: today)
      .last
    if let recent, let day = DayKey(recent.dayKey) {
      olderWeighIn = nil
      if weightText.isEmpty || weightText == prefill?.text {
        setWeight(kg: recent.kg)
        prefill = (weightText, day == today)
      }
      return
    }
    if let latest = weighIns.latest(), let day = DayKey(latest.dayKey), day < today {
      olderWeighIn = StoredWeighIn(kg: latest.kg, day: day)
    } else {
      olderWeighIn = nil
    }
    if let prefill, weightText == prefill.text {
      weightText = ""
      self.prefill = nil
    }
  }

  /// Whether `finish` records the weight as today's weigh-in: the person typed it, or it came
  /// from today's weigh-in (which recording leaves as it is).
  var recordsWeighIn: Bool {
    guard weightKg != nil else { return false }
    guard let prefill, weightText == prefill.text else { return true }
    return prefill.isToday
  }

  // MARK: Derived answers

  var birthYear: Int? {
    guard let year = SettingsNumberParser.int(birthYearText) else { return nil }
    guard ((today.year - Self.oldestAge)...today.year).contains(year) else { return nil }
    return year
  }

  var isAdult: Bool {
    birthYear.map { Safety.isAdult(birthYear: $0, today: today) } ?? false
  }

  /// The year from which the person is certainly 18, for the kind under-18 explanation.
  var adultFromYear: Int? {
    birthYear.map { SettingsSafety.adultFromYear(birthYear: $0) }
  }

  var heightCm: Double? {
    let cm: Double?
    switch unitSystem {
    case .metric:
      cm = SettingsNumberParser.double(heightCmText)
    case .imperial:
      guard let feet = SettingsNumberParser.int(heightFeetText) else { return nil }
      let inches = heightInchesText.isEmpty ? 0 : SettingsNumberParser.double(heightInchesText)
      guard let inches, (0..<12).contains(inches) else { return nil }
      cm = Units.cm(feet: feet, inches: inches)
    }
    guard let cm, Self.heightRangeCm.contains(cm) else { return nil }
    return cm
  }

  var weightKg: Double? {
    guard let value = SettingsNumberParser.double(weightText) else { return nil }
    let kg = unitSystem == .metric ? value : Units.kg(fromPounds: value)
    guard LogService.weightRangeKg.contains(kg) else { return nil }
    return kg
  }

  var hasImportedTargets: Bool { importedTarget != nil }

  /// Whether onboarding proposes new targets: adults without imported targets.
  var needsProposal: Bool { isAdult && !hasImportedTargets }

  var safety: SafetyState {
    SafetyState(isAdult: isAdult, screening: screening, coachingPaused: false)
  }

  var bodyInputs: BodyInputs? {
    guard let birthYear, let heightCm, let weightKg, let sex, let activity, let experience else {
      return nil
    }
    return BodyInputs(
      weightKg: weightKg, heightCm: heightCm,
      age: Safety.minimumAge(birthYear: birthYear, today: today), sex: sex, activity: activity,
      experience: experience)
  }

  // MARK: Steps

  /// The steps in order. Under 18 there is no targets step (06). There is no tastes step when
  /// meals already exist (a CLI import keeps its meals), as nothing would use the answers.
  var steps: [OnboardingStep] {
    OnboardingStep.allCases.filter { step in
      switch step {
      case .targets: isAdult
      case .tastes: existingMealCount == 0
      default: true
      }
    }
  }

  func next(after step: OnboardingStep) -> OnboardingStep? {
    let order = steps
    guard let index = order.firstIndex(of: step), index + 1 < order.count else { return nil }
    return order[index + 1]
  }

  func canContinue(from step: OnboardingStep) -> Bool {
    switch step {
    case .welcome, .questions, .diet, .tastes, .meals:
      return true
    case .age:
      return birthYear != nil
    case .body:
      if needsProposal {
        return heightCm != nil && weightKg != nil && sex != nil
      }
      let heightOK =
        unitSystem == .metric
        ? heightCmText.isEmpty || heightCm != nil
        : (heightFeetText.isEmpty && heightInchesText.isEmpty) || heightCm != nil
      return heightOK && (weightText.isEmpty || weightKg != nil)
    case .dailyLife:
      return !needsProposal || (activity != nil && experience != nil)
    case .targets:
      return !needsProposal || draft != nil
    case .done:
      return pendingPrompts.isEmpty
    }
  }

  /// The step whose Continue was pressed with an answer missing, until it moves on.
  private(set) var incompleteStep: OnboardingStep?

  /// Moves to the step after `step`, preparing the targets proposal when it comes next. With an
  /// answer missing it stays, and `missingHint(for:)` says what is needed.
  func advance(from step: OnboardingStep) {
    guard canContinue(from: step) else {
      incompleteStep = step
      return
    }
    incompleteStep = nil
    guard let next = next(after: step) else { return }
    if next == .targets {
      prepareProposal()
    }
    if next == .meals { chooseDefaultMeals() }
    path.append(next)
  }

  /// What `step` still needs, once Continue was pressed there; nil when nothing is missing.
  func missingHint(for step: OnboardingStep) -> String? {
    guard incompleteStep == step, !canContinue(from: step) else { return nil }
    switch step {
    case .age:
      return String(
        localized: "Enter the year you were born to continue.",
        comment: "Onboarding: Continue pressed without a valid year of birth.")
    case .body where needsProposal:
      return String(
        localized: "Enter your height, weight and sex to continue.",
        comment: "Onboarding: Continue pressed with body answers missing.")
    case .body:
      return String(
        localized: "Check the height and weight, or leave them empty, to continue.",
        comment: "Onboarding: Continue pressed with a height or weight out of range.")
    case .dailyLife:
      return String(
        localized: "Choose your daily life and training experience to continue.",
        comment: "Onboarding: Continue pressed with daily-life answers missing.")
    case .targets:
      return String(
        localized: "Go back and check your answers to continue.",
        comment: "Onboarding: Continue pressed before targets could be proposed.")
    case .welcome, .questions, .diet, .tastes, .meals, .done:
      return nil
    }
  }

  /// Proposes starting targets from the answers (02 §2). Keeps the person's edits unless the
  /// answers changed since the last proposal.
  func prepareProposal() {
    guard needsProposal, let inputs = bodyInputs else {
      if !needsProposal { draft = nil }
      return
    }
    guard inputs != draftInputs || draft == nil else { return }
    draft = SettingsTargetDraft(
      proposal: StartingTargets.propose(inputs), weightKg: inputs.weightKg)
    draftInputs = inputs
  }

  /// The proposal behind the draft, for the one-line reasons.
  var proposal: TargetProposal? {
    draftInputs.map { StartingTargets.propose($0) }
  }

  /// The calorie target meals are compared with: the edited proposal or imported targets.
  var comparisonCalories: Double? {
    guard isAdult else { return nil }
    return importedTarget?.values.calories ?? draft?.values.calories
  }

  // MARK: Answers with consequences

  /// Sets the screening answer. "Yes" turns numbers-light on; the person can turn it off.
  func setScreening(_ answer: ScreeningAnswer) {
    screening = answer
    if answer == .yes {
      numbersLight = true
    }
  }

  /// Switches units and converts what was already typed.
  func setUnitSystem(_ system: UnitSystem) {
    guard system != unitSystem else { return }
    let cm = heightCm
    let kg = weightKg
    let wasPrefilled = prefill.map { weightText == $0.text } ?? false
    unitSystem = system
    if let cm { setHeight(cm: cm) }
    if let kg { setWeight(kg: kg) }
    // The converted text still shows the stored weigh-in, not a typed weight.
    if wasPrefilled, let isToday = prefill?.isToday { prefill = (weightText, isToday) }
  }

  private func setHeight(cm: Double) {
    switch unitSystem {
    case .metric:
      heightCmText = String(Int(cm.rounded()))
    case .imperial:
      let parts = Units.feetInches(fromCm: cm)
      var feet = parts.feet
      var inches = parts.inches.rounded()
      if inches >= 12 {
        feet += 1
        inches = 0
      }
      heightFeetText = String(feet)
      heightInchesText = String(Int(inches))
    }
  }

  private func setWeight(kg: Double) {
    let value = unitSystem == .metric ? kg : Units.pounds(fromKg: kg)
    weightText = SettingsNumberParser.text(value)
  }

  // MARK: Food questionnaire

  var preferences: FoodPreferences {
    FoodPreferences(
      restrictions: restrictions, favouriteIngredients: favouriteIngredients,
      favouriteMealIDs: favouriteMealIDs)
  }

  /// Traits ruled out by the restrictions chosen so far.
  var excludedTraits: Set<FoodTrait> { preferences.excludedTraits }

  /// The preset meals and batch recipes picked from the answers, for the meals step.
  var suggestion: PresetSuggestion {
    PresetPlanner.suggest(preferences, calorieTarget: comparisonCalories)
  }

  /// Ingredients the person can still choose as favourites: those with at least one meal or
  /// batch that fits the restrictions.
  var availableIngredients: [FavouriteIngredient] {
    PresetPlanner.availableIngredients(excluding: excludedTraits)
  }

  /// Meals that fit the restrictions, for the favourite-meals list, by slot.
  func selectableMeals(in slot: MealSlot) -> [PresetMeal] {
    PresetPlanner.allowedMeals(excluding: excludedTraits).filter { $0.slot == slot }
  }

  /// Turns a restriction on or off. Eating patterns replace one another (vegan, vegetarian and
  /// pescatarian), and favourites that no longer fit are dropped.
  func toggle(_ restriction: DietaryRestriction) {
    if restrictions.contains(restriction) {
      restrictions.remove(restriction)
    } else {
      if restriction.isEatingPattern {
        restrictions = restrictions.filter { !$0.isEatingPattern }
      }
      restrictions.insert(restriction)
    }
    pruneFavourites()
  }

  func clearRestrictions() {
    restrictions = []
    pruneFavourites()
  }

  func toggle(_ ingredient: FavouriteIngredient) {
    if favouriteIngredients.contains(ingredient) {
      favouriteIngredients.remove(ingredient)
    } else {
      favouriteIngredients.insert(ingredient)
    }
  }

  func toggleFavouriteMeal(_ id: String) {
    if favouriteMealIDs.contains(id) {
      favouriteMealIDs.remove(id)
    } else if PresetCatalog.meal(id: id)?.isAllowed(excluding: excludedTraits) == true {
      favouriteMealIDs.insert(id)
    }
  }

  /// Whether the five starter meals contain a food the person leaves out.
  var starterMealsConflict: Bool {
    let excluded = excludedTraits
    guard !excluded.isEmpty else { return false }
    return Seeder.meals.contains { meal in
      !PresetCatalog.traits(
        of: meal.components.map { PresetComponent(food: $0.food, quantity: $0.quantity) }
      ).isDisjoint(with: excluded)
    }
  }

  /// The food questionnaire's own choices become the default meals option, unless the person
  /// already picked one. With restrictions the starter meals may conflict, so they are never
  /// the default then.
  private func chooseDefaultMeals() {
    guard !mealChoiceTouched, existingMealCount == 0 else { return }
    let answered = !preferences.isEmpty
    let wanted: OnboardingMealChoice = (answered || starterMealsConflict) ? .picked : .starter
    if mealChoice != wanted {
      mealChoice = wanted
      mealChoiceTouched = false
    }
  }

  private func pruneFavourites() {
    let available = Set(availableIngredients)
    favouriteIngredients = favouriteIngredients.intersection(available)
    let excluded = excludedTraits
    favouriteMealIDs = favouriteMealIDs.filter {
      PresetCatalog.meal(id: $0)?.isAllowed(excluding: excluded) == true
    }
    if starterMealsConflict, mealChoice == .starter { mealChoice = .picked }
  }

  // MARK: Doctor prompts

  /// Prompts to show before first use (06): low BMI (adults only: the adult cut-off does not
  /// apply to teenagers) and a reported medical condition. Dismissed ones are left out.
  var pendingPrompts: [DoctorPrompt] {
    let bmi: Double? =
      isAdult
      ? weightKg.flatMap { kg in heightCm.flatMap { Safety.bmi(weightKg: kg, heightCm: $0) } }
      : nil
    return Safety.onboardingPrompts(bmi: bmi, medicalCondition: medicalCondition == .yes)
      .filter { !dismissedPrompts.contains($0) }
  }

  func dismiss(_ prompt: DoctorPrompt) {
    guard !dismissedPrompts.contains(prompt) else { return }
    dismissedPrompts.append(prompt)
  }

  // MARK: Finish

  /// Writes everything and marks onboarding complete. Safe to call again after a failure.
  ///
  /// Order: targets, starter meals, the first weigh-in, then the profile with
  /// `onboardingCompletedAt`, so a failure never leaves a completed onboarding without targets.
  func finish(context: ModelContext, logService: LogService, now: Date) throws {
    guard let birthYear else { throw OnboardingError.incomplete }
    let adult = isAdult
    if needsProposal {
      prepareProposal()
      guard draft != nil else { throw OnboardingError.incomplete }
    }

    if adult, !hasImportedTargets, !targetsWritten, let draft {
      try TargetRepository(context: context).apply(
        draft.values, bandMode: draft.bandMode, bandMin: draft.bandMin, bandMax: draft.bandMax,
        effective: today, source: .onboarding, reason: SettingsTargetReason.onboarding)
      targetsWritten = true
    }

    if existingMealCount == 0 {
      switch mealChoice {
      case .starter where !starterMealsConflict:
        try Seeder.addStarterMeals(context)
      case .picked:
        try PresetInstaller.install(suggestion, in: context)
      default:
        break
      }
    }
    if !restrictions.isEmpty {
      try PresetInstaller.tagSeedFoods(in: context)
    }

    // An old pre-filled weight is not today's weigh-in (C5); a typed one is.
    if recordsWeighIn, let kg = weightKg,
      WeighInRepository(context: context).weighIn(on: today) == nil
    {
      try logService.recordWeighIn(kg: kg, on: today, measuredAt: now, source: .manual)
    }

    let profile = try ProfileRepository(context: context).ensure()
    profile.birthYear = birthYear
    profile.sex = sex ?? .preferNotToSay
    if let heightCm { profile.heightCm = heightCm }
    if let activity { profile.activity = activity }
    if let experience { profile.experience = experience }
    profile.unitSystem = unitSystem
    SettingsSafety.applyScreening(screening == .unanswered ? .skipped : screening, to: profile)
    profile.numbersLight = numbersLight
    if !restrictions.isEmpty {
      // "Never suggest": the coach leaves these out too (02 §6).
      let merged = Set(profile.exclusions).union(PresetInstaller.categories(for: excludedTraits))
      profile.exclusions = merged.sorted()
    }
    profile.medicalConditionReported = medicalCondition == .yes
    if adult, profile.coachingStartDayKey == nil {
      profile.coachingStartDayKey = today.rawValue
    }
    for prompt in dismissedPrompts where !profile.dismissedPrompts.contains(prompt.rawValue) {
      profile.dismissedPrompts.append(prompt.rawValue)
    }
    if profile.disclaimerSeenAt == nil {
      profile.disclaimerSeenAt = now
    }
    profile.onboardingCompletedAt = now
    do {
      try context.save()
    } catch {
      context.rollback()
      throw error
    }
    CrossProcessSignal.post()
  }
}

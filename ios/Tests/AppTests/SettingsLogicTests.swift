import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// Settings rules: target editing, manual changes with history, delete all data, backup copy
/// and the screening consequences (02 §2, §4; 06; F25).
@MainActor
struct SettingsLogicTests {
  private func makeAppModel(_ extra: [String] = []) throws -> AppModel {
    try AppModel(
      launch: LaunchOptions(arguments: ["app", "-ui-testing", "-today", "2026-12-06"] + extra))
  }

  private func prototypeDraft(bmr: Double? = 1655) -> SettingsTargetDraft {
    SettingsTargetDraft(
      values: .prototypeDefaults, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, bmr: bmr)
  }

  // MARK: Target draft

  @Test func caloriesMoveWithTheirRange() {
    var draft = prototypeDraft()
    draft.setCalories(3450)
    #expect(draft.values.calories == 3450)
    #expect(draft.values.caloriesMin == 3350)
    #expect(draft.values.caloriesMax == 3650)
    // Protein and fat stay; carbs re-derive.
    #expect(draft.values.protein == 155)
    #expect(draft.values.fat == 95)
    #expect(draft.values.carbs == Nutrition.carbsTarget(calories: 3450, protein: 155, fat: 95))
  }

  @Test func caloriesNeverGoBelowTheBMREstimate() {
    var draft = prototypeDraft(bmr: 1655)
    #expect(draft.caloriesLowerBound == 1700)
    draft.setCalories(1000)
    #expect(draft.values.calories == 1700)
    #expect(SettingsTargetDraft.caloriesFloor(bmr: nil) == 1200)
    #expect(SettingsTargetDraft.caloriesFloor(bmr: 1700) == 1700)
  }

  @Test func aStoredTargetBelowTheFloorIsKeptButNotLowered() {
    var low = TargetValues.prototypeDefaults
    low.calories = 1500
    low.caloriesMin = 1400
    low.caloriesMax = 1700
    var draft = SettingsTargetDraft(
      values: low, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, bmr: 1655)
    #expect(draft.caloriesLowerBound == 1500)
    draft.setCalories(1450)
    #expect(draft.values.calories == 1500)
  }

  @Test func rangeBoundsNeverCrossTheirTarget() {
    var draft = prototypeDraft()
    draft.setCaloriesMin(3300)
    #expect(draft.values.caloriesMin == 3200)
    draft.setCaloriesMax(3000)
    #expect(draft.values.caloriesMax == 3200)
    draft.setProteinMin(170)
    #expect(draft.values.proteinMin == 155)
    draft.setFatMax(50)
    #expect(draft.values.fatMax == 95)
    // The range moves with the target and is cut at zero; the upper bound never drops below
    // the target (the maximum was pinned to the old target, 95, so it follows to 10).
    draft.setFat(10)
    #expect(draft.values.fat == 10)
    #expect(draft.values.fatMin == 0)
    #expect(draft.values.fatMax == 10)
    draft = prototypeDraft()
    draft.setFat(10)
    #expect(draft.values.fatMax == 25)
  }

  @Test func bandModeResetsToItsDefaultsAndStaysExact() {
    var draft = prototypeDraft()
    draft.setBandMax(0.5 + 0.05)
    #expect(draft.bandMax == 0.55)
    draft.setBandMode(.percentPerWeek)
    #expect(draft.bandMode == .percentPerWeek)
    #expect(draft.bandMin == CoachConfig.default.bandPercentMin)
    #expect(draft.bandMax == CoachConfig.default.bandPercentMax)
    draft.setBandMin(0.9)
    #expect(draft.bandMin == 0.5)
    draft.setBandMin(0.1 + 0.2)
    #expect(draft.bandMin == 0.3)
  }

  // MARK: Target limits (S3, S4, C10)

  /// 70 kg, 180 cm, 35, male, desk job lifting 3 times a week, novice: BMR 1655, maintenance
  /// 2275.6, proposal 2600 (2500 to 2800), fat 70 (55 to 85).
  private static let inputs70 = BodyInputs(
    weightKg: 70, heightCm: 180, age: 35, sex: .male, activity: .light, experience: .novice)

  @Test func theCalorieMinimumHasTheSameFloorAsTheTarget() {
    var draft = prototypeDraft(bmr: 1655)
    #expect(draft.caloriesMinRange.lowerBound == 1700)
    draft.setCaloriesMin(0)
    #expect(draft.values.caloriesMin == 1700)
    // Moving the target down never pushes its minimum under the floor.
    draft = prototypeDraft(bmr: 1655)
    draft.setCalories(1700)
    #expect(draft.values.calories == 1700)
    #expect(draft.values.caloriesMin == 1700)
  }

  @Test func aStoredLowerCalorieMinimumStaysReachable() {
    var low = TargetValues.prototypeDefaults
    low.calories = 1500
    low.caloriesMin = 1400
    low.caloriesMax = 1700
    var draft = SettingsTargetDraft(
      values: low, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, bmr: 1655)
    #expect(draft.caloriesMinRange == 1400...1500)
    draft.setCaloriesMin(1000)
    #expect(draft.values.caloriesMin == 1400)
  }

  @Test func caloriesStopAtMaintenancePlus800() throws {
    var draft = SettingsTargetDraft(
      proposal: StartingTargets.propose(Self.inputs70), weightKg: 70)
    // 2275.6 + 800 = 3075.6, rounded down to 3050.
    #expect(SettingsTargetDraft.caloriesCeiling(maintenance: 2275.6) == 3050)
    #expect(draft.caloriesRange.upperBound == 3050)
    draft.setCalories(4000)
    #expect(draft.values.calories == 3050)
    #expect(draft.values.caloriesMax == 3050)
    draft.setCaloriesMax(5000)
    #expect(draft.values.caloriesMax == 3050)
    // Without an estimate the general upper bound applies.
    #expect(SettingsTargetDraft.caloriesCeiling(maintenance: nil) == 8000)
    #expect(prototypeDraft().caloriesRange.upperBound == 8000)
  }

  @Test func storedCaloriesAboveTheCeilingAreKeptButNotRaised() {
    var draft = SettingsTargetDraft(
      values: .prototypeDefaults, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, bmr: 1655,
      maintenance: 2275.6, weightKg: 70)
    #expect(draft.values.calories == 3200)
    #expect(draft.values.caloriesMax == 3400)
    draft.setCalories(3500)
    #expect(draft.values.calories == 3200)
    draft.setCaloriesMax(3600)
    #expect(draft.values.caloriesMax == 3400)
    draft.setCalories(3100)
    #expect(draft.values.calories == 3100)
    #expect(draft.values.caloriesMax == 3300)
  }

  @Test func maintenanceNeedsEveryInput() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let profile = try #require(ProfileRepository(context: app.context).current())
    let today = app.today()
    #expect(SettingsTargetDraft.maintenance(profile: profile, weightKg: nil, today: today) == nil)
    let bmr = try #require(SettingsTargetDraft.bmr(profile: profile, weightKg: 70, today: today))
    #expect(
      SettingsTargetDraft.maintenance(profile: profile, weightKg: 70, today: today)
        == StartingTargets.maintenance(bmr: bmr, activity: profile.activity))
  }

  @Test func fatMaximumWidensUpTo1point5GramsPerKilogram() {
    var draft = SettingsTargetDraft(
      proposal: StartingTargets.propose(Self.inputs70), weightKg: 70)
    #expect(draft.values.fat == 70)
    #expect(draft.values.fatMax == 85)
    #expect(draft.fatMaxRange == 70...105)
    draft.setFatMax(600)
    #expect(draft.values.fatMax == 105)
    // Raising the target moves the maximum with it, up to the cap.
    draft.setFat(100)
    #expect(draft.values.fatMax == 105)
    // A target above the cap is its own maximum.
    draft.setFat(120)
    #expect(draft.values.fatMax == 120)
    #expect(draft.fatMaxRange == 120...120)
    // Unknown weight: the general gram bound.
    #expect(prototypeDraft().fatMaxRange.upperBound == 600)
    // A stored wider maximum is kept.
    let stored = SettingsTargetDraft(
      values: .prototypeDefaults, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, bmr: nil,
      weightKg: 60)
    #expect(stored.fatMaxRange.upperBound == 110)
  }

  @Test func bandMaximumStaysBelowTheFastGainThreshold() {
    let threshold = CoachConfig.default.fastGainKgPerWeek
    #expect(SettingsTargetDraft.bandMaxLimit(mode: .kgPerWeek, weightKg: nil) == 0.95)
    #expect(SettingsTargetDraft.bandMaxLimit(mode: .kgPerWeek, weightKg: nil) < threshold)
    var draft = prototypeDraft()
    draft.setBandMax(1.0)
    #expect(draft.bandMax == 0.95)
    draft.setBandMax(5)
    #expect(draft.bandMax == 0.95)

    // Percent of body weight: 120 kg x 0.80 % = 0.96 kg; 0.85 % would be 1.02 kg.
    #expect(SettingsTargetDraft.bandMaxLimit(mode: .percentPerWeek, weightKg: 120) == 0.8)
    // Exactly at the threshold is not allowed: 250 kg x 0.40 % = 1.0 kg.
    #expect(SettingsTargetDraft.bandMaxLimit(mode: .percentPerWeek, weightKg: 250) == 0.35)
    #expect(SettingsTargetDraft.bandMaxLimit(mode: .percentPerWeek, weightKg: 70) == 1.0)
    #expect(SettingsTargetDraft.bandMaxLimit(mode: .percentPerWeek, weightKg: nil) == 1.0)
    for kg in stride(from: 40.0, through: 300, by: 7.5) {
      let percent = SettingsTargetDraft.bandMaxLimit(mode: .percentPerWeek, weightKg: kg)
      #expect(percent * kg / 100 < threshold)
    }

    // A heavy person's default percent band is lowered to fit.
    var heavy = SettingsTargetDraft(
      values: .prototypeDefaults, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, bmr: nil,
      weightKg: 250)
    heavy.setBandMode(.percentPerWeek)
    #expect(heavy.bandMax == 0.35)
    #expect(heavy.bandMin == 0.25)
    heavy.setBandMax(0.5)
    #expect(heavy.bandMax == 0.35)
  }

  @Test func bmrNeedsEveryInput() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let profile = try #require(ProfileRepository(context: app.context).current())
    let today = app.today()
    #expect(SettingsTargetDraft.bmr(profile: profile, weightKg: nil, today: today) == nil)
    let bmr = try #require(SettingsTargetDraft.bmr(profile: profile, weightKg: 70, today: today))
    let age = Safety.minimumAge(birthYear: profile.birthYear, today: today)
    #expect(
      bmr
        == StartingTargets.bmr(weightKg: 70, heightCm: profile.heightCm, age: age, sex: profile.sex)
    )
  }

  // MARK: Manual change and history

  @Test func aManualChangeIsAddedToHistoryNewestFirst() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let repository = TargetRepository(context: app.context)
    let current = try #require(repository.active(on: app.today()))
    var draft = SettingsTargetDraft(targetSet: current, bmr: nil)
    draft.setCalories(3300)

    // As the editor saves: backup first (no folder chosen, so nothing is written), then apply.
    let outcome = BackupService(context: app.context, clock: app.clock, calendar: app.calendar)
      .backup(reason: .beforeTargetChange)
    #expect(outcome == .noFolder)
    try repository.apply(
      draft.values, bandMode: draft.bandMode, bandMin: draft.bandMin, bandMax: draft.bandMax,
      effective: app.today(), source: .manual, reason: SettingsTargetReason.settings)

    let history = repository.history()
    #expect(history.count == 2)
    #expect(history.first?.calories == 3300)
    #expect(history.first?.reason == SettingsTargetReason.settings)
    #expect(repository.active(on: app.today())?.calories == 3300)
  }

  @Test func storedReasonsShowAsLocalisedTextAndNotesAsTyped() {
    #expect(SettingsTargetReason.display(SettingsTargetReason.settings) == "Changed in Settings")
    #expect(
      SettingsTargetReason.display(SettingsTargetReason.onboarding)
        == "Starting targets from setup")
    #expect(
      SettingsTargetReason.display(CLIImporter.targetReason)
        == "Imported from the command-line app")
    #expect(SettingsTargetReason.display("Bulk season") == "Bulk season")
    #expect(SettingsTargetReason.source(.manual) == "You")
  }

  // MARK: Profile and safety

  @Test func screeningYesTurnsNumbersLightOnAndLeavingItKeepsTheChoice() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let writer = SettingsProfileWriter(context: app.context)
    try writer.update { SettingsSafety.applyScreening(.yes, to: $0) }
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.screening == .yes)
    #expect(profile.numbersLight)
    #expect(!SettingsSafety.state(profile: profile, today: app.today()).targetChangesAllowed)

    try writer.update { SettingsSafety.applyScreening(.no, to: $0) }
    #expect(profile.screening == .no)
    #expect(profile.numbersLight)
    #expect(SettingsSafety.state(profile: profile, today: app.today()).targetChangesAllowed)
  }

  @Test func pausingCoachingKeepsTargetsButStopsChanges() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    try SettingsProfileWriter(context: app.context).update { $0.coachingPaused = true }
    let profile = ProfileRepository(context: app.context).current()
    let safety = SettingsSafety.state(profile: profile, today: app.today())
    #expect(safety.targetsVisible)
    #expect(!safety.targetChangesAllowed)
    #expect(!safety.coachPromptsAllowed)
  }

  @Test func profileWritesBumpTheStoreRevision() async throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let before = app.storeRevision
    try SettingsProfileWriter(context: app.context).update { $0.rhythmGoal = 4 }
    // The cross-process signal is delivered through the notification centre.
    for _ in 0..<50 where app.storeRevision == before {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(app.storeRevision > before)
    #expect(ProfileRepository(context: app.context).current()?.rhythmGoal == 4)
  }

  @Test func adultFromYearIsConservative() {
    #expect(SettingsSafety.adultFromYear(birthYear: 2008) == 2027)
    #expect(!Safety.isAdult(birthYear: 2008, today: DayKey(year: 2026, month: 12, day: 31)))
    #expect(Safety.isAdult(birthYear: 2008, today: DayKey(year: 2027, month: 1, day: 1)))
    #expect(
      SettingsSafety.state(profile: nil, today: DayKey(year: 2026, month: 1, day: 1)).isAdult
        == false)
  }

  // MARK: Doctor prompts outside onboarding (S5)

  @Test func lowBMIPromptRunsInSettingsForAdultsOnce() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let today = app.today()
    let profile = try #require(ProfileRepository(context: app.context).current())
    #expect(profile.heightCm == 180)
    // 55 / 1.8^2 = 17.0, under 18.5.
    #expect(
      SettingsDoctorPrompts.lowBMI(profile: profile, weightKg: 55, heightCm: 180, today: today)
        == .lowBMI)
    #expect(
      SettingsDoctorPrompts.lowBMI(profile: profile, weightKg: 70, heightCm: 180, today: today)
        == nil)
    // A taller height after an edit: 62 / 1.85^2 = 18.1.
    #expect(
      SettingsDoctorPrompts.lowBMI(profile: profile, weightKg: 62, heightCm: 185, today: today)
        == .lowBMI)
    #expect(
      SettingsDoctorPrompts.lowBMI(profile: profile, weightKg: nil, heightCm: 180, today: today)
        == nil)

    // Dismissed as onboarding records it: not asked again.
    try SettingsProfileWriter(context: app.context).update {
      SettingsDoctorPrompts.recordDismissal(.lowBMI, in: $0)
      SettingsDoctorPrompts.recordDismissal(.lowBMI, in: $0)
    }
    #expect(profile.dismissedPrompts == [DoctorPrompt.lowBMI.rawValue])
    #expect(
      SettingsDoctorPrompts.lowBMI(profile: profile, weightKg: 55, heightCm: 180, today: today)
        == nil)
  }

  @Test func lowBMIPromptIsNotForTeenagers() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let today = app.today()
    try SettingsProfileWriter(context: app.context).update { $0.birthYear = today.year - 15 }
    let profile = ProfileRepository(context: app.context).current()
    #expect(
      SettingsDoctorPrompts.lowBMI(profile: profile, weightKg: 45, heightCm: 180, today: today)
        == nil)
  }

  // MARK: Delete all data

  @Test func deleteAllDataRemovesEveryRecordAndReseedsFoods() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let meal = try #require(MealRepository(context: app.context).all().first)
    try app.logService.logMeal(meal, on: app.today())
    try app.logService.recordWeighIn(kg: 70, on: app.today(), measuredAt: app.clock.now())
    try app.logService.setTag(.sick, on: app.today(), enabled: true)
    let state = BackupState()
    state.folderDisplayName = "Backups"
    app.context.insert(state)
    try app.context.save()

    try SettingsDataEraser.eraseEverything(app.context)

    #expect(try app.context.fetchCount(FetchDescriptor<Profile>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<TargetSet>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<Meal>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<MealComponent>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<LogEntry>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<WeighIn>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<DayTag>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<BackupState>()) == 0)
    // Foods are seeded again so onboarding starts with a library.
    #expect(try app.context.fetchCount(FetchDescriptor<Food>()) == Seeder.foods.count)
  }

  private func temporaryExportFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "erase-test-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("{}".utf8).write(to: folder.appending(path: "MuscleTrack-export.json"))
    return folder
  }

  @Test func deleteAllDataRemovesSharedExportFiles() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let folder = try temporaryExportFolder()
    try SettingsDataEraser.eraseEverything(app.context, exportFolder: folder)
    #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
  }

  @Test func aFailureAfterTheFirstSaveSaysSomeDataWasRemoved() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    let folder = try temporaryExportFolder()
    struct SweepFailed: Error {}
    #expect(throws: SettingsDataEraseError.partlyRemoved) {
      try SettingsDataEraser.eraseEverything(
        app.context, exportFolder: folder, sweep: { _ in throw SweepFailed() })
    }
    // The first save went through: the records and the exported copies are gone.
    #expect(try app.context.fetchCount(FetchDescriptor<Profile>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<TargetSet>()) == 0)
    #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
    #expect(
      SettingsScreen.deleteFailureMessage(.partlyRemoved)
        == "Some data was removed. Try again to remove the rest.")
    #expect(
      SettingsScreen.deleteFailureMessage(.nothingRemoved)
        == "Nothing was removed. Please try again.")

    // Trying again removes the rest and seeds the library.
    try SettingsDataEraser.eraseEverything(app.context, exportFolder: folder)
    #expect(try app.context.fetchCount(FetchDescriptor<Food>()) == Seeder.foods.count)
  }

  @Test func aFailedReseedAfterDeletingIsNotAnError() throws {
    let app = try makeAppModel(["-skip-onboarding"])
    struct SeedFailed: Error {}
    try SettingsDataEraser.eraseEverything(
      app.context, exportFolder: try temporaryExportFolder(), reseed: { _ in throw SeedFailed() })
    #expect(try app.context.fetchCount(FetchDescriptor<Profile>()) == 0)
    #expect(try app.context.fetchCount(FetchDescriptor<Food>()) == 0)
  }

  // MARK: Backup copy

  @Test func backupOutcomesHavePlainWords() {
    #expect(
      SettingsBackupCopy.message(for: .written(fileName: "MuscleTrack-2026-12-06.json"))
        == "Backup saved as MuscleTrack-2026-12-06.json.")
    #expect(SettingsBackupCopy.message(for: .noFolder) == "Choose a backup folder first.")
    #expect(
      SettingsBackupCopy.message(for: .needsFolderAgain)
        == "The backup folder is no longer available. Choose it again.")
    #expect(
      SettingsBackupCopy.message(
        for: .failed("The backup could not be saved in the backup folder. (NSCocoaErrorDomain 513)")
      )
        == "The backup could not be saved in the folder. Check that it still exists and has space.")
    #expect(!SettingsBackupCopy.message(for: .failed("Something new")).contains("Something"))
    #expect(SettingsBackupCopy.plainError(nil) == nil)
    #expect(SettingsBackupCopy.plainError("") == nil)
  }

  @Test func aStaleFolderAsksToChooseAgain() {
    #expect(SettingsBackupCopy.needsFolderAgain(lastError: nil, lastOutcome: .needsFolderAgain))
    #expect(
      SettingsBackupCopy.needsFolderAgain(
        lastError: "The backup folder is no longer available. Choose it again.", lastOutcome: nil))
    #expect(!SettingsBackupCopy.needsFolderAgain(lastError: nil, lastOutcome: .notDue))
  }

  // MARK: Helpers

  @Test func numbersParseWithEitherDecimalMark() {
    #expect(SettingsNumberParser.double("70,5") == 70.5)
    #expect(SettingsNumberParser.double(" 70.5 ") == 70.5)
    #expect(SettingsNumberParser.double("abc") == nil)
    #expect(SettingsNumberParser.int("1990") == 1990)
    #expect(SettingsNumberParser.int("19 90") == nil)
    #expect(SettingsNumberParser.text(70) == "70")
    #expect(SettingsNumberParser.text(69.853) == "69.9")
  }

  @Test func numberTextNeverTrapsOnHugeOrInvalidValues() {
    #expect(SettingsNumberParser.text(.infinity) == "")
    #expect(SettingsNumberParser.text(-.infinity) == "")
    #expect(SettingsNumberParser.text(.nan) == "")
    #expect(SettingsNumberParser.text(1e300) == "")
    #expect(SettingsNumberParser.text(-1e300) == "")
    #expect(SettingsNumberParser.text(1e15) == "")
    #expect(SettingsNumberParser.text(-70) == "-70")
    #expect(SettingsNumberParser.text(999_999_999_999.5) == "999999999999.5")
  }

  @Test func weekdaysStartOnTheCalendarsFirstDay() {
    var monday = Calendar(identifier: .gregorian)
    monday.firstWeekday = 2
    #expect(SettingsScreen.weekdayOrder(calendar: monday) == [2, 3, 4, 5, 6, 7, 1])
    var sunday = Calendar(identifier: .gregorian)
    sunday.firstWeekday = 1
    #expect(SettingsScreen.weekdayOrder(calendar: sunday) == [1, 2, 3, 4, 5, 6, 7])
  }

  @Test func bandTextFollowsUnits() {
    #expect(
      SettingsBandFormat.range(min: 0.25, max: 0.5, mode: .kgPerWeek, unitSystem: .metric)
        .contains("kg"))
    #expect(
      SettingsBandFormat.range(min: 0.25, max: 0.5, mode: .kgPerWeek, unitSystem: .imperial)
        .contains("lb"))
    #expect(
      SettingsBandFormat.range(min: 0.25, max: 0.5, mode: .percentPerWeek, unitSystem: .metric)
        .contains("%"))
  }
}

import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("CLI import: preview and apply")
@MainActor
struct CLIImportApplyTests {
  let container: ModelContainer
  var context: ModelContext { container.mainContext }
  let calendar: Calendar
  let today = DayKey(year: 2026, month: 12, day: 6)

  init() throws {
    container = try GainStore.makeContainer(.inMemory)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Vienna"))
    self.calendar = calendar
  }

  // MARK: Helpers

  func read(_ name: String) throws -> CLIDatabase {
    try CLIImporter.read(url: CLIFixture.url(name))
  }

  @discardableResult
  func apply(_ db: CLIDatabase) throws -> CLIImportPreview {
    try CLIImporter.apply(db, context: context, calendar: calendar, today: today)
  }

  func fetch<T: PersistentModel>(_: T.Type) throws -> [T] {
    try context.fetch(FetchDescriptor<T>())
  }

  /// A count for every model in the schema.
  func modelCounts() throws -> [String: Int] {
    func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
      try context.fetchCount(FetchDescriptor<T>())
    }
    return [
      "Profile": try count(Profile.self), "TargetSet": try count(TargetSet.self),
      "Food": try count(Food.self), "Meal": try count(Meal.self),
      "MealComponent": try count(MealComponent.self), "BatchRecipe": try count(BatchRecipe.self),
      "RecipeIngredient": try count(RecipeIngredient.self), "LogEntry": try count(LogEntry.self),
      "DayStatus": try count(DayStatus.self), "DayTag": try count(DayTag.self),
      "WeighIn": try count(WeighIn.self), "BodyMeasurement": try count(BodyMeasurement.self),
      "Lift": try count(Lift.self), "LiftSet": try count(LiftSet.self),
      "CheckIn": try count(CheckIn.self), "Plan": try count(Plan.self),
      "PlanOccasion": try count(PlanOccasion.self), "BackupState": try count(BackupState.self),
    ]
  }

  /// The app's own library: the 16 seed foods (two with different capitalisation, one with
  /// different values) and a "Breakfast" meal.
  func seedAppLibrary(from db: CLIDatabase) throws {
    for row in db.foods where row.name != CLIFixture.customFood {
      let name =
        switch row.name {
        case "Oats (dry)": "OATS (DRY)"
        case "Egg": "egg"
        default: row.name
        }
      let kcal = row.name == "Banana" ? 90 : row.kcal
      let food = Food(
        name: name, kcal: kcal, protein: row.protein, carbs: row.carbs, fat: row.fat,
        basis: row.basis, unitName: row.unitName, origin: .seed)
      context.insert(food)
    }
    let breakfast = Meal(name: "Breakfast", sortOrder: 0)
    breakfast.isStarter = true
    context.insert(breakfast)
    let oats = try #require(try fetch(Food.self).first { $0.name == "OATS (DRY)" })
    let component = MealComponent(food: nil, quantity: 90, sortOrder: 0)
    context.insert(component)
    component.food = oats
    component.meal = breakfast
    try context.save()
  }

  // MARK: Preview

  @Test(arguments: ["cli-v1", "cli-v0"])
  func previewCountsWithoutWriting(_ fixture: String) throws {
    let db = try read(fixture)
    let preview = try CLIImporter.preview(db, context: context)
    #expect(preview.schemaVersion == (fixture == "cli-v1" ? 1 : 0))
    #expect(preview.foods == CLIFixture.foodCount)
    #expect(preview.newFoods == CLIFixture.foodCount)
    #expect(preview.meals == CLIFixture.mealCount)
    #expect(preview.logEntries == CLIFixture.logEntryCount)
    #expect(preview.newLogEntries == CLIFixture.logEntryCount)
    #expect(preview.weighIns == CLIFixture.weightCount)
    #expect(preview.newWeighIns == CLIFixture.weightCount)
    #expect(preview.firstDay == CLIFixture.firstDay)
    #expect(preview.lastDay == CLIFixture.lastDay)
    #expect(preview.targets == CLIFixture.targets)
    #expect(!context.hasChanges)
    #expect(try modelCounts().values.allSatisfy { $0 == 0 })

    // apply writes exactly what the preview promised.
    #expect(try apply(db) == preview)
  }

  @Test func previewSeparatesNewFromExisting() throws {
    let db = try read("cli-v1")
    try seedAppLibrary(from: db)
    context.insert(
      WeighIn(dayKey: "2026-10-03", measuredAt: Date(), kg: 80, source: .manual))
    try context.save()

    let preview = try CLIImporter.preview(db, context: context)
    #expect(preview.foods == CLIFixture.foodCount)
    #expect(preview.newFoods == 1)  // only the homemade shake
    #expect(preview.meals == CLIFixture.mealCount - 1)  // Breakfast exists
    #expect(preview.newLogEntries == CLIFixture.logEntryCount)
    #expect(preview.newWeighIns == CLIFixture.weightCount - 1)

    _ = try apply(db)
    let again = try CLIImporter.preview(db, context: context)
    #expect(again.newFoods == 0)
    #expect(again.meals == 0)
    #expect(again.newLogEntries == 0)
    #expect(again.newWeighIns == 0)
    #expect(again.targets == nil)
    #expect(again.logEntries == CLIFixture.logEntryCount)
  }

  // MARK: Idempotency

  @Test(arguments: ["cli-v1", "cli-v0"])
  func importingTwiceCreatesNoDuplicates(_ fixture: String) throws {
    let db = try read(fixture)
    context.insert(Profile())
    try context.save()

    let first = try apply(db)
    #expect(first.newFoods == CLIFixture.foodCount)
    #expect(first.newLogEntries == CLIFixture.logEntryCount)
    let afterFirst = try modelCounts()
    #expect(afterFirst["Food"] == CLIFixture.foodCount)
    #expect(afterFirst["Meal"] == CLIFixture.mealCount)
    #expect(afterFirst["MealComponent"] == CLIFixture.componentCount)
    #expect(afterFirst["LogEntry"] == CLIFixture.logEntryCount)
    #expect(afterFirst["WeighIn"] == CLIFixture.weightCount)
    #expect(afterFirst["TargetSet"] == 1)
    #expect(afterFirst["Profile"] == 1)

    // A second run, and a run from a freshly read copy, write nothing.
    let second = try apply(db)
    let third = try apply(try read(fixture))
    for result in [second, third] {
      #expect(result.newFoods == 0)
      #expect(result.meals == 0)
      #expect(result.newLogEntries == 0)
      #expect(result.newWeighIns == 0)
      #expect(result.targets == nil)
    }
    #expect(try modelCounts() == afterFirst)
    #expect(!context.hasChanges)
  }

  @Test func versionZeroThenVersionOneDoesNotDuplicateEntries() throws {
    // The owner may import before and after the CLI migrates the same file.
    try apply(try read("cli-v0"))
    let counts = try modelCounts()
    let second = try apply(try read("cli-v1"))
    #expect(second.newLogEntries == 0)
    #expect(second.newFoods == 0)
    #expect(try modelCounts() == counts)
  }

  // MARK: Foods and meals

  @Test func matchedSeedFoodsAreReusedNotDuplicatedOrModified() throws {
    let db = try read("cli-v1")
    try seedAppLibrary(from: db)
    let result = try apply(db)
    #expect(result.newFoods == 1)

    let foods = try fetch(Food.self)
    #expect(foods.count == 17)
    let banana = try #require(foods.first { $0.name == "Banana" })
    #expect(banana.kcal == 90)  // the app's value, not the CLI's 89
    #expect(banana.origin == .seed)
    #expect(banana.importKey == nil)
    #expect(foods.contains { $0.name == "OATS (DRY)" })
    #expect(!foods.contains { $0.name == "Oats (dry)" })
    #expect(foods.contains { $0.name == "egg" })

    let shake = try #require(foods.first { $0.name == CLIFixture.customFood })
    #expect(shake.origin == .importCLI)
    #expect(shake.importKey == "cli-food:protein shake (homemade):perUnit")
    #expect(shake.basis == .perUnit)
    #expect(shake.unitName == "shake")
    #expect(shake.kcal == 320)

    // Entries link to the app's foods.
    let entries = try fetch(LogEntry.self)
    let bananaEntries = entries.filter { $0.foodName == "Banana" }
    #expect(!bananaEntries.isEmpty)
    #expect(bananaEntries.allSatisfy { $0.food?.uuid == banana.uuid })
    let oatsEntries = entries.filter { $0.foodName == "Oats (dry)" }
    #expect(oatsEntries.allSatisfy { $0.food?.name == "OATS (DRY)" })

    // The existing Breakfast meal is skipped and left as it was.
    let meals = try fetch(Meal.self)
    #expect(meals.count == CLIFixture.mealCount)
    let breakfast = try #require(meals.first { $0.name == "Breakfast" })
    #expect(breakfast.importKey == nil)
    #expect(breakfast.orderedComponents.map(\.quantity) == [90])
  }

  @Test func newMealsGetComponentsLinkedToFoods() throws {
    try apply(try read("cli-v1"))
    let meals = try fetch(Meal.self).sorted { $0.sortOrder < $1.sortOrder }
    #expect(meals.map(\.name) == ["Breakfast", "Lunch", "Snack", "Dinner", "Evening Snack"])
    #expect(
      meals.map(\.importKey) == [
        "cli-meal:breakfast", "cli-meal:lunch", "cli-meal:snack", "cli-meal:dinner",
        "cli-meal:evening_snack",
      ])
    let evening = try #require(meals.last)
    #expect(evening.orderedComponents.map { $0.food?.name } == ["Bread slice", "Cheese (Gouda)"])
    #expect(evening.orderedComponents.map(\.quantity) == [2, 50])
    let breakfast = try #require(meals.first)
    #expect(
      breakfast.orderedComponents.map { $0.food?.name } == [
        "Oats (dry)", "Milk (full fat)", "Banana", "Peanut butter",
      ])
    #expect(breakfast.orderedComponents.allSatisfy { $0.food?.origin == .importCLI })
  }

  @Test func mealMatchedByImportKeyIsSkippedAfterRename() throws {
    try apply(try read("cli-v1"))
    let lunch = try #require(try fetch(Meal.self).first { $0.name == "Lunch" })
    lunch.name = "Big lunch"
    try context.save()
    let result = try apply(try read("cli-v1"))
    #expect(result.meals == 0)
    #expect(try fetch(Meal.self).count == CLIFixture.mealCount)
  }

  // MARK: Log entries

  @Test(arguments: ["cli-v1", "cli-v0"])
  func logEntriesKeepTheirStoredSnapshot(_ fixture: String) throws {
    let db = try read(fixture)
    try apply(db)
    let entries = Dictionary(
      uniqueKeysWithValues: try fetch(LogEntry.self).map { ($0.importKey ?? "", $0) })
    #expect(entries.count == CLIFixture.logEntryCount)
    for row in db.logEntries {
      let key = "cli-log:\(row.id):\(row.day.rawValue)"
      let entry = try #require(entries[key])
      #expect(entry.dayKey == row.day.rawValue)
      #expect(entry.loggedAt == row.day.noon(calendar: calendar))
      #expect(entry.timeZoneID == "Europe/Vienna")
      #expect(entry.quantity == row.quantity)
      #expect(entry.kcal == row.kcal)
      #expect(entry.protein == row.protein)
      #expect(entry.carbs == row.carbs)
      #expect(entry.fat == row.fat)
      #expect(entry.foodName == row.foodName)
      #expect(entry.unitName == row.unitName)
      #expect(entry.mealID == nil)
      #expect(entry.mealName == nil)
      #expect(entry.batchID == nil)
      #expect(!entry.isEstimate)
      #expect(entry.source == .importCLI)
      #expect((entry.food == nil) == (row.foodID == nil))
    }
    // Noon local time, in winter and summer time alike.
    let october = try #require(entries.values.first { $0.dayKey == "2026-10-01" })
    #expect(calendar.component(.hour, from: october.loggedAt) == 12)
    #expect(october.loggedAt == ISO8601DateFormatter().date(from: "2026-10-01T10:00:00Z"))
    let november = try #require(entries.values.first { $0.dayKey == "2026-11-09" })
    #expect(november.loggedAt == ISO8601DateFormatter().date(from: "2026-11-09T11:00:00Z"))
  }

  @Test func deletedFoodEntryKeepsItsSnapshot() throws {
    try apply(try read("cli-v1"))
    let orphan = try #require(
      try fetch(LogEntry.self).first { $0.importKey?.hasPrefix("cli-log:114:") == true })
    #expect(orphan.food == nil)
    #expect(orphan.foodName == CLIFixture.orphanName)
    #expect(orphan.unitName == "bar")
    #expect(orphan.dayKey == "2026-10-11")
    #expect(orphan.macros == Macros(kcal: 190, protein: 4, carbs: 27, fat: 7.5))
    #expect(orphan.importKey == "cli-log:114:2026-10-11")
    #expect(try !fetch(Food.self).contains { $0.name == CLIFixture.orphanName })
  }

  @Test func deletedFoodEntryFromVersion0IsAnUnknownFood() throws {
    try apply(try read("cli-v0"))
    let orphan = try #require(
      try fetch(LogEntry.self).first { $0.importKey?.hasPrefix("cli-log:114:") == true })
    #expect(orphan.food == nil)
    #expect(orphan.foodName == "Unknown food")
    #expect(orphan.unitName == "g")
    #expect(orphan.macros == Macros(kcal: 190, protein: 4, carbs: 27, fat: 7.5))
  }

  // MARK: Weigh-ins

  @Test func weighInsOnlyFillEmptyDays() throws {
    let manual = WeighIn(dayKey: "2026-10-03", measuredAt: Date(), kg: 80, source: .manual)
    let health = WeighIn(dayKey: "2026-10-05", measuredAt: Date(), kg: 81, source: .health)
    let other = WeighIn(dayKey: "2026-10-02", measuredAt: Date(), kg: 79, source: .manual)
    for w in [manual, health, other] { context.insert(w) }
    try context.save()

    let db = try read("cli-v1")
    let result = try apply(db)
    #expect(result.newWeighIns == CLIFixture.weightCount - 2)
    let all = try fetch(WeighIn.self)
    #expect(all.count == CLIFixture.weightCount + 1)
    #expect(Set(all.map(\.dayKey)).count == all.count)  // still one per day
    #expect(all.first { $0.dayKey == "2026-10-03" }?.kg == 80)
    #expect(all.first { $0.dayKey == "2026-10-03" }?.source == .manual)
    #expect(all.first { $0.dayKey == "2026-10-05" }?.source == .health)

    let imported = all.filter { $0.source == .importCLI }
    #expect(imported.count == CLIFixture.weightCount - 2)
    for weighIn in imported {
      #expect(weighIn.importKey == "cli-weight:\(weighIn.dayKey)")
      #expect(calendar.component(.hour, from: weighIn.measuredAt) == 7)
      #expect(calendar.component(.minute, from: weighIn.measuredAt) == 0)
      #expect(
        DayKey.containing(weighIn.measuredAt, calendar: calendar, dayStartHour: 0).rawValue
          == weighIn.dayKey)
    }
    for row in db.weights where !["2026-10-03", "2026-10-05"].contains(row.day.rawValue) {
      #expect(imported.first { $0.dayKey == row.day.rawValue }?.kg == row.kg)
    }
  }

  // MARK: Targets

  @Test func targetsAreImportedExactly() throws {
    try apply(try read("cli-v1"))
    let sets = try fetch(TargetSet.self)
    #expect(sets.count == 1)
    let set = try #require(sets.first)
    let values = TargetValues(
      calories: set.calories, caloriesMin: set.caloriesMin, caloriesMax: set.caloriesMax,
      protein: set.protein, proteinMin: set.proteinMin, proteinMax: set.proteinMax, fat: set.fat,
      fatMin: set.fatMin, fatMax: set.fatMax)
    #expect(values == CLIFixture.targets)
    #expect(set.bandMode == .kgPerWeek)
    #expect(set.bandMin == 0.25)
    #expect(set.bandMax == 0.50)
    #expect(set.source == .importCLI)
    #expect(set.reason == "Imported from the command-line app")
    #expect(set.effectiveDayKey == "2026-10-01")
    #expect(
      set.importKey
        == "cli-targets:3000.000,2900.000,3300.000,150.000,140.000,165.000,90.000,75.000,105.000")
  }

  @Test func missingSettingsFallBackToDefaultsAndNoHistoryMeansToday() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    try CLIFixture.modify(
      file,
      """
      DELETE FROM settings WHERE key <> 'calories';
      UPDATE settings SET value = 2800 WHERE key = 'calories';
      DELETE FROM log_entries;
      DELETE FROM weight_entries;
      """)
    let db = try CLIImporter.read(url: file)
    var expected = TargetValues.prototypeDefaults
    expected.calories = 2800
    #expect(db.targets == expected)
    #expect(db.firstDay == nil)

    let profile = Profile()
    context.insert(profile)
    let result = try apply(db)
    #expect(result.targets == expected)
    #expect(result.firstDay == nil)
    let set = try #require(try fetch(TargetSet.self).first)
    #expect(set.effectiveDayKey == today.rawValue)
    #expect(set.caloriesMin == TargetValues.prototypeDefaults.caloriesMin)
    #expect(profile.coachingStartDayKey == nil)  // nothing imported to start from
  }

  @Test func emptySettingsTableUsesPrototypeDefaults() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    try CLIFixture.modify(file, "DELETE FROM settings;")
    let db = try CLIImporter.read(url: file)
    #expect(db.targets == TargetValues.prototypeDefaults)
  }

  // MARK: Profile

  @Test func coachingStartIsSetOnlyWhenMissing() throws {
    let profile = Profile()
    context.insert(profile)
    try apply(try read("cli-v1"))
    #expect(profile.coachingStartDayKey == "2026-10-01")

    // A profile with a start keeps it.
    let other = try GainStore.makeContainer(.inMemory)
    let started = Profile()
    started.coachingStartDayKey = "2026-11-20"
    other.mainContext.insert(started)
    _ = try CLIImporter.apply(
      try read("cli-v1"), context: other.mainContext, calendar: calendar, today: today)
    #expect(started.coachingStartDayKey == "2026-11-20")
  }

  /// Imported during onboarding (no profile yet): the profile is created with the imported
  /// start, still not onboarded, and onboarding keeps that start (C2).
  @Test func importWithoutProfileCreatesOneWithTheImportedStart() throws {
    try apply(try read("cli-v1"))
    let profiles = try fetch(Profile.self)
    #expect(profiles.count == 1)
    #expect(profiles.first?.coachingStartDayKey == "2026-10-01")
    #expect(profiles.first?.onboardingCompletedAt == nil)
  }

  @Test func previewCreatesNoProfile() throws {
    _ = try CLIImporter.preview(try read("cli-v1"), context: context)
    #expect(try fetch(Profile.self).isEmpty)
  }

  // MARK: Re-import after edits and deletions (C3/D5)

  @Test func editedCLIEntryIsNotImportedAgain() throws {
    var db = try read("cli-v1")
    try apply(db)
    let before = try fetch(LogEntry.self).count
    // The person changed the quantity of an entry in the CLI after the first import.
    db.logEntries[0].quantity *= 2
    db.logEntries[0].kcal *= 2
    let again = try apply(db)
    #expect(again.newLogEntries == 0)
    #expect(try fetch(LogEntry.self).count == before)
  }

  @Test func entriesDeletedInTheAppStayDeleted() throws {
    let db = try read("cli-v1")
    try apply(db)
    let entries = try fetch(LogEntry.self)
    let weighIns = try fetch(WeighIn.self)
    let entryCount = entries.count
    let weighInCount = weighIns.count
    context.delete(try #require(entries.first))
    context.delete(try #require(weighIns.first))
    try context.save()

    let preview = try CLIImporter.preview(db, context: context)
    #expect(preview.newLogEntries == 0)
    #expect(preview.newWeighIns == 0)
    try apply(db)
    #expect(try fetch(LogEntry.self).count == entryCount - 1)
    #expect(try fetch(WeighIn.self).count == weighInCount - 1)
  }

  @Test func keysFromTheEarlierFormatAreRecognised() throws {
    let db = try read("cli-v1")
    try apply(db)
    // Rewrite the stored keys to the earlier `cli-log:<id>:<day>:<kcal>` format.
    for entry in try fetch(LogEntry.self) {
      entry.importKey = (entry.importKey ?? "") + ":123.000"
    }
    for record in try fetch(ImportRecord.self) { context.delete(record) }
    try context.save()
    let again = try apply(db)
    #expect(again.newLogEntries == 0)
  }

  // MARK: Invalid values (D1/K2)

  @Test func invalidRowsAreSkippedAndCounted() throws {
    var db = try read("cli-v1")
    let validEntries = db.logEntries.count
    let validWeights = db.weights.count
    let validFoods = db.foods.count
    let day = DayKey(year: 2026, month: 12, day: 1)
    db.weights.append(.init(id: 900, day: DayKey(year: 2020, month: 1, day: 1), kg: .infinity))
    db.weights.append(.init(id: 901, day: DayKey(year: 2020, month: 1, day: 2), kg: 1e300))
    db.weights.append(.init(id: 902, day: DayKey(year: 2020, month: 1, day: 3), kg: 5))
    db.logEntries.append(
      .init(
        id: 900, day: day, foodID: nil, foodName: "Bad", unitName: "g", quantity: 100,
        kcal: .nan, protein: 1, carbs: 1, fat: 1))
    db.logEntries.append(
      .init(
        id: 901, day: day, foodID: nil, foodName: "Bad", unitName: "g", quantity: 100,
        kcal: 100, protein: -5, carbs: 1, fat: 1))
    db.logEntries.append(
      .init(
        id: 902, day: day, foodID: nil, foodName: "Bad", unitName: "g", quantity: .infinity,
        kcal: 100, protein: 5, carbs: 1, fat: 1))
    db.foods.append(
      .init(
        id: 900, name: "   ", kcal: 100, protein: 1, carbs: 1, fat: 1, basis: .per100g,
        unitName: "g"))
    db.foods.append(
      .init(
        id: 901, name: "Infinite bar", kcal: .infinity, protein: 1, carbs: 1, fat: 1,
        basis: .per100g, unitName: "g"))

    let preview = try CLIImporter.preview(db, context: context)
    #expect(preview.skippedRows == db.skippedRows + 8)
    #expect(preview.logEntries == validEntries)
    #expect(preview.weighIns == validWeights)
    #expect(preview.foods == validFoods)
    let result = try apply(db)
    #expect(result.skippedRows == preview.skippedRows)
    #expect(try fetch(WeighIn.self).allSatisfy { $0.kg.isFinite && $0.kg > 20 && $0.kg < 400 })
    #expect(try fetch(LogEntry.self).allSatisfy { $0.macros.kcal.isFinite })
    #expect(try fetch(Food.self).allSatisfy { !$0.name.isEmpty && $0.kcal.isFinite })
    // Every export and backup still encodes.
    _ = try Exporter.json(Exporter.document(context, exportedAt: Date()))
  }

  @Test func invalidTargetsAreNotImported() throws {
    var db = try read("cli-v1")
    db.settings["calories"] = .infinity
    #expect(try CLIImporter.preview(db, context: context).targets == nil)
    try apply(db)
    #expect(try fetch(TargetSet.self).isEmpty)
    db.settings["calories"] = 2600
    db.settings["calories_min"] = 3500
    #expect(try CLIImporter.preview(db, context: context).targets == nil)
  }

  // MARK: Basis (C9/D6)

  @Test func sameNameWithAnotherBasisIsANewFood() throws {
    let db = try read("cli-v1")
    let row = try #require(db.foods.first { $0.basis == .per100g })
    let mine = Food(
      name: row.name, kcal: 200, protein: 10, carbs: 10, fat: 10, basis: .perUnit,
      unitName: "bar", origin: .user)
    context.insert(mine)
    try context.save()
    try apply(db)
    let same = try fetch(Food.self).filter {
      CLIImporter.normalizedName($0.name) == CLIImporter.normalizedName(row.name)
    }
    #expect(same.count == 2)
    #expect(Set(same.map(\.basis)) == [.per100g, .perUnit])
    #expect(mine.basis == .perUnit)
    #expect(mine.kcal == 200)
    // Entries for that CLI food link to the per-100 g copy, not to the bar.
    let linked = try fetch(LogEntry.self).filter { $0.food?.uuid == mine.uuid }
    #expect(linked.isEmpty)
    // A second import reuses the per-100 g copy.
    try apply(db)
    #expect(
      try fetch(Food.self).filter {
        CLIImporter.normalizedName($0.name) == CLIImporter.normalizedName(row.name)
      }.count == 2)
  }
}

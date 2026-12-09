import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

/// A store with every model, non-default values in every field, relationships, `Data` blobs,
/// optionals both set and nil, and awkward text.
@MainActor
enum ExportSampleStore {
  static func date(_ text: String) -> Date {
    ISO8601DateFormatter().date(from: text)!
  }

  static func populate(_ context: ModelContext) throws {
    let base = date("2026-10-01T08:15:30Z").addingTimeInterval(0.123_456)

    let profile = Profile()
    context.insert(profile)
    profile.createdAt = base
    profile.birthYear = 1994
    profile.sex = .male
    profile.heightCm = 181.5
    profile.activity = .moderate
    profile.experience = .intermediate
    profile.unitSystem = .imperial
    profile.rhythmGoal = 6
    profile.checkInWeekday = 2
    profile.dayStartHour = 3
    profile.cycleMode = true
    profile.exclusions = ["dairy", "nuts"]
    profile.numbersLight = true
    profile.hideLockScreenNumbers = true
    profile.screening = .no
    profile.medicalConditionReported = true
    profile.coachingPaused = true
    profile.waistOptIn = true
    profile.quietHoursStart = 23
    profile.quietHoursEnd = 7
    profile.coachingStartDayKey = "2026-10-01"
    profile.onboardingCompletedAt = base.addingTimeInterval(60)
    profile.disclaimerSeenAt = nil
    profile.dismissedPrompts = ["bmi-low"]
    profile.rhythmWeeksHighWater = 4

    let targets = TargetSet(effectiveDayKey: "2026-10-01", createdAt: base)
    context.insert(targets)
    targets.calories = 3000
    targets.caloriesMin = 2900
    targets.caloriesMax = 3300
    targets.protein = 150
    targets.proteinMin = 140
    targets.proteinMax = 165
    targets.fat = 90
    targets.fatMin = 75
    targets.fatMax = 105
    targets.bandMode = .percentPerWeek
    targets.bandMin = 0.3
    targets.bandMax = 0.45
    targets.source = .coach
    targets.reason = "Weight trend below the band"
    targets.verdictRaw = "belowBand"
    targets.inputsJSON = Data(#"{"trend":0.1}"#.utf8)
    targets.importKey = "cli-targets:x"
    let second = TargetSet(
      effectiveDayKey: "2026-11-01", createdAt: base.addingTimeInterval(86_400))
    context.insert(second)

    let oats = Food(
      name: "Oats, rolled \"jumbo\"", kcal: 375, protein: 13, carbs: 60, fat: 7, basis: .per100g,
      unitName: "g", origin: .seed)
    context.insert(oats)
    oats.createdAt = base
    oats.categories = ["grain"]
    oats.price = 1.2
    oats.priceQuantity = 1000
    oats.favourite = true
    oats.lastUsedAt = base.addingTimeInterval(3600)
    oats.lastQuantity = 80
    oats.isTopper = true
    oats.maxPortion = 40
    let egg = Food(
      name: "Egg", kcal: 78, protein: 6.5, carbs: 0.5, fat: 5.5, basis: .perUnit, unitName: "egg",
      origin: .barcode)
    context.insert(egg)
    egg.createdAt = base
    egg.gramsPerUnit = 55
    egg.barcode = "4000000000000"
    egg.isLiquid = false
    egg.neverSuggest = true
    egg.archived = true
    egg.importKey = "cli-food:egg"
    let stew = Food(
      name: "Bean stew (batch)", kcal: 120, protein: 7, carbs: 15, fat: 3, basis: .per100g,
      unitName: "g", origin: .recipe)
    context.insert(stew)
    stew.createdAt = base

    let meal = Meal(name: "Breakfast\nbig", sortOrder: 1)
    context.insert(meal)
    meal.createdAt = base
    meal.isStarter = true
    meal.importKey = "cli-meal:breakfast"
    let archivedMeal = Meal(name: "Old snack", sortOrder: 2)
    context.insert(archivedMeal)
    archivedMeal.archived = true
    archivedMeal.createdAt = base
    for (index, (food, quantity)) in [(oats, 80.0), (egg, 2.0)].enumerated() {
      let component = MealComponent(food: nil, quantity: quantity, sortOrder: index)
      context.insert(component)
      component.food = food
      component.meal = meal
    }

    let recipe = BatchRecipe(name: "Bean stew")
    context.insert(recipe)
    recipe.createdAt = base
    recipe.updatedAt = base.addingTimeInterval(120)
    recipe.cookedGrams = 2400
    recipe.servings = nil
    recipe.resultFood = stew
    let ingredient = RecipeIngredient(food: nil, quantity: 500, sortOrder: 0)
    context.insert(ingredient)
    ingredient.food = oats
    ingredient.recipe = recipe

    let entry = LogEntry(dayKey: "2026-10-01", loggedAt: base, timeZoneID: "Europe/Vienna")
    context.insert(entry)
    entry.food = oats
    entry.foodName = oats.name
    entry.quantity = 80
    entry.macros = Macros(kcal: 300, protein: 10.4, carbs: 48, fat: 5.6)
    entry.mealID = meal.uuid
    entry.mealName = meal.name
    entry.batchID = UUID()
    entry.source = .widget
    let quick = LogEntry(
      dayKey: "2026-10-01", loggedAt: base.addingTimeInterval(7200), timeZoneID: "America/New_York")
    context.insert(quick)
    quick.foodName = "Restaurant, about 900 kcal"
    quick.unitName = "serving"
    quick.quantity = 1
    quick.macros = Macros(kcal: 900, protein: 40, carbs: 90, fat: 35)
    quick.isEstimate = true
    quick.source = .importCLI
    quick.importKey = "cli-log:1:2026-10-01:900.000"

    context.insert(DayStatus(dayKey: "2026-10-01", completion: .complete, updatedAt: base))
    context.insert(DayStatus(dayKey: "2026-10-02", completion: .partial, updatedAt: base))
    context.insert(DayTag(dayKey: "2026-10-02", kind: .travelling, createdAt: base))
    // A model default (`Date.distantPast`) must survive the round trip too.
    context.insert(DayTag(dayKey: "2026-10-03", kind: .sick, createdAt: .distantPast))

    let weighIn = WeighIn(dayKey: "2026-10-01", measuredAt: base, kg: 72.35, source: .health)
    context.insert(weighIn)
    weighIn.healthSampleID = "sample-1"
    let imported = WeighIn(
      dayKey: "2026-10-02", measuredAt: base.addingTimeInterval(86_400), kg: 72.5,
      source: .importCLI)
    context.insert(imported)
    imported.importKey = "cli-weight:2026-10-02"

    context.insert(BodyMeasurement(dayKey: "2026-10-01", waistCm: 84.5, measuredAt: base))

    let lift = Lift(name: "Squat", sortOrder: 1)
    context.insert(lift)
    let set = LiftSet(dayKey: "2026-10-01", kg: 100, reps: 5, loggedAt: base)
    context.insert(set)
    set.lift = lift
    let archivedLift = Lift(name: "Bench", sortOrder: 2)
    context.insert(archivedLift)
    archivedLift.archived = true

    let checkIn = CheckIn(dayKey: "2026-10-08", createdAt: base)
    context.insert(checkIn)
    checkIn.verdictRaw = "onTrack"
    checkIn.pendingRaw = "appetite"
    checkIn.appetiteRaw = Appetite.hard.rawValue
    checkIn.inputsJSON = Data([0, 1, 2, 255])
    checkIn.optionsJSON = Data("[]".utf8)
    checkIn.chosenJSON = nil

    let plan = Plan(startDayKey: "2026-10-08", createdAt: base)
    context.insert(plan)
    plan.strategyRaw = "addSnack"
    plan.itemsJSON = Data(#"[{"food":"Egg"}]"#.utf8)
    plan.cueKindRaw = "afterMeal"
    plan.cueMealID = meal.uuid
    plan.cueMinutes = 30
    plan.latestMinutes = 1200
    plan.weekdays = [2, 4, 6]
    plan.stateRaw = "permanent"
    plan.endDayKey = "2026-11-08"
    let occasion = PlanOccasion(dayKey: "2026-10-09", outcomeRaw: "done")
    context.insert(occasion)
    occasion.plan = plan

    let backup = BackupState()
    context.insert(backup)
    backup.folderBookmark = Data("secret-bookmark".utf8)
    backup.folderDisplayName = "Backups"
    backup.lastBackupAt = base

    try context.save()
  }
}

@Suite("Export: JSON document")
@MainActor
struct ExportDocumentTests {
  @Test func roundTripThroughRestoreIsLossless() throws {
    let source = try GainStore.makeContainer(.inMemory)
    try ExportSampleStore.populate(source.mainContext)
    let first = try Exporter.document(
      source.mainContext, exportedAt: ExportSampleStore.date("2026-12-06T09:00:00Z"))
    let json = try Exporter.json(first)
    let decoded = try Exporter.decode(json)
    #expect(decoded == first)

    let target = try GainStore.makeContainer(.inMemory)
    try ExportRestorer.restore(decoded, into: target.mainContext)
    var second = try Exporter.document(
      target.mainContext, exportedAt: ExportSampleStore.date("2026-12-07T10:30:00Z"))
    #expect(second.exportedAt != first.exportedAt)
    second.exportedAt = first.exportedAt
    #expect(second == first)
    #expect(try Exporter.json(second) == json)

    // Every array was non-empty, so every model really went through the round trip.
    #expect(first.profiles.count == 1)
    #expect(first.targetSets.count == 2)
    #expect(first.foods.count == 3)
    #expect(first.meals.count == 2)
    #expect(first.mealComponents.count == 2)
    #expect(first.batchRecipes.count == 1)
    #expect(first.recipeIngredients.count == 1)
    #expect(first.logEntries.count == 2)
    #expect(first.dayStatuses.count == 2)
    #expect(first.dayTags.count == 2)
    #expect(first.weighIns.count == 2)
    #expect(first.bodyMeasurements.count == 1)
    #expect(first.lifts.count == 2)
    #expect(first.liftSets.count == 1)
    #expect(first.checkIns.count == 1)
    #expect(first.plans.count == 1)
    #expect(first.planOccasions.count == 1)

    // Relationships survive as relationships.
    let meals = try target.mainContext.fetch(FetchDescriptor<Meal>())
    let breakfast = try #require(meals.first { $0.name == "Breakfast\nbig" })
    #expect(breakfast.orderedComponents.map { $0.food?.name } == ["Oats, rolled \"jumbo\"", "Egg"])
    let recipe = try #require(try target.mainContext.fetch(FetchDescriptor<BatchRecipe>()).first)
    #expect(recipe.resultFood?.name == "Bean stew (batch)")
    #expect(recipe.resultFood?.sourceRecipe?.uuid == recipe.uuid)
    #expect(recipe.ingredients?.first?.food?.name == "Oats, rolled \"jumbo\"")
    let set = try #require(try target.mainContext.fetch(FetchDescriptor<LiftSet>()).first)
    #expect(set.lift?.name == "Squat")
    // Device state is not part of an export, so nothing restores it.
    #expect(try target.mainContext.fetchCount(FetchDescriptor<BackupState>()) == 0)
  }

  @Test func jsonIsSortedPrettyAndUsesRawValues() throws {
    let container = try GainStore.makeContainer(.inMemory)
    try ExportSampleStore.populate(container.mainContext)
    let document = try Exporter.document(
      container.mainContext, exportedAt: ExportSampleStore.date("2026-12-06T09:00:00Z"))
    let data = try Exporter.json(document)
    let text = try #require(String(data: data, encoding: .utf8))

    #expect(document.version == 1)
    #expect(ExportDocument.currentVersion == 1)
    #expect(text.contains(#""version" : 1"#))
    #expect(text.contains(#""app" : "MuscleTrack""#))
    #expect(text.contains(#""exportedAt" : "2026-12-06T09:00:00.000Z""#))
    #expect(text.contains(#""createdAt" : "2026-10-01T08:15:30.123Z""#))
    #expect(text.contains(#""basisRaw" : "perUnit""#))
    #expect(text.contains(#""sourceRaw" : "importCLI""#))
    #expect(text.contains(#""inputsJSON" : "AAEC/w==""#))  // base64, slashes not escaped
    #expect(text.contains("\n  \""))  // pretty-printed

    // Top-level keys in sorted order.
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let expectedKeys = [
      "app", "batchRecipes", "bodyMeasurements", "checkIns", "dayStatuses", "dayTags",
      "exportedAt", "foods", "liftSets", "lifts", "logEntries", "mealComponents", "meals",
      "planOccasions", "plans", "profiles", "recipeIngredients", "targetSets", "version",
      "weighIns",
    ]
    #expect(object.keys.sorted() == expectedKeys)
    let keyOrder = expectedKeys.compactMap { key in text.range(of: "\n  \"\(key)\" :")?.lowerBound }
    #expect(keyOrder.count == expectedKeys.count)
    #expect(keyOrder == keyOrder.sorted())

    // Relationships by UUID.
    let components = try #require(object["mealComponents"] as? [[String: Any]])
    let foods = try #require(object["foods"] as? [[String: Any]])
    let foodIDs = Set(foods.compactMap { $0["uuid"] as? String })
    #expect(components.allSatisfy { foodIDs.contains($0["foodID"] as? String ?? "") })

    // The backup folder bookmark and other device state never leave the device.
    #expect(!text.contains("folderBookmark"))
    #expect(!text.contains("backupState"))
    #expect(!text.contains(Data("secret-bookmark".utf8).base64EncodedString()))
  }

  @Test func exportOfAnEmptyStoreIsValid() throws {
    let container = try GainStore.makeContainer(.inMemory)
    let document = try Exporter.document(
      container.mainContext, exportedAt: Date(timeIntervalSince1970: 0))
    #expect(document.foods.isEmpty)
    let decoded = try Exporter.decode(try Exporter.json(document))
    #expect(decoded == document)
    #expect(decoded.exportedAt == Date(timeIntervalSince1970: 0))
  }

  /// Fails when a model gains a property the export does not carry (data would be lost in
  /// backups), so the export and restore get updated together with the schema.
  @Test func recordsCoverEverySchemaProperty() throws {
    let container = try GainStore.makeContainer(.inMemory)
    try ExportSampleStore.populate(container.mainContext)
    let doc = try Exporter.document(container.mainContext, exportedAt: Date())
    let samples: [String: Any] = [
      "Profile": try #require(doc.profiles.first),
      "TargetSet": try #require(doc.targetSets.first),
      "Food": try #require(doc.foods.first),
      "Meal": try #require(doc.meals.first),
      "MealComponent": try #require(doc.mealComponents.first),
      "BatchRecipe": try #require(doc.batchRecipes.first),
      "RecipeIngredient": try #require(doc.recipeIngredients.first),
      "LogEntry": try #require(doc.logEntries.first),
      "DayStatus": try #require(doc.dayStatuses.first),
      "DayTag": try #require(doc.dayTags.first),
      "WeighIn": try #require(doc.weighIns.first),
      "BodyMeasurement": try #require(doc.bodyMeasurements.first),
      "Lift": try #require(doc.lifts.first),
      "LiftSet": try #require(doc.liftSets.first),
      "CheckIn": try #require(doc.checkIns.first),
      "Plan": try #require(doc.plans.first),
      "PlanOccasion": try #require(doc.planOccasions.first),
    ]
    // Inverse to-one relationships are carried by the other side.
    let inverseOnly: Set<String> = ["Food.sourceRecipe"]
    let schema = Schema(versionedSchema: SchemaV1.self)
    var checked = Set<String>()
    for entity in schema.entities {
      // Device state, never exported: the backup folder, and the CLI import ledger (restored
      // records keep their import keys, so a later import still skips them).
      if ["BackupState", "ImportRecord"].contains(entity.name) { continue }
      let sample = try #require(samples[entity.name], "No export record for \(entity.name)")
      var expected = Set(entity.attributes.map(\.name))
      for relationship in entity.relationships where relationship.isToOneRelationship {
        if inverseOnly.contains("\(entity.name).\(relationship.name)") { continue }
        expected.insert(relationship.name + "ID")
      }
      let actual = Set(Mirror(reflecting: sample).children.compactMap(\.label))
      #expect(actual == expected, "\(entity.name)")
      checked.insert(entity.name)
    }
    #expect(checked == Set(samples.keys))
  }

  @Test func datesAreMillisecondISO8601InUTC() throws {
    let cases: [(Date, String)] = [
      (Date(timeIntervalSince1970: 0), "1970-01-01T00:00:00.000Z"),
      (Date(timeIntervalSince1970: 1_790_000_000.123_4), "2026-09-21T14:13:20.123Z"),
      (Date(timeIntervalSince1970: 1_790_000_000.999_6), "2026-09-21T14:13:21.000Z"),
      (Date(timeIntervalSince1970: -0.5), "1969-12-31T23:59:59.500Z"),
      // Foundation's distantPast is 0001-01-01 Julian, which is 0000-12-30 proleptic Gregorian.
      (Date.distantPast, "0000-12-30T00:00:00.000Z"),
      (Date.distantFuture, "4001-01-01T00:00:00.000Z"),
    ]
    for (date, text) in cases {
      #expect(ExportDateCoding.string(date) == text)
      let parsed = try #require(ExportDateCoding.date(text))
      #expect(parsed == ExportDateCoding.normalized(date))
      #expect(ExportDateCoding.string(parsed) == text)
    }
    #expect(
      ExportDateCoding.date("2026-10-01T12:00:00+02:00")
        == ExportDateCoding.date("2026-10-01T10:00:00Z"))
    #expect(
      ExportDateCoding.date("2026-10-01T10:00:00Z")
        == ExportSampleStore.date("2026-10-01T10:00:00Z"))
    #expect(
      ExportDateCoding.date("2026-10-01T10:00:00.5Z")?.timeIntervalSince1970.truncatingRemainder(
        dividingBy: 1) == 0.5)
    #expect(ExportDateCoding.date("2026-10-01 10:00:00Z") == nil)
    #expect(ExportDateCoding.date("2026-13-01T10:00:00Z") == nil)
    #expect(ExportDateCoding.date("2026-10-01T10:00:00") == nil)
  }

  @Test func restoreRefusesANewerVersion() throws {
    let container = try GainStore.makeContainer(.inMemory)
    var document = try Exporter.document(container.mainContext, exportedAt: Date())
    document.version = 2
    #expect(throws: ExportRestorer.RestoreError.unsupportedVersion(2)) {
      try ExportRestorer.restore(document, into: container.mainContext)
    }
  }
}

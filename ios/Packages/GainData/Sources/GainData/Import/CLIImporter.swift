import Foundation
import GainCore
import SwiftData

/// What a CLI import would write (`preview`) or wrote (`apply`).
///
/// `foods`, `logEntries` and `weighIns` count valid rows in the file; `skippedRows` counts rows
/// left out because a date, number or name was invalid; `newFoods`, `newLogEntries`,
/// `newWeighIns` and `meals` count records the import creates. `targets` is the target set it
/// creates, or nil when the same imported targets already exist. `firstDay` and `lastDay` span
/// the file's log entries and weigh-ins.
public struct CLIImportPreview: Sendable, Hashable {
  public var schemaVersion: Int
  public var foods: Int
  public var newFoods: Int
  public var meals: Int
  public var logEntries: Int
  public var newLogEntries: Int
  public var weighIns: Int
  public var newWeighIns: Int
  public var firstDay: DayKey?
  public var lastDay: DayKey?
  public var targets: TargetValues?
  public var skippedRows: Int = 0
}

/// Imports the command-line app's database (F22). Running it twice creates no duplicates.
///
/// The app backs up first (`BackupService.backup(reason: .beforeImport)`) and shows `preview`
/// before calling `apply`.
public enum CLIImporter {
  /// Name for entries whose food was deleted in a version 0 database (no stored name).
  public static let unknownFoodName = CLISQLiteReader.unknownFoodName
  /// Reason stored on the imported target set.
  public static let targetReason = "Imported from the command-line app"

  /// Reads the file read-only from a private copy; never writes to `url`.
  public static func read(url: URL) throws -> CLIDatabase {
    try CLISQLiteReader.read(url: url)
  }

  /// Counts what `apply` would write, without writing.
  @MainActor public static func preview(_ db: CLIDatabase, context: ModelContext) throws
    -> CLIImportPreview
  {
    var pass = try ImportPass(db: db, context: context, writing: nil)
    return try pass.run()
  }

  /// Writes everything new in one save and returns the counts actually written.
  @MainActor public static func apply(
    _ db: CLIDatabase, context: ModelContext, calendar: Calendar, today: DayKey
  ) throws -> CLIImportPreview {
    var pass = try ImportPass(
      db: db, context: context, writing: .init(calendar: calendar, today: today))
    let result: CLIImportPreview
    do {
      result = try pass.run()
    } catch {
      // Nothing half-imported may be saved later by an unrelated write.
      context.rollback()
      throw error
    }
    if context.hasChanges {
      do {
        try context.save()
      } catch {
        context.rollback()
        throw error
      }
      // Other processes (widgets, later the watch) read the same store (04).
      CrossProcessSignal.post()
    }
    return result
  }

  // MARK: Keys

  static func normalizedName(_ name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  static func foodKey(_ name: String) -> String { "cli-food:\(normalizedName(name))" }

  /// A food from the file and an app food with the same name are the same food only with the
  /// same basis: per-100 g quantities on a per-unit food would change every meal using it.
  static func foodKey(_ name: String, basis: FoodBasis) -> String {
    basis == .per100g ? foodKey(name) : "\(foodKey(name)):\(basis.rawValue)"
  }
  static func mealKey(_ key: String) -> String { "cli-meal:\(key)" }
  static func weightKey(_ day: DayKey) -> String { "cli-weight:\(day.rawValue)" }

  /// The CLI's row id and day. Edits in the CLI after an import keep the key, so they are not
  /// imported a second time.
  static func logKey(_ row: CLIDatabase.LogRow) -> String {
    "cli-log:\(row.id):\(row.day.rawValue)"
  }

  /// Reads a stored key in either format: the earlier one also ended in `:<kcal>`.
  static func normalizedLogKey(_ key: String) -> String {
    let parts = key.split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == 4, parts[0] == "cli-log" else { return key }
    return parts.prefix(3).joined(separator: ":")
  }

  // MARK: Validation

  static let maxMacro = 100_000.0

  static func isValidMacros(_ values: [Double]) -> Bool {
    values.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= maxMacro }
  }

  static func isValid(_ row: CLIDatabase.FoodRow) -> Bool {
    !normalizedName(row.name).isEmpty
      && isValidMacros([row.kcal, row.protein, row.carbs, row.fat])
  }

  static func isValid(_ row: CLIDatabase.LogRow) -> Bool {
    row.quantity.isFinite && row.quantity > 0 && row.quantity <= maxMacro
      && isValidMacros([row.kcal, row.protein, row.carbs, row.fat])
  }

  static func isValid(_ row: CLIDatabase.WeightRow) -> Bool {
    row.kg.isFinite && LogService.weightRangeKg.contains(row.kg)
  }

  static func isValid(_ row: CLIDatabase.ComponentRow) -> Bool {
    row.quantity.isFinite && row.quantity > 0 && row.quantity <= maxMacro
  }

  /// Targets must be finite and positive, with each minimum no higher than its maximum. The
  /// CLI lets a target sit outside its own range, so that is kept.
  static func isValid(_ t: TargetValues) -> Bool {
    let triples = [
      (t.caloriesMin, t.calories, t.caloriesMax), (t.proteinMin, t.protein, t.proteinMax),
      (t.fatMin, t.fat, t.fatMax),
    ]
    return triples.allSatisfy { low, value, high in
      [low, value, high].allSatisfy { $0.isFinite && $0 > 0 && $0 <= maxMacro }
        && low <= high
    }
  }

  static func targetsKey(_ t: TargetValues) -> String {
    let values = [
      t.calories, t.caloriesMin, t.caloriesMax, t.protein, t.proteinMin, t.proteinMax, t.fat,
      t.fatMin, t.fatMax,
    ]
    return "cli-targets:" + values.map { String(format: "%.3f", $0) }.joined(separator: ",")
  }
}

/// One walk over the file. Without `writing` it only counts (preview); with it, it inserts
/// (apply). Sharing the walk keeps the preview and the import in agreement.
@MainActor
private struct ImportPass {
  struct Writing {
    let calendar: Calendar
    let today: DayKey
    var now = Date()
  }

  /// The file with invalid rows removed (counted in `result.skippedRows`).
  let db: CLIDatabase
  let context: ModelContext
  let writing: Writing?
  var result: CLIImportPreview

  /// App food for each CLI food id. In a preview, new foods have no object yet.
  private var foodForCLIID: [Int64: Food] = [:]

  /// Keys of log entries and weigh-ins any earlier import created, including ones since
  /// deleted in the app.
  private var ledger: Set<String> = []

  init(db file: CLIDatabase, context: ModelContext, writing: Writing?) throws {
    var db = file
    db.foods = file.foods.filter(CLIImporter.isValid)
    db.logEntries = file.logEntries.filter(CLIImporter.isValid)
    db.weights = file.weights.filter(CLIImporter.isValid)
    db.components = file.components.filter(CLIImporter.isValid)
    let skipped =
      (file.foods.count - db.foods.count) + (file.logEntries.count - db.logEntries.count)
      + (file.weights.count - db.weights.count) + (file.components.count - db.components.count)
    self.db = db
    self.context = context
    self.writing = writing
    self.result = CLIImportPreview(
      schemaVersion: db.schemaVersion, foods: db.foods.count, newFoods: 0, meals: 0,
      logEntries: db.logEntries.count, newLogEntries: 0, weighIns: db.weights.count,
      newWeighIns: 0, firstDay: db.firstDay, lastDay: db.lastDay, targets: nil,
      skippedRows: file.skippedRows + skipped)
    var records = FetchDescriptor<ImportRecord>()
    records.propertiesToFetch = [\.key]
    ledger = Set(try context.fetch(records).map { CLIImporter.normalizedLogKey($0.key) })
  }

  /// Records a created log entry or weigh-in in the ledger.
  private mutating func remember(_ key: String) {
    ledger.insert(key)
    guard let writing else { return }
    context.insert(ImportRecord(key: key, importedAt: writing.now))
  }

  mutating func run() throws -> CLIImportPreview {
    try importFoods()
    try importMeals()
    try importLogEntries()
    try importWeighIns()
    try importTargets()
    try setCoachingStart()
    return result
  }

  // MARK: Foods: matched by name (case-insensitive) and basis, or import key; never
  // overwritten.

  private mutating func importFoods() throws {
    // Active foods win over archived ones, then the oldest.
    let appFoods = try context.fetch(FetchDescriptor<Food>()).sorted {
      ($0.archived ? 1 : 0, $0.createdAt) < ($1.archived ? 1 : 0, $1.createdAt)
    }
    var byName: [String: Food] = [:]
    var byKey: [String: Food] = [:]
    for food in appFoods {
      let name = CLIImporter.foodKey(food.name, basis: food.basis)
      if byName[name] == nil { byName[name] = food }
      if let key = food.importKey, byKey[key] == nil { byKey[key] = food }
    }
    var planned = Set<String>()
    for row in db.foods {
      let key = CLIImporter.foodKey(row.name, basis: row.basis)
      if let food = byName[key] ?? byKey[key] {
        foodForCLIID[row.id] = food
        continue
      }
      guard planned.insert(key).inserted else { continue }
      result.newFoods += 1
      guard writing != nil else { continue }
      let food = Food(
        name: row.name.trimmingCharacters(in: .whitespacesAndNewlines),
        kcal: row.kcal, protein: row.protein, carbs: row.carbs, fat: row.fat,
        basis: row.basis, unitName: row.unitName, origin: .importCLI)
      food.importKey = key
      context.insert(food)
      byName[key] = food
      byKey[key] = food
      foodForCLIID[row.id] = food
    }
  }

  // MARK: Meals: matched by name or import key; existing meals are skipped.

  private mutating func importMeals() throws {
    let appMeals = try context.fetch(FetchDescriptor<Meal>())
    var names = Set(appMeals.map { CLIImporter.normalizedName($0.name) })
    var keys = Set(appMeals.compactMap(\.importKey))
    var nextSortOrder = (appMeals.map(\.sortOrder).max() ?? -1) + 1
    let componentsByMeal = Dictionary(grouping: db.components, by: \.mealID)
    for row in db.meals {
      let name = CLIImporter.normalizedName(row.name)
      let key = CLIImporter.mealKey(row.key)
      guard !names.contains(name), !keys.contains(key) else { continue }
      names.insert(name)
      keys.insert(key)
      result.meals += 1
      guard writing != nil else { continue }
      let meal = Meal(name: row.name, sortOrder: nextSortOrder)
      nextSortOrder += 1
      meal.importKey = key
      context.insert(meal)
      let rows = (componentsByMeal[row.id] ?? []).sorted { $0.id < $1.id }
      for (index, component) in rows.enumerated() {
        guard let food = foodForCLIID[component.foodID] else { continue }
        let item = MealComponent(food: nil, quantity: component.quantity, sortOrder: index)
        context.insert(item)
        item.food = food
        item.meal = meal
      }
    }
  }

  // MARK: Log entries: stored macros kept exactly, noon local time, no meal group.

  private mutating func importLogEntries() throws {
    var descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate { $0.importKey != nil })
    descriptor.propertiesToFetch = [\.importKey]
    var existing = Set(
      try context.fetch(descriptor).compactMap(\.importKey).map(CLIImporter.normalizedLogKey))
    existing.formUnion(ledger)
    for row in db.logEntries {
      let key = CLIImporter.logKey(row)
      guard existing.insert(key).inserted else { continue }
      result.newLogEntries += 1
      remember(key)
      guard let writing else { continue }
      let entry = LogEntry(
        dayKey: row.day.rawValue, loggedAt: row.day.noon(calendar: writing.calendar),
        timeZoneID: writing.calendar.timeZone.identifier)
      context.insert(entry)
      if let id = row.foodID { entry.food = foodForCLIID[id] }
      entry.foodName = row.foodName
      entry.unitName = row.unitName
      entry.quantity = row.quantity
      entry.macros = row.macros
      entry.source = .importCLI
      entry.importKey = key
    }
  }

  // MARK: Weigh-ins: only days without one in the app, and never one deleted in the app.

  private mutating func importWeighIns() throws {
    var descriptor = FetchDescriptor<WeighIn>()
    descriptor.propertiesToFetch = [\.dayKey]
    var days = Set(try context.fetch(descriptor).map(\.dayKey))
    for row in db.weights {
      let key = CLIImporter.weightKey(row.day)
      guard !ledger.contains(key), days.insert(row.day.rawValue).inserted else { continue }
      result.newWeighIns += 1
      remember(key)
      guard let writing else { continue }
      let weighIn = WeighIn(
        dayKey: row.day.rawValue, measuredAt: row.day.date(hour: 7, calendar: writing.calendar),
        kg: row.kg, source: .importCLI)
      weighIn.importKey = key
      context.insert(weighIn)
    }
  }

  // MARK: Targets: one set with the CLI's values, unless already imported.

  private mutating func importTargets() throws {
    let values = db.targets
    guard CLIImporter.isValid(values) else {
      result.skippedRows += 1
      return
    }
    let key = CLIImporter.targetsKey(values)
    let descriptor = FetchDescriptor<TargetSet>(predicate: #Predicate { $0.importKey == key })
    guard try context.fetchCount(descriptor) == 0 else { return }
    result.targets = values
    guard let writing else { return }
    let set = TargetSet(effectiveDayKey: (db.firstDay ?? writing.today).rawValue)
    set.calories = values.calories
    set.caloriesMin = values.caloriesMin
    set.caloriesMax = values.caloriesMax
    set.protein = values.protein
    set.proteinMin = values.proteinMin
    set.proteinMax = values.proteinMax
    set.fat = values.fat
    set.fatMin = values.fatMin
    set.fatMax = values.fatMax
    // The prototype's constant band.
    set.bandMode = .kgPerWeek
    set.bandMin = CoachConfig.default.bandKgMin
    set.bandMax = CoachConfig.default.bandKgMax
    set.source = .importCLI
    set.reason = CLIImporter.targetReason
    set.importKey = key
    context.insert(set)
  }

  // MARK: Profile

  /// Imported history starts coaching at its first day (02 §3.2). Imported during onboarding,
  /// before a profile exists, this creates the profile (not yet onboarded) so the start is kept.
  private func setCoachingStart() throws {
    guard writing != nil, let first = db.firstDay else { return }
    let profiles = try context.fetch(
      FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.createdAt)]))
    let profile: Profile
    if let existing = profiles.first {
      profile = existing
    } else {
      profile = Profile()
      context.insert(profile)
    }
    guard profile.coachingStartDayKey == nil else { return }
    profile.coachingStartDayKey = first.rawValue
  }
}

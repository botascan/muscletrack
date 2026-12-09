import Foundation
import GainCore
import SwiftData

/// Every write to the food log, day status, day tags and weigh-ins goes through here, from
/// every surface (app, widgets, intents, notification actions, watch commands).
///
/// Each write is one small transaction: validate, mutate, save. On success the sink is told
/// what changed and other processes get `CrossProcessSignal`. On a save error the context is
/// rolled back and the error rethrown. Writes are idempotent by UUID, so a retry or a double
/// tap never logs twice (04 "Several processes, one store").
@MainActor
public final class LogService {
  /// Accepted weights in kg. Anything outside is a typing error, not a weigh-in.
  public nonisolated static let weightRangeKg: ClosedRange<Double> = 20...400
  /// Name given to a quick add without a name (F24).
  public static let quickAddDefaultName = "Quick add"
  /// Unit snapshot of a quick add.
  public static let estimateUnitName = "estimate"
  /// Entries written by one action get `loggedAt` this far apart, so sorting by `loggedAt`
  /// keeps the order of a meal's components.
  static let batchSpacing: TimeInterval = 0.001

  public let context: ModelContext
  private let clock: any GainClock
  private let calendar: Calendar
  /// Weak: the app model usually owns this service and is also its sink.
  private weak var sink: (any StoreChangeSink)?

  public init(
    context: ModelContext, clock: any GainClock = SystemClock(), calendar: Calendar = .current,
    sink: (any StoreChangeSink)? = nil
  ) {
    self.context = context
    self.clock = clock
    self.calendar = calendar
    self.sink = sink
  }

  /// Today, with the profile's day-start hour (0 when there is no profile).
  public func today() -> DayKey {
    let hour = ProfileRepository(context: context).current()?.dayStartHour ?? 0
    return DayKey.containing(clock.now(), calendar: calendar, dayStartHour: hour)
  }

  // MARK: Food log

  /// Logs `quantity` of `food` (grams for per-100 g foods, a count for unit foods). The entry
  /// stores a snapshot of name, unit and macros, so later food edits never rewrite it.
  /// An `entryID` that already exists returns that entry and writes nothing.
  @discardableResult
  public func logFood(
    _ food: Food, quantity: Double, on day: DayKey, entryID: UUID = UUID(), meal: Meal? = nil,
    batchID: UUID? = nil, source: EntrySource = .app
  ) throws -> LogEntry {
    if let existing = entry(id: entryID) { return existing }
    guard quantity.isFinite, quantity > 0 else { throw LogError.invalidQuantity }
    let now = clock.now()
    let entry = try DataWrite.perform(context) {
      let entry = try Self.makeEntry(
        food: food, quantity: quantity, day: day, loggedAt: now,
        timeZoneID: calendar.timeZone.identifier, uuid: entryID, mealID: meal?.uuid,
        mealName: meal?.name, batchID: batchID, source: source)
      context.insert(entry)
      food.lastUsedAt = now
      food.lastQuantity = quantity
      return entry
    }
    notify([.foodLog(day)])
    return entry
  }

  /// Logs every component of `meal` that has a food, as one batch. Quantities are multiplied by
  /// `multiplier`, except components in `quantityOverrides` (keyed by `MealComponent.uuid`),
  /// whose value is the final quantity; an override of 0 skips the component. A `batchID` that
  /// already has entries returns those entries and writes nothing.
  @discardableResult
  public func logMeal(
    _ meal: Meal, multiplier: Double = 1, quantityOverrides: [UUID: Double] = [:],
    on day: DayKey, batchID: UUID = UUID(), source: EntrySource = .app
  ) throws -> [LogEntry] {
    let existing = entries(inBatch: batchID)
    if !existing.isEmpty { return existing }
    guard multiplier.isFinite, multiplier > 0 else { throw LogError.invalidMultiplier }
    guard quantityOverrides.values.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
      throw LogError.invalidQuantity
    }
    let plan: [(food: Food, quantity: Double)] = meal.orderedComponents.compactMap { component in
      guard let food = component.food else { return nil }
      let quantity = quantityOverrides[component.uuid] ?? component.quantity * multiplier
      guard quantity.isFinite, quantity > 0 else { return nil }
      return (food, quantity)
    }
    guard !plan.isEmpty else { return [] }
    let now = clock.now()
    let entries = try DataWrite.perform(context) {
      try plan.enumerated().map { index, item in
        let entry = try Self.makeEntry(
          food: item.food, quantity: item.quantity, day: day,
          loggedAt: now.addingTimeInterval(Double(index) * Self.batchSpacing),
          timeZoneID: calendar.timeZone.identifier, uuid: UUID(), mealID: meal.uuid,
          mealName: meal.name, batchID: batchID, source: source)
        context.insert(entry)
        return entry
      }
    }
    notify([.foodLog(day)])
    return entries
  }

  /// Logs calories and optional macros without a food (F24), marked as an estimate.
  @discardableResult
  public func quickAdd(
    name: String, macros: Macros, on day: DayKey, entryID: UUID = UUID(),
    source: EntrySource = .app
  ) throws -> LogEntry {
    if let existing = entry(id: entryID) { return existing }
    try Self.validateEstimate(macros)
    let entry = LogEntry(
      uuid: entryID, dayKey: day.rawValue, loggedAt: clock.now(),
      timeZoneID: calendar.timeZone.identifier)
    entry.foodName = Self.estimateName(name)
    entry.unitName = Self.estimateUnitName
    entry.quantity = 1
    entry.macros = macros
    entry.isEstimate = true
    entry.source = source
    try DataWrite.perform(context) { context.insert(entry) }
    notify([.foodLog(day)])
    return entry
  }

  /// Changes an entry's quantity and scales its stored snapshot by new / old quantity. The food
  /// is never re-read, so later edits to the food do not rewrite history.
  public func updateQuantity(entryID: UUID, to quantity: Double) throws {
    guard let entry = entry(id: entryID) else { throw LogError.notFound }
    guard quantity.isFinite, quantity > 0 else { throw LogError.invalidQuantity }
    let old = entry.quantity
    guard old.isFinite, old > 0 else { throw LogError.invalidQuantity }
    if quantity == old { return }
    try DataWrite.perform(context) {
      entry.macros = entry.macros.scaled(by: quantity / old)
      entry.quantity = quantity
    }
    notifyFoodLog(dayKeys: [entry.dayKey])
  }

  /// Changes the name and macros of an entry (a quick add, F24).
  public func updateEstimate(entryID: UUID, name: String, macros: Macros) throws {
    guard let entry = entry(id: entryID) else { throw LogError.notFound }
    try Self.validateEstimate(macros)
    try DataWrite.perform(context) {
      entry.foodName = Self.estimateName(name)
      entry.macros = macros
    }
    notifyFoodLog(dayKeys: [entry.dayKey])
  }

  /// Deletes entries and returns their snapshots for undo. Unknown IDs are ignored.
  @discardableResult
  public func deleteEntries(_ ids: [UUID]) throws -> [LogEntrySnapshot] {
    guard !ids.isEmpty else { return [] }
    let found = entries(ids: ids)
    return try delete(found)
  }

  /// Re-inserts deleted entries with their original UUIDs (undo). The food is relinked by UUID
  /// if it still exists. Snapshots whose UUID exists are skipped, so restoring twice is safe.
  public func restore(_ snapshots: [LogEntrySnapshot]) throws {
    var seen = Set<UUID>()
    let missing = snapshots.filter { snapshot in
      guard seen.insert(snapshot.uuid).inserted else { return false }
      return entry(id: snapshot.uuid) == nil
    }
    guard !missing.isEmpty else { return }
    let foods = FoodRepository(context: context)
    try DataWrite.perform(context) {
      for snapshot in missing {
        let entry = LogEntry(
          uuid: snapshot.uuid, dayKey: snapshot.dayKey, loggedAt: snapshot.loggedAt,
          timeZoneID: snapshot.timeZoneID)
        entry.food = snapshot.foodUUID.flatMap { foods.food(uuid: $0) }
        entry.foodName = snapshot.foodName
        entry.unitName = snapshot.unitName
        entry.quantity = snapshot.quantity
        entry.macros = snapshot.macros
        entry.mealID = snapshot.mealID
        entry.mealName = snapshot.mealName
        entry.batchID = snapshot.batchID
        entry.isEstimate = snapshot.isEstimate
        entry.sourceRaw = snapshot.sourceRaw
        entry.importKey = snapshot.importKey
        context.insert(entry)
      }
    }
    notifyFoodLog(dayKeys: missing.map(\.dayKey))
  }

  /// Deletes every entry of a batch (a logged meal, a copied day) and returns their snapshots.
  @discardableResult
  public func undoBatch(_ batchID: UUID) throws -> [LogEntrySnapshot] {
    try delete(entries(inBatch: batchID))
  }

  /// Copies a day's entries to another day as one batch: same snapshots, food links and meal
  /// groups, new UUIDs. A `batchID` that already has entries returns them and writes nothing.
  @discardableResult
  public func copyDay(from: DayKey, to: DayKey, batchID: UUID = UUID()) throws -> [LogEntry] {
    guard from != to else { throw LogError.sameDay }
    let existing = entries(inBatch: batchID)
    if !existing.isEmpty { return existing }
    return try copy(JournalRepository(context: context).entries(on: from), to: to, batchID: batchID)
  }

  /// Copies chosen entries (for example a meal group) to a day as one batch.
  @discardableResult
  public func copyEntries(_ ids: [UUID], to day: DayKey, batchID: UUID = UUID()) throws
    -> [LogEntry]
  {
    let existing = entries(inBatch: batchID)
    if !existing.isEmpty { return existing }
    guard !ids.isEmpty else { return [] }
    let sources = entries(ids: ids)
    guard !sources.isEmpty else { throw LogError.notFound }
    return try copy(sources, to: day, batchID: batchID)
  }

  // MARK: Day status and tags

  /// Sets whether a day's log is complete. One `DayStatus` per day.
  public func setCompletion(_ completion: DayCompletion, on day: DayKey) throws {
    let key = day.rawValue
    let statuses = try context.fetch(
      FetchDescriptor<DayStatus>(
        predicate: #Predicate { $0.dayKey == key },
        sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
    let current = statuses.first
    let duplicates = statuses.dropFirst()
    if duplicates.isEmpty {
      if let current, current.completion == completion { return }
      if current == nil && completion == .unknown { return }
    }
    let now = clock.now()
    try DataWrite.perform(context) {
      for duplicate in duplicates { context.delete(duplicate) }
      if let current {
        current.completion = completion
        current.updatedAt = now
      } else {
        context.insert(DayStatus(dayKey: key, completion: completion, updatedAt: now))
      }
    }
    notify([.dayStatus(day)])
  }

  /// Adds a tag to a day if absent, or removes every tag of that kind from the day.
  public func setTag(_ kind: DayTagKind, on day: DayKey, enabled: Bool) throws {
    let key = day.rawValue
    let raw = kind.rawValue
    let tags = try context.fetch(
      FetchDescriptor<DayTag>(predicate: #Predicate { $0.dayKey == key && $0.kindRaw == raw }))
    if enabled == !tags.isEmpty { return }
    let now = clock.now()
    try DataWrite.perform(context) {
      if enabled {
        context.insert(DayTag(dayKey: key, kind: kind, createdAt: now))
      } else {
        for tag in tags { context.delete(tag) }
      }
    }
    notify([.dayTags(day)])
  }

  // MARK: Weigh-ins

  /// Records a weigh-in, one per day (02 §3.1):
  /// - manual or watch: replaces the day's weigh-in in place and says what it replaced;
  /// - Health: the earliest sample of the day wins, and a manual, watch or imported entry
  ///   always wins over Health;
  /// - CLI import: only fills an empty day;
  /// - the same `id` again updates that record and never duplicates it.
  @discardableResult
  public func recordWeighIn(
    kg: Double, on day: DayKey, measuredAt: Date, source: WeighInSource = .manual,
    id: UUID = UUID()
  ) throws -> WeighInOutcome {
    guard kg.isFinite, Self.weightRangeKg.contains(kg) else { throw LogError.invalidWeight }
    if let record = weighIn(id: id) {
      return try update(record, kg: kg, day: day, measuredAt: measuredAt, source: source, id: id)
    }
    let key = day.rawValue
    guard let existing = WeighInRules.preferred(weighIns(dayKey: key)) else {
      let record = WeighIn(uuid: id, dayKey: key, measuredAt: measuredAt, kg: kg, source: source)
      if source == .health { record.healthSampleID = id.uuidString }
      try DataWrite.perform(context) { context.insert(record) }
      notify([.weighIn(day)])
      return .inserted(record)
    }
    switch source {
    case .manual, .watch:
      if existing.kg == kg && existing.measuredAt == measuredAt && existing.source == source {
        return .keptExisting(existing)
      }
      let previous = (kg: existing.kg, measuredAt: existing.measuredAt)
      try DataWrite.perform(context) {
        existing.kg = kg
        existing.measuredAt = measuredAt
        existing.source = source
        existing.healthSampleID = nil
      }
      notify([.weighIn(day)])
      return .replaced(existing, previousKg: previous.kg, previousMeasuredAt: previous.measuredAt)
    case .health:
      guard existing.source == .health, measuredAt < existing.measuredAt else {
        return .keptExisting(existing)
      }
      let previous = (kg: existing.kg, measuredAt: existing.measuredAt)
      try DataWrite.perform(context) {
        existing.kg = kg
        existing.measuredAt = measuredAt
        existing.healthSampleID = id.uuidString
      }
      notify([.weighIn(day)])
      return .replaced(existing, previousKg: previous.kg, previousMeasuredAt: previous.measuredAt)
    case .importCLI:
      return .keptExisting(existing)
    }
  }

  /// Deletes the day's weigh-in.
  public func deleteWeighIn(on day: DayKey) throws {
    let records = weighIns(dayKey: day.rawValue)
    guard !records.isEmpty else { return }
    try DataWrite.perform(context) {
      for record in records { context.delete(record) }
    }
    notify([.weighIn(day)])
  }

  // MARK: Snapshot logic (shared with synthetic histories)

  /// A new entry for `quantity` of `food`, with the snapshot taken now. Not inserted.
  static func makeEntry(
    food: Food, quantity: Double, day: DayKey, loggedAt: Date, timeZoneID: String,
    uuid: UUID = UUID(), mealID: UUID? = nil, mealName: String? = nil, batchID: UUID? = nil,
    source: EntrySource
  ) throws -> LogEntry {
    let macros: Macros
    do {
      macros = try Nutrition.macros(
        perBasis: food.macrosPerBasis, basis: food.basis, quantity: quantity)
    } catch Nutrition.Error.negativeQuantity {
      throw LogError.invalidQuantity
    } catch {
      throw LogError.invalidMacros
    }
    let entry = LogEntry(
      uuid: uuid, dayKey: day.rawValue, loggedAt: loggedAt, timeZoneID: timeZoneID)
    entry.food = food
    entry.foodName = food.name
    entry.unitName = food.unitName
    entry.quantity = quantity
    entry.macros = macros
    entry.mealID = mealID
    entry.mealName = mealName
    entry.batchID = batchID
    entry.source = source
    return entry
  }

  // MARK: Private

  private static func validateEstimate(_ m: Macros) throws {
    let values = [m.kcal, m.protein, m.carbs, m.fat]
    guard values.allSatisfy({ $0.isFinite && $0 >= 0 }), m.kcal > 0 else {
      throw LogError.invalidMacros
    }
  }

  private static func estimateName(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? quickAddDefaultName : trimmed
  }

  private func notify(_ changes: [StoreChange]) {
    guard let sink else { return }
    var seen = Set<StoreChange>()
    for change in changes where seen.insert(change).inserted {
      sink.storeDidChange(change)
    }
  }

  private func notifyFoodLog(dayKeys: [String]) {
    notify(dayKeys.compactMap(DayKey.init).map { .foodLog($0) })
  }

  private func entry(id: UUID) -> LogEntry? {
    var descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate { $0.uuid == id })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  private func entries(ids: [UUID]) -> [LogEntry] {
    let descriptor = FetchDescriptor<LogEntry>(
      predicate: #Predicate { ids.contains($0.uuid) }, sortBy: [SortDescriptor(\.loggedAt)])
    return (try? context.fetch(descriptor)) ?? []
  }

  private func entries(inBatch batchID: UUID) -> [LogEntry] {
    let batch: UUID? = batchID
    let descriptor = FetchDescriptor<LogEntry>(
      predicate: #Predicate { $0.batchID == batch }, sortBy: [SortDescriptor(\.loggedAt)])
    return (try? context.fetch(descriptor)) ?? []
  }

  private func delete(_ entries: [LogEntry]) throws -> [LogEntrySnapshot] {
    guard !entries.isEmpty else { return [] }
    let snapshots = entries.map(LogEntrySnapshot.init)
    try DataWrite.perform(context) {
      for entry in entries { context.delete(entry) }
    }
    notifyFoodLog(dayKeys: snapshots.map(\.dayKey))
    return snapshots
  }

  private func copy(_ sources: [LogEntry], to day: DayKey, batchID: UUID) throws -> [LogEntry] {
    guard !sources.isEmpty else { return [] }
    let now = clock.now()
    let copies = try DataWrite.perform(context) {
      sources.enumerated().map { index, source in
        let entry = LogEntry(
          dayKey: day.rawValue, loggedAt: now.addingTimeInterval(Double(index) * Self.batchSpacing),
          timeZoneID: calendar.timeZone.identifier)
        entry.food = source.food
        entry.foodName = source.foodName
        entry.unitName = source.unitName
        entry.quantity = source.quantity
        entry.macros = source.macros
        entry.mealID = source.mealID
        entry.mealName = source.mealName
        entry.batchID = batchID
        entry.isEstimate = source.isEstimate
        entry.source = .app
        context.insert(entry)
        return entry
      }
    }
    notify([.foodLog(day)])
    return copies
  }

  private func weighIn(id: UUID) -> WeighIn? {
    let sampleID: String? = id.uuidString
    var descriptor = FetchDescriptor<WeighIn>(
      predicate: #Predicate { $0.uuid == id || $0.healthSampleID == sampleID })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  private func weighIns(dayKey: String) -> [WeighIn] {
    let descriptor = FetchDescriptor<WeighIn>(predicate: #Predicate { $0.dayKey == dayKey })
    return (try? context.fetch(descriptor)) ?? []
  }

  /// The same `id` again: update that record, but never let Health or an import overwrite a
  /// record that is now manual, watch or imported.
  private func update(
    _ record: WeighIn, kg: Double, day: DayKey, measuredAt: Date, source: WeighInSource, id: UUID
  ) throws -> WeighInOutcome {
    if source == .health && record.source != .health { return .keptExisting(record) }
    if source == .importCLI && record.source != .importCLI { return .keptExisting(record) }
    let key = day.rawValue
    if record.dayKey == key && record.kg == kg && record.measuredAt == measuredAt
      && record.source == source
    {
      return .keptExisting(record)
    }
    var changes: [StoreChange] = [.weighIn(day)]
    var displaced: [WeighIn] = []
    if record.dayKey != key {
      displaced = weighIns(dayKey: key).filter { $0.persistentModelID != record.persistentModelID }
      if !displaced.isEmpty && source != .manual && source != .watch {
        return .keptExisting(record)
      }
      if let oldDay = DayKey(record.dayKey) { changes.append(.weighIn(oldDay)) }
    }
    let previous = (kg: record.kg, measuredAt: record.measuredAt)
    try DataWrite.perform(context) {
      for other in displaced { context.delete(other) }
      record.dayKey = key
      record.kg = kg
      record.measuredAt = measuredAt
      record.source = source
      record.healthSampleID = source == .health ? id.uuidString : nil
    }
    notify(changes)
    return .replaced(record, previousKg: previous.kg, previousMeasuredAt: previous.measuredAt)
  }
}

/// Which weigh-in a day keeps when it has several (02 §3.1, 04 HealthKit): a manual or watch
/// entry beats an imported one, which beats Health. Among manual or watch entries the latest
/// wins (a second entry replaces the first); among Health samples and imports the earliest.
enum WeighInRules {
  static func rank(_ source: WeighInSource) -> Int {
    switch source {
    case .manual, .watch: 2
    case .importCLI: 1
    case .health: 0
    }
  }

  static func isPreferred(_ a: WeighIn, over b: WeighIn) -> Bool {
    let ra = rank(a.source)
    let rb = rank(b.source)
    if ra != rb { return ra > rb }
    if a.measuredAt != b.measuredAt {
      return ra == 2 ? a.measuredAt > b.measuredAt : a.measuredAt < b.measuredAt
    }
    return a.uuid.uuidString < b.uuid.uuidString
  }

  static func preferred(_ records: [WeighIn]) -> WeighIn? {
    records.reduce(nil) { best, record in
      guard let best else { return record }
      return isPreferred(record, over: best) ? record : best
    }
  }
}

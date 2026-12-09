import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

// MARK: Shared fixtures for the LogService, repository, seed, dedup and synthetic suites.

/// A fresh in-memory store with the seed foods and starter meals, a fixed clock, a fixed time
/// zone and a recording sink.
@MainActor
final class CoreEnv {
  static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
    return calendar
  }()
  static let today = DayKey(year: 2026, month: 12, day: 6)

  final class Sink: StoreChangeSink {
    var changes: [StoreChange] = []
    func storeDidChange(_ change: StoreChange) { changes.append(change) }
  }

  let container: ModelContainer
  let sink = Sink()
  let clock: FixedClock
  let service: LogService
  var context: ModelContext { container.mainContext }

  init(now: Date = CoreEnv.date(CoreEnv.today, 12, 0), seed: Bool = true) throws {
    container = try GainStore.makeContainer(.inMemory)
    clock = FixedClock(now)
    service = LogService(
      context: container.mainContext, clock: clock, calendar: Self.calendar, sink: sink)
    if seed {
      try Seeder.seedIfEmpty(container.mainContext)
      try Seeder.addStarterMeals(container.mainContext)
    }
  }

  static func date(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(
      from: DateComponents(
        year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))!
  }

  func food(_ name: String) -> Food {
    FoodRepository(context: context).all(includeArchived: true).first { $0.name == name }!
  }

  func meal(_ name: String) -> Meal {
    MealRepository(context: context).all(includeArchived: true).first { $0.name == name }!
  }

  func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
    try context.fetchCount(FetchDescriptor<T>())
  }

  func entries(on day: DayKey = CoreEnv.today) -> [LogEntry] {
    JournalRepository(context: context).entries(on: day)
  }
}

func roughlyEqual(_ a: Double, _ b: Double, tolerance: Double = 1e-9) -> Bool {
  abs(a - b) <= tolerance
}

func roughlyEqual(_ a: Macros, _ b: Macros, tolerance: Double = 1e-9) -> Bool {
  roughlyEqual(a.kcal, b.kcal, tolerance: tolerance)
    && roughlyEqual(a.protein, b.protein, tolerance: tolerance)
    && roughlyEqual(a.carbs, b.carbs, tolerance: tolerance)
    && roughlyEqual(a.fat, b.fat, tolerance: tolerance)
}

// MARK: Food log

@Suite("LogService food log")
@MainActor
struct LogServiceFoodTests {
  let day = CoreEnv.today

  @Test func logFoodSnapshotsTheFood() throws {
    let env = try CoreEnv()
    let oats = env.food("Oats (dry)")
    let breakfast = env.meal("Breakfast")
    let batch = UUID()
    let entry = try env.service.logFood(
      oats, quantity: 80, on: day, meal: breakfast, batchID: batch, source: .widget)
    #expect(entry.foodName == "Oats (dry)")
    #expect(entry.unitName == "g")
    #expect(entry.quantity == 80)
    #expect(roughlyEqual(entry.macros, Macros(kcal: 300, protein: 10.4, carbs: 48, fat: 5.6)))
    #expect(entry.dayKey == "2026-12-06")
    #expect(entry.loggedAt == env.clock.now())
    #expect(entry.timeZoneID == "Europe/Vienna")
    #expect(entry.food?.uuid == oats.uuid)
    #expect(entry.mealID == breakfast.uuid)
    #expect(entry.mealName == "Breakfast")
    #expect(entry.batchID == batch)
    #expect(entry.source == .widget)
    #expect(!entry.isEstimate)
    #expect(oats.lastUsedAt == env.clock.now())
    #expect(oats.lastQuantity == 80)
    #expect(env.sink.changes == [.foodLog(day)])
    #expect(!env.context.hasChanges)
  }

  @Test func logFoodScalesUnitFoodsByCount() throws {
    let env = try CoreEnv()
    let entry = try env.service.logFood(env.food("Egg"), quantity: 2, on: day)
    #expect(entry.unitName == "egg")
    #expect(roughlyEqual(entry.macros, Macros(kcal: 156, protein: 13, carbs: 1, fat: 11)))
  }

  @Test(arguments: [0.0, -5, .nan, .infinity])
  func logFoodRejectsInvalidQuantity(_ quantity: Double) throws {
    let env = try CoreEnv()
    #expect(throws: LogError.invalidQuantity) {
      try env.service.logFood(env.food("Banana"), quantity: quantity, on: day)
    }
    #expect(try env.count(LogEntry.self) == 0)
    #expect(env.sink.changes.isEmpty)
  }

  @Test func logFoodTwiceWithTheSameIDLogsOnce() throws {
    let env = try CoreEnv()
    let id = UUID()
    let first = try env.service.logFood(env.food("Banana"), quantity: 118, on: day, entryID: id)
    let second = try env.service.logFood(env.food("Banana"), quantity: 118, on: day, entryID: id)
    #expect(first.persistentModelID == second.persistentModelID)
    #expect(try env.count(LogEntry.self) == 1)
    #expect(env.sink.changes == [.foodLog(day)])
  }

  @Test func editingOrDeletingTheFoodNeverRewritesHistory() throws {
    let env = try CoreEnv()
    let banana = try FoodRepository(context: env.context).create(
      name: "Plantain", macros: Macros(kcal: 120, protein: 1, carbs: 30, fat: 0.5),
      basis: .per100g, unitName: "g")
    let entry = try env.service.logFood(banana, quantity: 200, on: day)
    banana.kcal = 999
    banana.name = "Changed"
    try FoodRepository(context: env.context).save()
    #expect(entry.kcal == 240)
    #expect(entry.foodName == "Plantain")
    try FoodRepository(context: env.context).remove(banana)
    #expect(try env.count(LogEntry.self) == 1)
    #expect(entry.food == nil)
    #expect(entry.kcal == 240)
    #expect(entry.foodName == "Plantain")
  }
}

// MARK: Meals

@Suite("LogService meals")
@MainActor
struct LogServiceMealTests {
  let day = CoreEnv.today

  @Test func logMealLogsEveryComponentAsOneBatch() throws {
    let env = try CoreEnv()
    let breakfast = env.meal("Breakfast")
    let batch = UUID()
    let entries = try env.service.logMeal(breakfast, on: day, batchID: batch, source: .intent)
    #expect(entries.count == 4)
    #expect(entries.allSatisfy { $0.batchID == batch && $0.mealID == breakfast.uuid })
    #expect(entries.allSatisfy { $0.mealName == "Breakfast" && $0.source == .intent })
    #expect(entries.map(\.foodName) == breakfast.orderedComponents.map { $0.food!.name })
    let total = entries.map(\.macros).sum()
    #expect(roughlyEqual(total, MealRepository(context: env.context).macros(of: breakfast)))
    #expect(env.entries().map(\.uuid) == entries.map(\.uuid))
    #expect(env.sink.changes == [.foodLog(day)])
  }

  @Test func logMealDoesNotChangeRecents() throws {
    let env = try CoreEnv()
    try env.service.logMeal(env.meal("Snack"), on: day)
    #expect(FoodRepository(context: env.context).recents().isEmpty)
  }

  @Test func multiplierScalesAndOverridesAreFinal() throws {
    let env = try CoreEnv()
    let lunch = env.meal("Lunch")
    let components = lunch.orderedComponents
    let rice = components[0]
    let oil = components[2]
    let entries = try env.service.logMeal(
      lunch, multiplier: 1.5, quantityOverrides: [rice.uuid: 100, oil.uuid: 0], on: day)
    #expect(entries.count == 2)
    #expect(entries[0].foodName == "Rice (cooked)")
    #expect(entries[0].quantity == 100)
    #expect(entries[1].foodName == "Ground beef (10% fat, cooked)")
    #expect(entries[1].quantity == 225)
    #expect(roughlyEqual(entries[1].kcal, 217 * 2.25))
  }

  @Test func componentsWithoutAFoodAreSkipped() throws {
    let env = try CoreEnv()
    let snack = env.meal("Snack")
    let honey = env.food("Honey")
    env.context.delete(honey)
    try env.context.save()
    let entries = try env.service.logMeal(snack, on: day)
    #expect(entries.map(\.foodName) == ["Quark (low fat)"])
  }

  @Test func aMealWithEveryComponentSkippedWritesNothing() throws {
    let env = try CoreEnv()
    let snack = env.meal("Snack")
    let overrides = Dictionary(uniqueKeysWithValues: snack.orderedComponents.map { ($0.uuid, 0.0) })
    #expect(try env.service.logMeal(snack, quantityOverrides: overrides, on: day).isEmpty)
    #expect(try env.count(LogEntry.self) == 0)
    #expect(env.sink.changes.isEmpty)
  }

  @Test(arguments: [0.0, -1, .nan, .infinity])
  func invalidMultiplierIsRejected(_ multiplier: Double) throws {
    let env = try CoreEnv()
    #expect(throws: LogError.invalidMultiplier) {
      try env.service.logMeal(env.meal("Lunch"), multiplier: multiplier, on: day)
    }
    #expect(try env.count(LogEntry.self) == 0)
  }

  @Test(arguments: [-1.0, .nan, .infinity])
  func invalidOverrideIsRejected(_ quantity: Double) throws {
    let env = try CoreEnv()
    let lunch = env.meal("Lunch")
    #expect(throws: LogError.invalidQuantity) {
      try env.service.logMeal(
        lunch, quantityOverrides: [lunch.orderedComponents[0].uuid: quantity], on: day)
    }
    #expect(try env.count(LogEntry.self) == 0)
  }

  @Test func doubleTapWithTheSameBatchLogsOnce() throws {
    let env = try CoreEnv()
    let batch = UUID()
    let first = try env.service.logMeal(env.meal("Dinner"), on: day, batchID: batch)
    let second = try env.service.logMeal(
      env.meal("Dinner"), multiplier: 2, on: day, batchID: batch)
    #expect(first.map(\.uuid) == second.map(\.uuid))
    #expect(try env.count(LogEntry.self) == 3)
    #expect(env.sink.changes == [.foodLog(day)])
  }
}

// MARK: Quick add and edits

@Suite("LogService quick add and edits")
@MainActor
struct LogServiceEditTests {
  let day = CoreEnv.today

  @Test func quickAddIsAnEstimateWithoutFood() throws {
    let env = try CoreEnv()
    let entry = try env.service.quickAdd(
      name: "  Restaurant ", macros: Macros(kcal: 900, protein: 40, carbs: 0, fat: 0), on: day)
    #expect(entry.foodName == "Restaurant")
    #expect(entry.isEstimate)
    #expect(entry.food == nil)
    #expect(entry.quantity == 1)
    #expect(entry.unitName == "estimate")
    #expect(entry.kcal == 900 && entry.protein == 40)
    #expect(env.sink.changes == [.foodLog(day)])
  }

  @Test func quickAddWithoutANameIsNamedQuickAdd() throws {
    let env = try CoreEnv()
    let entry = try env.service.quickAdd(
      name: "  ", macros: Macros(kcal: 300, protein: 0, carbs: 0, fat: 0), on: day)
    #expect(entry.foodName == "Quick add")
  }

  @Test(arguments: [
    Macros(kcal: 0, protein: 10, carbs: 0, fat: 0),
    Macros(kcal: -10, protein: 0, carbs: 0, fat: 0),
    Macros(kcal: 100, protein: -1, carbs: 0, fat: 0),
    Macros(kcal: 100, protein: 0, carbs: .nan, fat: 0),
    Macros(kcal: .infinity, protein: 0, carbs: 0, fat: 0),
  ])
  func quickAddRejectsInvalidMacros(_ macros: Macros) throws {
    let env = try CoreEnv()
    #expect(throws: LogError.invalidMacros) {
      try env.service.quickAdd(name: "X", macros: macros, on: day)
    }
    #expect(try env.count(LogEntry.self) == 0)
  }

  @Test func quickAddTwiceWithTheSameIDLogsOnce() throws {
    let env = try CoreEnv()
    let id = UUID()
    let macros = Macros(kcal: 500, protein: 20, carbs: 50, fat: 20)
    try env.service.quickAdd(name: "A", macros: macros, on: day, entryID: id)
    try env.service.quickAdd(name: "A", macros: macros, on: day, entryID: id)
    #expect(try env.count(LogEntry.self) == 1)
  }

  @Test func updateQuantityScalesTheSnapshotNotTheFood() throws {
    let env = try CoreEnv()
    let rice = env.food("Rice (cooked)")
    let entry = try env.service.logFood(rice, quantity: 150, on: day)
    rice.kcal = 1000
    try env.context.save()
    env.sink.changes.removeAll()
    try env.service.updateQuantity(entryID: entry.uuid, to: 300)
    #expect(entry.quantity == 300)
    #expect(roughlyEqual(entry.macros, Macros(kcal: 390, protein: 8.1, carbs: 84, fat: 0.9)))
    #expect(env.sink.changes == [.foodLog(day)])
  }

  @Test func updateQuantityErrors() throws {
    let env = try CoreEnv()
    let entry = try env.service.logFood(env.food("Egg"), quantity: 2, on: day)
    #expect(throws: LogError.notFound) { try env.service.updateQuantity(entryID: UUID(), to: 1) }
    #expect(throws: LogError.invalidQuantity) {
      try env.service.updateQuantity(entryID: entry.uuid, to: 0)
    }
    #expect(throws: LogError.invalidQuantity) {
      try env.service.updateQuantity(entryID: entry.uuid, to: .nan)
    }
    #expect(entry.quantity == 2)
  }

  @Test func updateEstimateChangesNameAndMacros() throws {
    let env = try CoreEnv()
    let entry = try env.service.quickAdd(
      name: "Cafe", macros: Macros(kcal: 400, protein: 10, carbs: 40, fat: 20), on: day)
    try env.service.updateEstimate(
      entryID: entry.uuid, name: "Cafe lunch",
      macros: Macros(kcal: 650, protein: 30, carbs: 60, fat: 30))
    #expect(entry.foodName == "Cafe lunch")
    #expect(entry.kcal == 650)
    #expect(throws: LogError.invalidMacros) {
      try env.service.updateEstimate(entryID: entry.uuid, name: "X", macros: .zero)
    }
    #expect(throws: LogError.notFound) {
      try env.service.updateEstimate(
        entryID: UUID(), name: "X", macros: Macros(kcal: 1, protein: 0, carbs: 0, fat: 0))
    }
  }
}

// MARK: Delete, restore, undo, copy

@Suite("LogService undo and copy")
@MainActor
struct LogServiceUndoCopyTests {
  let day = CoreEnv.today

  @Test func deleteReturnsFullSnapshotsAndRestoreRelinks() throws {
    let env = try CoreEnv()
    let breakfast = env.meal("Breakfast")
    let batch = UUID()
    let entries = try env.service.logMeal(breakfast, on: day, batchID: batch)
    let original = entries.map { LogEntrySnapshot($0) }
    let ids = entries.map(\.uuid)
    env.sink.changes.removeAll()

    let snapshots = try env.service.deleteEntries(ids)
    #expect(Set(snapshots) == Set(original))
    #expect(snapshots.allSatisfy { $0.foodUUID != nil && $0.batchID == batch })
    #expect(snapshots.first?.mealName == "Breakfast")
    #expect(try env.count(LogEntry.self) == 0)
    #expect(env.sink.changes == [.foodLog(day)])

    try env.service.restore(snapshots)
    try env.service.restore(snapshots)
    let restored = env.entries()
    #expect(restored.count == 4)
    #expect(Set(restored.map(\.uuid)) == Set(ids))
    #expect(Set(restored.map { LogEntrySnapshot($0) }) == Set(original))
    #expect(restored.allSatisfy { $0.food != nil })
  }

  @Test func restoreKeepsTheSnapshotWhenTheFoodIsGone() throws {
    let env = try CoreEnv()
    let food = try FoodRepository(context: env.context).create(
      name: "Shake", macros: Macros(kcal: 100, protein: 5, carbs: 10, fat: 3), basis: .per100g,
      unitName: "g")
    let entry = try env.service.logFood(food, quantity: 300, on: day)
    let snapshots = try env.service.deleteEntries([entry.uuid])
    try FoodRepository(context: env.context).remove(food)
    try env.service.restore(snapshots)
    let restored = try #require(env.entries().first)
    #expect(restored.food == nil)
    #expect(restored.foodName == "Shake")
    #expect(restored.kcal == 300)
  }

  @Test func deletingUnknownEntriesIsANoOp() throws {
    let env = try CoreEnv()
    #expect(try env.service.deleteEntries([UUID()]).isEmpty)
    #expect(try env.service.deleteEntries([]).isEmpty)
    #expect(env.sink.changes.isEmpty)
  }

  @Test func undoBatchRemovesTheWholeMeal() throws {
    let env = try CoreEnv()
    let batch = UUID()
    try env.service.logMeal(env.meal("Lunch"), on: day, batchID: batch)
    try env.service.logFood(env.food("Banana"), quantity: 100, on: day)
    let snapshots = try env.service.undoBatch(batch)
    #expect(snapshots.count == 3)
    #expect(env.entries().map(\.foodName) == ["Banana"])
    #expect(try env.service.undoBatch(batch).isEmpty)
    try env.service.restore(snapshots)
    #expect(env.entries().count == 4)
  }

  @Test func copyDayRejectsTheSameDay() throws {
    let env = try CoreEnv()
    #expect(throws: LogError.sameDay) { try env.service.copyDay(from: day, to: day) }
  }

  @Test func copyDayCopiesSnapshotsWithNewIDs() throws {
    let env = try CoreEnv()
    let yesterday = day.adding(days: -1)
    let source = try env.service.logMeal(env.meal("Dinner"), on: yesterday)
    let later = LogService(
      context: env.context, clock: FixedClock(env.clock.now().addingTimeInterval(60)),
      calendar: CoreEnv.calendar)
    try later.quickAdd(
      name: "Bar", macros: Macros(kcal: 200, protein: 10, carbs: 20, fat: 8), on: yesterday)
    env.sink.changes.removeAll()
    let batch = UUID()
    let copies = try env.service.copyDay(from: yesterday, to: day, batchID: batch)
    #expect(copies.count == 4)
    #expect(copies.allSatisfy { $0.dayKey == day.rawValue && $0.batchID == batch })
    #expect(Set(copies.map(\.uuid)).isDisjoint(with: Set(source.map(\.uuid))))
    #expect(copies.prefix(3).map { $0.food?.uuid } == source.map { $0.food?.uuid })
    #expect(
      copies.prefix(3).allSatisfy { $0.mealName == "Dinner" && $0.mealID == source[0].mealID })
    #expect(copies[3].isEstimate && copies[3].foodName == "Bar")
    #expect(
      roughlyEqual(copies.map(\.macros).sum(), env.entries(on: yesterday).map(\.macros).sum()))
    #expect(env.sink.changes == [.foodLog(day)])

    let again = try env.service.copyDay(from: yesterday, to: day, batchID: batch)
    #expect(again.map(\.uuid) == copies.map(\.uuid))
    #expect(env.entries().count == 4)
  }

  @Test func copyingAnEmptyDayWritesNothing() throws {
    let env = try CoreEnv()
    #expect(try env.service.copyDay(from: day.adding(days: -3), to: day).isEmpty)
    #expect(env.sink.changes.isEmpty)
  }

  @Test func copyEntriesCopiesAMealGroup() throws {
    let env = try CoreEnv()
    let yesterday = day.adding(days: -1)
    let snack = try env.service.logMeal(env.meal("Snack"), on: yesterday)
    try env.service.logMeal(env.meal("Lunch"), on: yesterday)
    let batch = UUID()
    let copies = try env.service.copyEntries(snack.map(\.uuid), to: day, batchID: batch)
    #expect(copies.map(\.foodName) == ["Quark (low fat)", "Honey"])
    #expect(try env.service.copyEntries(snack.map(\.uuid), to: day, batchID: batch).count == 2)
    #expect(env.entries().count == 2)
    #expect(throws: LogError.notFound) { try env.service.copyEntries([UUID()], to: day) }
    #expect(try env.service.copyEntries([], to: day).isEmpty)
  }
}

// MARK: Day status, tags, today

@Suite("LogService days")
@MainActor
struct LogServiceDayTests {
  let day = CoreEnv.today

  @Test func setCompletionKeepsOneStatusPerDay() throws {
    let env = try CoreEnv()
    try env.service.setCompletion(.unknown, on: day)
    #expect(try env.count(DayStatus.self) == 0)
    try env.service.setCompletion(.complete, on: day)
    try env.service.setCompletion(.complete, on: day)
    try env.service.setCompletion(.partial, on: day)
    #expect(try env.count(DayStatus.self) == 1)
    #expect(JournalRepository(context: env.context).completion(on: day) == .partial)
    #expect(env.sink.changes == [.dayStatus(day), .dayStatus(day)])
  }

  @Test func setCompletionRemovesDuplicateStatuses() throws {
    let env = try CoreEnv()
    env.context.insert(
      DayStatus(dayKey: day.rawValue, completion: .partial, updatedAt: .distantPast))
    env.context.insert(DayStatus(dayKey: day.rawValue, completion: .complete, updatedAt: Date()))
    try env.context.save()
    try env.service.setCompletion(.complete, on: day)
    #expect(try env.count(DayStatus.self) == 1)
    #expect(JournalRepository(context: env.context).completion(on: day) == .complete)
  }

  @Test func setTagInsertsOnceAndRemovesAll() throws {
    let env = try CoreEnv()
    try env.service.setTag(.sick, on: day, enabled: true)
    try env.service.setTag(.sick, on: day, enabled: true)
    try env.service.setTag(.travelling, on: day, enabled: true)
    #expect(try env.count(DayTag.self) == 2)
    env.context.insert(DayTag(dayKey: day.rawValue, kind: .sick))
    try env.context.save()
    try env.service.setTag(.sick, on: day, enabled: false)
    try env.service.setTag(.sick, on: day, enabled: false)
    #expect(JournalRepository(context: env.context).tags(on: day) == [.travelling])
    #expect(env.sink.changes == [.dayTags(day), .dayTags(day), .dayTags(day)])
  }

  @Test func todayUsesTheProfileDayStartHour() throws {
    let env = try CoreEnv(now: CoreEnv.date(CoreEnv.today, 2, 30))
    #expect(env.service.today() == day)
    let profile = try ProfileRepository(context: env.context).ensure()
    profile.dayStartHour = 3
    try env.context.save()
    #expect(env.service.today() == day.adding(days: -1))
  }

  @Test func todayFollowsTheCalendarTimeZone() throws {
    let container = try GainStore.makeContainer(.inMemory)
    var tokyo = Calendar(identifier: .gregorian)
    tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
    // 20:00 in Vienna on Dec 6 is 04:00 on Dec 7 in Tokyo.
    let service = LogService(
      context: container.mainContext, clock: FixedClock(CoreEnv.date(CoreEnv.today, 20)),
      calendar: tokyo)
    #expect(service.today() == day.adding(days: 1))
    let entry = try service.quickAdd(
      name: "X", macros: Macros(kcal: 1, protein: 0, carbs: 0, fat: 0), on: service.today())
    #expect(entry.timeZoneID == "Asia/Tokyo")
  }
}

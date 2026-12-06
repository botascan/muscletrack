import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("Deduplicator")
@MainActor
struct DeduplicatorTests {
  let day = CoreEnv.today

  @Test func cleanStoreRemovesNothing() throws {
    let env = try CoreEnv()
    try env.service.logMeal(env.meal("Lunch"), on: day)
    try env.service.recordWeighIn(kg: 70, on: day, measuredAt: CoreEnv.date(day, 7))
    #expect(try Deduplicator.run(env.context) == 0)
  }

  @Test func keepsTheOldestProfile() throws {
    let env = try CoreEnv(seed: false)
    for (seconds, hour) in [(300.0, 3), (100, 1), (200, 2)] {
      let p = Profile()
      p.createdAt = Date(timeIntervalSince1970: seconds)
      p.dayStartHour = hour
      env.context.insert(p)
    }
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 2)
    #expect(try env.context.fetch(FetchDescriptor<Profile>()).map(\.dayStartHour) == [1])
  }

  @Test func keepsOneBackupState() throws {
    let env = try CoreEnv(seed: false)
    let empty = BackupState()
    let configured = BackupState()
    configured.folderBookmark = Data([1, 2, 3])
    configured.lastBackupAt = Date(timeIntervalSince1970: 10)
    env.context.insert(empty)
    env.context.insert(configured)
    env.context.insert(BackupState())
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 2)
    let left = try env.context.fetch(FetchDescriptor<BackupState>())
    #expect(left.count == 1 && left.first?.folderBookmark == Data([1, 2, 3]))
  }

  @Test func keepsTheNewestDayStatusPerDay() throws {
    let env = try CoreEnv(seed: false)
    let key = day.rawValue
    env.context.insert(
      DayStatus(dayKey: key, completion: .complete, updatedAt: Date(timeIntervalSince1970: 1)))
    env.context.insert(
      DayStatus(dayKey: key, completion: .partial, updatedAt: Date(timeIntervalSince1970: 3)))
    env.context.insert(
      DayStatus(dayKey: key, completion: .unknown, updatedAt: Date(timeIntervalSince1970: 2)))
    env.context.insert(DayStatus(dayKey: "2026-12-05", completion: .complete))
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 2)
    #expect(try env.count(DayStatus.self) == 2)
    #expect(JournalRepository(context: env.context).completion(on: day) == .partial)
  }

  @Test func keepsOneTagPerDayAndKind() throws {
    let env = try CoreEnv(seed: false)
    let key = day.rawValue
    env.context.insert(DayTag(dayKey: key, kind: .sick))
    env.context.insert(DayTag(dayKey: key, kind: .sick))
    env.context.insert(DayTag(dayKey: key, kind: .travelling))
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 1)
    #expect(JournalRepository(context: env.context).tags(on: day) == [.sick, .travelling])
  }

  @Test func keepsTheWeighInTheRulesWouldKeep() throws {
    let env = try CoreEnv(seed: false)
    let key = day.rawValue
    env.context.insert(
      WeighIn(dayKey: key, measuredAt: CoreEnv.date(day, 6), kg: 69, source: .health))
    env.context.insert(
      WeighIn(dayKey: key, measuredAt: CoreEnv.date(day, 7), kg: 70, source: .manual))
    env.context.insert(
      WeighIn(dayKey: key, measuredAt: CoreEnv.date(day, 8), kg: 70.3, source: .watch))
    let other = day.adding(days: -1)
    env.context.insert(
      WeighIn(dayKey: other.rawValue, measuredAt: CoreEnv.date(other, 9), kg: 68.9, source: .health)
    )
    env.context.insert(
      WeighIn(dayKey: other.rawValue, measuredAt: CoreEnv.date(other, 6), kg: 68.5, source: .health)
    )
    env.context.insert(
      WeighIn(
        dayKey: other.rawValue, measuredAt: CoreEnv.date(other, 12), kg: 68.7, source: .importCLI))
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 4)
    let left = try env.context.fetch(FetchDescriptor<WeighIn>(sortBy: [SortDescriptor(\.dayKey)]))
    #expect(left.map(\.kg) == [68.7, 70.3])
  }

  @Test func keepsOneLogEntryPerUUID() throws {
    let env = try CoreEnv()
    let entry = try env.service.logFood(env.food("Banana"), quantity: 118, on: day)
    let copy = LogEntry(
      uuid: entry.uuid, dayKey: entry.dayKey, loggedAt: entry.loggedAt, timeZoneID: entry.timeZoneID
    )
    copy.foodName = entry.foodName
    copy.macros = entry.macros
    env.context.insert(copy)
    env.context.insert(
      LogEntry(uuid: entry.uuid, dayKey: entry.dayKey, loggedAt: entry.loggedAt, timeZoneID: ""))
    try env.service.logFood(env.food("Egg"), quantity: 1, on: day)
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 2)
    let left = env.entries()
    #expect(left.count == 2)
    #expect(left.first { $0.uuid == entry.uuid }?.food != nil)
  }

  @Test func keepsOneFoodPerUUIDAndMovesReferences() throws {
    let env = try CoreEnv()
    let milk = env.food("Milk (full fat)")
    let twin = Food(
      name: milk.name, kcal: milk.kcal, protein: milk.protein, carbs: milk.carbs, fat: milk.fat,
      basis: .per100g, unitName: "g")
    twin.uuid = milk.uuid
    env.context.insert(twin)
    let shake = try MealRepository(context: env.context).create(
      name: "Shake", components: [(twin, 300)])
    let entry = try env.service.logFood(twin, quantity: 200, on: day)
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 1)
    let foods = try env.context.fetch(
      FetchDescriptor<Food>(predicate: #Predicate { $0.name == "Milk (full fat)" }))
    #expect(foods.count == 1)
    let kept = try #require(foods.first)
    #expect(
      env.meal("Breakfast").orderedComponents[1].food?.persistentModelID == kept.persistentModelID)
    #expect(shake.orderedComponents.first?.food?.persistentModelID == kept.persistentModelID)
    #expect(entry.food?.persistentModelID == kept.persistentModelID)
  }

  @Test func keepsOneMealPerUUID() throws {
    let env = try CoreEnv()
    let snack = env.meal("Snack")
    let twin = Meal(name: "Snack", sortOrder: snack.sortOrder)
    twin.uuid = snack.uuid
    env.context.insert(twin)
    try env.context.save()
    #expect(try Deduplicator.run(env.context) == 1)
    let left = try #require(MealRepository(context: env.context).meal(uuid: snack.uuid))
    #expect(left.orderedComponents.count == 2)
    #expect(MealRepository(context: env.context).all().count == 5)
  }
}

import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("Schema")
@MainActor
struct SchemaTests {
  @Test func inMemoryStoreOpensAndSavesEveryModel() throws {
    let container = try GainStore.makeContainer(.inMemory)
    let context = container.mainContext
    let food = Food(
      name: "Egg", kcal: 78, protein: 6.5, carbs: 0.5, fat: 5.5, basis: .perUnit, unitName: "egg")
    let meal = Meal(name: "Dinner")
    let component = MealComponent(food: food, quantity: 2)
    component.meal = meal
    context.insert(food)
    context.insert(meal)
    context.insert(Profile())
    context.insert(TargetSet(effectiveDayKey: "2026-12-06"))
    let entry = LogEntry(dayKey: "2026-12-06", loggedAt: Date(), timeZoneID: "UTC")
    entry.food = food
    context.insert(entry)
    context.insert(DayStatus(dayKey: "2026-12-06", completion: .complete))
    context.insert(DayTag(dayKey: "2026-12-06", kind: .sick))
    context.insert(WeighIn(dayKey: "2026-12-06", measuredAt: Date(), kg: 70, source: .manual))
    context.insert(BackupState())
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<Food>()) == 1)
    #expect(meal.orderedComponents.first?.food?.name == "Egg")
    // Deleting a food never deletes history: the entry keeps its snapshot.
    context.delete(food)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<LogEntry>()) == 1)
  }

  @Test func onDiskStoreReopensWithData() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appending(path: "test.store")
    do {
      let c = try GainStore.makeContainer(.file(url))
      c.mainContext.insert(
        WeighIn(dayKey: "2026-12-06", measuredAt: Date(), kg: 70.2, source: .manual))
      try c.mainContext.save()
    }
    let c2 = try GainStore.makeContainer(.file(url))
    let all = try c2.mainContext.fetch(FetchDescriptor<WeighIn>())
    #expect(all.map(\.kg) == [70.2])
  }
}

import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("JournalRepository")
@MainActor
struct JournalRepositoryTests {
  let day = CoreEnv.today

  @Test func entriesAreOrderedByTimeLoggedAndTotalled() throws {
    let env = try CoreEnv()
    let morning = LogService(
      context: env.context, clock: FixedClock(CoreEnv.date(day, 8)), calendar: CoreEnv.calendar)
    try env.service.logFood(env.food("Banana"), quantity: 118, on: day)  // 12:00
    try morning.logMeal(env.meal("Breakfast"), on: day)
    try env.service.logFood(env.food("Banana"), quantity: 100, on: day.adding(days: 1))
    let repo = JournalRepository(context: env.context)
    #expect(
      repo.entries(on: day).map(\.foodName) == [
        "Oats (dry)", "Milk (full fat)", "Banana", "Peanut butter", "Banana",
      ])
    let expected =
      MealRepository(context: env.context).macros(of: env.meal("Breakfast"))
      + Macros(kcal: 105.02, protein: 1.298, carbs: 27.14, fat: 0.354)
    #expect(roughlyEqual(repo.totals(on: day), expected))
    #expect(repo.totals(on: day.adding(days: 5)) == .zero)
  }

  @Test func summariesAggregateByDayWithStatusAndTags() throws {
    let env = try CoreEnv()
    let repo = JournalRepository(context: env.context)
    let d1 = day.adding(days: -2)
    let d2 = day.adding(days: -1)
    try env.service.logMeal(env.meal("Lunch"), on: d1)
    try env.service.logMeal(env.meal("Snack"), on: d1)
    try env.service.setCompletion(.complete, on: d1)
    try env.service.setTag(.sick, on: d2, enabled: true)
    try env.service.setTag(.routineChange, on: d2, enabled: true)
    try env.service.setCompletion(.partial, on: d2)
    // Outside the range on both sides.
    try env.service.logMeal(env.meal("Lunch"), on: d1.adding(days: -1))
    try env.service.logMeal(env.meal("Lunch"), on: day.adding(days: 1))
    try env.service.setTag(.travelling, on: day.adding(days: 1), enabled: true)

    let summaries = repo.summaries(from: d1, through: day)
    #expect(Set(summaries.keys) == [d1, d2])
    let s1 = try #require(summaries[d1])
    #expect(s1.entryCount == 5)
    #expect(s1.completion == .complete && s1.tags.isEmpty)
    let lunchAndSnack = Macros(kcal: 875.84, protein: 73.113, carbs: 69.22, fat: 33.2)
    #expect(roughlyEqual(s1.macros, lunchAndSnack, tolerance: 1e-6))
    let s2 = try #require(summaries[d2])
    #expect(s2.entryCount == 0 && s2.macros == .zero)
    #expect(s2.completion == .partial && s2.tags == [.sick, .routineChange])
    #expect(repo.summaries(from: day, through: d1).isEmpty)
  }

  @Test func daySumsDoNotDependOnOrder() {
    let items = [
      Macros(kcal: 0.1, protein: 0.7, carbs: 1e-17, fat: 3),
      Macros(kcal: 0.2, protein: 0.1, carbs: 1, fat: 0.3),
      Macros(kcal: 0.3, protein: 0.2, carbs: 1e17, fat: 0.6),
    ]
    let sums = [items, items.reversed(), [items[1], items[0], items[2]]].map {
      JournalRepository.canonicalSum($0)
    }
    #expect(Set(sums).count == 1)
  }

  @Test func newestStatusWinsWhenDuplicated() throws {
    let env = try CoreEnv(seed: false)
    env.context.insert(
      DayStatus(
        dayKey: day.rawValue, completion: .partial, updatedAt: Date(timeIntervalSince1970: 1)))
    env.context.insert(
      DayStatus(
        dayKey: day.rawValue, completion: .complete, updatedAt: Date(timeIntervalSince1970: 2)))
    try env.context.save()
    let repo = JournalRepository(context: env.context)
    #expect(repo.completion(on: day) == .complete)
    #expect(repo.summaries(from: day, through: day)[day]?.completion == .complete)
    #expect(repo.completion(on: day.adding(days: 1)) == .unknown)
    #expect(repo.tags(on: day).isEmpty)
  }

  /// Two years of 15 entries a day: summaries over 730 days must stay under a second.
  @Test func summariesOverTwoYearsAreFast() throws {
    let env = try CoreEnv(seed: false)
    let first = day.adding(days: -729)
    let loggedAt = CoreEnv.date(day, 12)
    for offset in 0..<730 {
      let key = first.adding(days: offset).rawValue
      for index in 0..<15 {
        let entry = LogEntry(dayKey: key, loggedAt: loggedAt, timeZoneID: "Europe/Vienna")
        entry.foodName = "Food \(index)"
        entry.quantity = 100
        entry.macros = Macros(kcal: 200, protein: 10, carbs: 25, fat: 6)
        env.context.insert(entry)
      }
      if offset % 3 == 0 { env.context.insert(DayStatus(dayKey: key, completion: .complete)) }
      if offset % 30 == 0 { env.context.insert(DayTag(dayKey: key, kind: .sick)) }
    }
    try env.context.save()
    #expect(try env.count(LogEntry.self) == 10_950)

    let repo = JournalRepository(context: env.context)
    var summaries: [DayKey: DaySummary] = [:]
    let elapsed = ContinuousClock().measure {
      summaries = repo.summaries(from: first, through: day)
    }
    print("PERF summaries(730 days x 15 entries) took \(elapsed)")
    #expect(summaries.count == 730)
    #expect(
      summaries.values.allSatisfy { $0.entryCount == 15 && roughlyEqual($0.macros.kcal, 3000) })
    #expect(summaries[first]?.completion == .complete && summaries[first]?.tags == [.sick])
    #expect(elapsed < .seconds(1))
  }
}

@Suite("WeighInRepository")
@MainActor
struct WeighInRepositoryTests {
  let day = CoreEnv.today

  @Test func readsOnePerDayInRange() throws {
    let env = try CoreEnv(seed: false)
    for offset in [-10, -7, -3, 0] {
      let d = day.adding(days: offset)
      try env.service.recordWeighIn(
        kg: 70 + Double(offset) / 10, on: d, measuredAt: CoreEnv.date(d, 7))
    }
    let repo = WeighInRepository(context: env.context)
    #expect(repo.weighIn(on: day)?.kg == 70)
    #expect(repo.weighIn(on: day.adding(days: -1)) == nil)
    #expect(
      repo.all(from: day.adding(days: -7), through: day.adding(days: -1)).map(\.kg) == [69.3, 69.7])
    #expect(repo.latest()?.dayKey == day.rawValue)
    #expect(
      repo.points(from: day.adding(days: -10), through: day) == [
        WeightPoint(day: day.adding(days: -10), kg: 69),
        WeightPoint(day: day.adding(days: -7), kg: 69.3),
        WeightPoint(day: day.adding(days: -3), kg: 69.7),
        WeightPoint(day: day, kg: 70),
      ])
    #expect(repo.all(from: day, through: day.adding(days: -1)).isEmpty)
  }

  @Test func duplicatesResolveByTheWeighInRules() throws {
    let env = try CoreEnv(seed: false)
    let key = day.rawValue
    env.context.insert(
      WeighIn(dayKey: key, measuredAt: CoreEnv.date(day, 6), kg: 69.0, source: .health))
    env.context.insert(
      WeighIn(dayKey: key, measuredAt: CoreEnv.date(day, 7), kg: 70.0, source: .manual))
    env.context.insert(
      WeighIn(dayKey: key, measuredAt: CoreEnv.date(day, 9), kg: 70.4, source: .manual))
    env.context.insert(
      WeighIn(dayKey: key, measuredAt: CoreEnv.date(day, 12), kg: 71.0, source: .importCLI))
    let other = day.adding(days: -1)
    env.context.insert(
      WeighIn(dayKey: other.rawValue, measuredAt: CoreEnv.date(other, 8), kg: 68.5, source: .health)
    )
    env.context.insert(
      WeighIn(dayKey: other.rawValue, measuredAt: CoreEnv.date(other, 6), kg: 68.1, source: .health)
    )
    try env.context.save()
    let repo = WeighInRepository(context: env.context)
    #expect(repo.weighIn(on: day)?.kg == 70.4)
    #expect(repo.weighIn(on: other)?.kg == 68.1)
    #expect(repo.all(from: other, through: day).map(\.kg) == [68.1, 70.4])
    #expect(repo.latest()?.kg == 70.4)
  }
}

import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("LogService weigh-ins")
@MainActor
struct LogServiceWeighInTests {
  let day = CoreEnv.today
  let seven = CoreEnv.date(CoreEnv.today, 7, 0)
  let eight = CoreEnv.date(CoreEnv.today, 8, 0)
  let six = CoreEnv.date(CoreEnv.today, 6, 0)

  private func weighIns(_ env: CoreEnv) throws -> [WeighIn] {
    try env.context.fetch(FetchDescriptor<WeighIn>())
  }

  @Test(arguments: [19.99, 400.01, -70, .nan, .infinity])
  func rejectsImplausibleWeights(_ kg: Double) throws {
    let env = try CoreEnv(seed: false)
    #expect(throws: LogError.invalidWeight) {
      try env.service.recordWeighIn(kg: kg, on: day, measuredAt: seven)
    }
    #expect(try weighIns(env).isEmpty)
  }

  @Test func acceptsTheRangeBounds() throws {
    let env = try CoreEnv(seed: false)
    try env.service.recordWeighIn(kg: 20, on: day, measuredAt: seven)
    try env.service.recordWeighIn(kg: 400, on: day.adding(days: 1), measuredAt: seven)
    #expect(try weighIns(env).count == 2)
  }

  @Test func firstWeighInIsInserted() throws {
    let env = try CoreEnv(seed: false)
    let id = UUID()
    let outcome = try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven, id: id)
    guard case .inserted(let w) = outcome else {
      Issue.record("expected inserted, got \(outcome)")
      return
    }
    #expect(w.uuid == id && w.kg == 70.2 && w.source == .manual && w.dayKey == "2026-12-06")
    #expect(env.sink.changes == [.weighIn(day)])
  }

  @Test func secondManualEntryReplacesTheFirstInPlace() throws {
    let env = try CoreEnv(seed: false)
    let first = try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven).weighIn
    let outcome = try env.service.recordWeighIn(kg: 70.6, on: day, measuredAt: eight)
    guard case .replaced(let w, let previousKg, let previousAt) = outcome else {
      Issue.record("expected replaced, got \(outcome)")
      return
    }
    #expect(w.persistentModelID == first.persistentModelID)
    #expect(w.kg == 70.6 && w.measuredAt == eight)
    #expect(previousKg == 70.2 && previousAt == seven)
    #expect(try weighIns(env).count == 1)
    #expect(env.sink.changes == [.weighIn(day), .weighIn(day)])
  }

  @Test func repeatingTheSameManualEntryChangesNothing() throws {
    let env = try CoreEnv(seed: false)
    try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven)
    let outcome = try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven)
    guard case .keptExisting = outcome else {
      Issue.record("expected keptExisting, got \(outcome)")
      return
    }
    #expect(try weighIns(env).count == 1)
    #expect(env.sink.changes == [.weighIn(day)])
  }

  @Test func theSameIDAgainUpdatesAndNeverDuplicates() throws {
    let env = try CoreEnv(seed: false)
    let id = UUID()
    try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven, id: id)
    let again = try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven, id: id)
    guard case .keptExisting = again else {
      Issue.record("expected keptExisting, got \(again)")
      return
    }
    let edited = try env.service.recordWeighIn(kg: 69.9, on: day, measuredAt: seven, id: id)
    guard case .replaced(let w, let previousKg, _) = edited else {
      Issue.record("expected replaced, got \(edited)")
      return
    }
    #expect(w.uuid == id && w.kg == 69.9 && previousKg == 70.2)
    #expect(try weighIns(env).count == 1)
  }

  @Test func sameIDMovedToAnotherDayReplacesThatDaysEntry() throws {
    let env = try CoreEnv(seed: false)
    let id = UUID()
    let tomorrow = day.adding(days: 1)
    try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven, id: id)
    try env.service.recordWeighIn(
      kg: 71, on: tomorrow, measuredAt: seven.addingTimeInterval(86_400))
    env.sink.changes.removeAll()
    try env.service.recordWeighIn(
      kg: 70.4, on: tomorrow, measuredAt: eight.addingTimeInterval(86_400), id: id)
    let all = try weighIns(env)
    #expect(all.count == 1)
    #expect(all.first?.uuid == id && all.first?.dayKey == tomorrow.rawValue)
    #expect(Set(env.sink.changes) == [.weighIn(tomorrow), .weighIn(day)])
  }

  @Test func earliestHealthSampleOfTheDayWins() throws {
    let env = try CoreEnv(seed: false)
    let first = try env.service.recordWeighIn(
      kg: 70.5, on: day, measuredAt: seven, source: .health)
    guard case .inserted(let record) = first else {
      Issue.record("expected inserted, got \(first)")
      return
    }
    #expect(record.healthSampleID == record.uuid.uuidString)
    let later = try env.service.recordWeighIn(kg: 70.9, on: day, measuredAt: eight, source: .health)
    guard case .keptExisting = later else {
      Issue.record("expected keptExisting, got \(later)")
      return
    }
    let earlierID = UUID()
    let earlier = try env.service.recordWeighIn(
      kg: 70.1, on: day, measuredAt: six, source: .health, id: earlierID)
    guard case .replaced(let w, let previousKg, let previousAt) = earlier else {
      Issue.record("expected replaced, got \(earlier)")
      return
    }
    #expect(w.persistentModelID == record.persistentModelID)
    #expect(w.kg == 70.1 && w.measuredAt == six && w.healthSampleID == earlierID.uuidString)
    #expect(previousKg == 70.5 && previousAt == seven)
    // Re-reading the earlier sample by its ID finds it and changes nothing.
    let reread = try env.service.recordWeighIn(
      kg: 70.1, on: day, measuredAt: six, source: .health, id: earlierID)
    guard case .keptExisting = reread else {
      Issue.record("expected keptExisting, got \(reread)")
      return
    }
    #expect(try weighIns(env).count == 1)
  }

  @Test func manualAlwaysWinsOverHealth() throws {
    let env = try CoreEnv(seed: false)
    let healthID = UUID()
    try env.service.recordWeighIn(
      kg: 70.5, on: day, measuredAt: seven, source: .health, id: healthID)
    let manual = try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: eight)
    guard case .replaced(let w, _, _) = manual else {
      Issue.record("expected replaced, got \(manual)")
      return
    }
    #expect(w.source == .manual && w.healthSampleID == nil)
    let earlierHealth = try env.service.recordWeighIn(
      kg: 69, on: day, measuredAt: six, source: .health)
    guard case .keptExisting(let kept) = earlierHealth else {
      Issue.record("expected keptExisting, got \(earlierHealth)")
      return
    }
    #expect(kept.kg == 70.2)
    // The original Health sample read again by its ID must not overwrite the manual entry.
    let reread = try env.service.recordWeighIn(
      kg: 70.5, on: day, measuredAt: seven, source: .health, id: healthID)
    guard case .keptExisting(let still) = reread else {
      Issue.record("expected keptExisting, got \(reread)")
      return
    }
    #expect(still.kg == 70.2 && still.source == .manual)
    #expect(try weighIns(env).count == 1)
  }

  @Test func watchEntriesActLikeManualOnes() throws {
    let env = try CoreEnv(seed: false)
    try env.service.recordWeighIn(kg: 70.5, on: day, measuredAt: six, source: .health)
    let watch = try env.service.recordWeighIn(kg: 70.3, on: day, measuredAt: seven, source: .watch)
    guard case .replaced(let w, _, _) = watch else {
      Issue.record("expected replaced, got \(watch)")
      return
    }
    #expect(w.source == .watch)
    let health = try env.service.recordWeighIn(kg: 70, on: day, measuredAt: six, source: .health)
    guard case .keptExisting = health else {
      Issue.record("expected keptExisting, got \(health)")
      return
    }
    let manual = try env.service.recordWeighIn(kg: 70.4, on: day, measuredAt: eight)
    guard case .replaced = manual else {
      Issue.record("expected replaced, got \(manual)")
      return
    }
    #expect(try weighIns(env).count == 1)
  }

  @Test func importOnlyFillsAnEmptyDay() throws {
    let env = try CoreEnv(seed: false)
    let noon = CoreEnv.date(day, 12)
    try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven)
    let blocked = try env.service.recordWeighIn(
      kg: 71, on: day, measuredAt: noon, source: .importCLI)
    guard case .keptExisting(let kept) = blocked else {
      Issue.record("expected keptExisting, got \(blocked)")
      return
    }
    #expect(kept.kg == 70.2 && kept.source == .manual)
    let yesterday = day.adding(days: -1)
    let filled = try env.service.recordWeighIn(
      kg: 70, on: yesterday, measuredAt: CoreEnv.date(yesterday, 12), source: .importCLI)
    guard case .inserted(let w) = filled else {
      Issue.record("expected inserted, got \(filled)")
      return
    }
    #expect(w.source == .importCLI)
    let healthOnImportDay = try env.service.recordWeighIn(
      kg: 69, on: yesterday, measuredAt: CoreEnv.date(yesterday, 6), source: .health)
    guard case .keptExisting = healthOnImportDay else {
      Issue.record("expected keptExisting, got \(healthOnImportDay)")
      return
    }
    #expect(try weighIns(env).count == 2)
  }

  @Test func deleteWeighInRemovesTheDay() throws {
    let env = try CoreEnv(seed: false)
    try env.service.recordWeighIn(kg: 70.2, on: day, measuredAt: seven)
    try env.service.recordWeighIn(kg: 70.0, on: day.adding(days: -1), measuredAt: seven)
    env.sink.changes.removeAll()
    try env.service.deleteWeighIn(on: day)
    try env.service.deleteWeighIn(on: day)
    #expect(try weighIns(env).map(\.dayKey) == ["2026-12-05"])
    #expect(env.sink.changes == [.weighIn(day)])
  }
}

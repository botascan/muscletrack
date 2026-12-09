import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("TargetRepository")
@MainActor
struct TargetRepositoryTests {
  let base = TargetValues.prototypeDefaults

  private func values(calories: Double) -> TargetValues {
    var v = base
    v.calories = calories
    v.caloriesMin = calories - 100
    v.caloriesMax = calories + 200
    return v
  }

  @Test func valuesRoundTripThroughATargetSet() throws {
    let env = try CoreEnv(seed: false)
    let set = try TargetRepository(context: env.context).apply(
      base, bandMode: .percentPerWeek, bandMin: 0.25, bandMax: 0.5, effective: CoreEnv.today,
      source: .onboarding, reason: "Start")
    #expect(set.values == base)
    #expect(set.values.carbs == 431.25)
    #expect(set.bandMode == .percentPerWeek && set.source == .onboarding && set.reason == "Start")
    #expect(set.effectiveDayKey == "2026-12-06")
    #expect(!env.context.hasChanges)
  }

  @Test func activeIsTheNewestEffectiveSetOnOrBeforeTheDay() throws {
    let env = try CoreEnv(seed: false)
    let repo = TargetRepository(context: env.context)
    let d0 = CoreEnv.today.adding(days: -30)
    let d1 = CoreEnv.today.adding(days: -9)
    try repo.apply(
      values(calories: 3000), bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, effective: d0,
      source: .onboarding, reason: "a")
    try repo.apply(
      values(calories: 3250), bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, effective: d1,
      source: .coach, reason: "b")
    #expect(repo.active(on: d0.adding(days: -1)) == nil)
    #expect(repo.active(on: d0)?.calories == 3000)
    #expect(repo.active(on: d1.adding(days: -1))?.calories == 3000)
    #expect(repo.active(on: d1)?.calories == 3250)
    #expect(repo.active(on: CoreEnv.today)?.calories == 3250)
  }

  @Test func sameEffectiveDayIsResolvedByNewestCreation() throws {
    let env = try CoreEnv(seed: false)
    let repo = TargetRepository(context: env.context)
    for calories in [3000.0, 3100, 3200] {
      try repo.apply(
        values(calories: calories), bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5,
        effective: CoreEnv.today, source: .manual, reason: "")
    }
    #expect(repo.active(on: CoreEnv.today)?.calories == 3200)
    #expect(repo.history().map(\.calories) == [3200, 3100, 3000])
  }

  @Test func applyInsertsAndNeverEdits() throws {
    let env = try CoreEnv(seed: false)
    let repo = TargetRepository(context: env.context)
    let first = try repo.apply(
      values(calories: 3000), bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5,
      effective: CoreEnv.today.adding(days: -21), source: .onboarding, reason: "")
    try repo.apply(
      values(calories: 3250), bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5,
      effective: CoreEnv.today, source: .coach, reason: "belowStalled")
    #expect(first.calories == 3000)
    #expect(try env.count(TargetSet.self) == 2)
    #expect(repo.history().map(\.reason) == ["belowStalled", ""])
  }

  @Test func importKeyMakesApplyIdempotent() throws {
    let env = try CoreEnv(seed: false)
    let repo = TargetRepository(context: env.context)
    let a = try repo.apply(
      base, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, effective: CoreEnv.today,
      source: .importCLI, reason: "", importKey: "cli-settings")
    let b = try repo.apply(
      values(calories: 1), bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5,
      effective: CoreEnv.today, source: .importCLI, reason: "", importKey: "cli-settings")
    #expect(a.persistentModelID == b.persistentModelID)
    #expect(try env.count(TargetSet.self) == 1)
  }

  @Test func rejectsInvalidNumbers() throws {
    let env = try CoreEnv(seed: false)
    let repo = TargetRepository(context: env.context)
    #expect(throws: LibraryError.invalidTargets) {
      try repo.apply(
        values(calories: .nan), bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5,
        effective: CoreEnv.today, source: .manual, reason: "")
    }
    #expect(throws: LibraryError.invalidTargets) {
      try repo.apply(
        base, bandMode: .kgPerWeek, bandMin: -0.25, bandMax: 0.5, effective: CoreEnv.today,
        source: .manual, reason: "")
    }
    #expect(try env.count(TargetSet.self) == 0)
  }
}

@Suite("ProfileRepository")
@MainActor
struct ProfileRepositoryTests {
  @Test func ensureCreatesOnce() throws {
    let env = try CoreEnv(seed: false)
    let repo = ProfileRepository(context: env.context)
    #expect(repo.current() == nil)
    let a = try repo.ensure()
    let b = try repo.ensure()
    #expect(a.persistentModelID == b.persistentModelID)
    #expect(repo.current()?.persistentModelID == a.persistentModelID)
    #expect(try env.count(Profile.self) == 1)
  }

  @Test func ensureKeepsTheOldestOfDuplicates() throws {
    let env = try CoreEnv(seed: false)
    let newer = Profile()
    newer.createdAt = Date(timeIntervalSince1970: 2_000)
    newer.dayStartHour = 2
    let oldest = Profile()
    oldest.createdAt = Date(timeIntervalSince1970: 1_000)
    oldest.dayStartHour = 1
    env.context.insert(newer)
    env.context.insert(oldest)
    try env.context.save()
    let repo = ProfileRepository(context: env.context)
    #expect(repo.current()?.dayStartHour == 1)
    #expect(try repo.ensure().dayStartHour == 1)
    #expect(try env.count(Profile.self) == 1)
  }
}

#if DEBUG
  import Foundation
  import GainCore
  import SwiftData
  import Testing

  @testable import GainData

  @Suite("SyntheticHistory")
  @MainActor
  struct SyntheticHistoryTests {
    let today = CoreEnv.today

    /// Loads a persona into a fresh store.
    private func load(_ persona: DebugPersona) throws -> CoreEnv {
      let env = try CoreEnv(seed: false)
      try SyntheticHistory.load(
        persona, into: env.context, today: today, calendar: CoreEnv.calendar)
      return env
    }

    private func history(_ env: CoreEnv, _ persona: DebugPersona) -> [DayKey: DaySummary] {
      JournalRepository(context: env.context).summaries(
        from: today.adding(days: -persona.historyDays), through: today)
    }

    private func weighIns(_ env: CoreEnv) throws -> [WeighIn] {
      try env.context.fetch(FetchDescriptor<WeighIn>(sortBy: [SortDescriptor(\.dayKey)]))
    }

    private func meanKcal(_ summaries: [DayKey: DaySummary]) -> Double {
      let logged = summaries.values.filter { $0.entryCount > 0 }
      return logged.map(\.macros.kcal).reduce(0, +) / Double(logged.count)
    }

    private func weeklyRate(_ env: CoreEnv) throws -> Double {
      WeightMath.weeklyRate(
        try weighIns(env).map { WeightPoint(day: DayKey($0.dayKey)!, kg: $0.kg) })
    }

    @Test(arguments: DebugPersona.allCases)
    func everyPersonaIsDeterministic(_ persona: DebugPersona) throws {
      let a = try load(persona)
      let b = try load(persona)
      let sa = history(a, persona)
      let sb = history(b, persona)
      #expect(sa.keys.sorted() == sb.keys.sorted())
      for (day, summary) in sa {
        #expect(summary.macros == sb[day]?.macros && summary.entryCount == sb[day]?.entryCount)
        #expect(summary.tags == sb[day]?.tags && summary.completion == sb[day]?.completion)
      }
      let wa = try weighIns(a).map { "\($0.dayKey) \($0.kg) \($0.measuredAt)" }
      let wb = try weighIns(b).map { "\($0.dayKey) \($0.kg) \($0.measuredAt)" }
      #expect(wa == wb)
      let entriesA = try a.context.fetch(FetchDescriptor<LogEntry>())
      #expect(entriesA.allSatisfy { $0.source == .debug })
      #expect(entriesA.count == (try b.count(LogEntry.self)))
    }

    @Test(arguments: DebugPersona.allCases)
    func everyPersonaIsAnOnboardedAdultWithTargetsAndLibrary(_ persona: DebugPersona) throws {
      let env = try load(persona)
      let start = today.adding(days: -persona.historyDays)
      let profile = try #require(ProfileRepository(context: env.context).current())
      #expect(try env.count(Profile.self) == 1)
      #expect(profile.onboardingCompletedAt != nil)
      #expect(profile.coachingStartDayKey == start.rawValue)
      #expect(Safety.isAdult(birthYear: profile.birthYear, today: today))
      let targets = TargetRepository(context: env.context)
      #expect(targets.active(on: start)?.values == .prototypeDefaults)
      #expect(targets.active(on: start.adding(days: -1)) == nil)
      #expect(try env.count(Food.self) == 16)
      #expect(MealRepository(context: env.context).all().count == 5)
      #expect(JournalRepository(context: env.context).entries(on: today).isEmpty)
      for w in try weighIns(env) {
        let hour = CoreEnv.calendar.component(.hour, from: w.measuredAt)
        #expect(hour == 7)
        #expect(w.dayKey < today.rawValue && w.dayKey >= start.rawValue)
      }
    }

    @Test func freshStartHasNoHistory() throws {
      let env = try load(.freshStart)
      #expect(try env.count(LogEntry.self) == 0)
      #expect(try env.count(WeighIn.self) == 0)
      #expect(
        ProfileRepository(context: env.context).current()?.coachingStartDayKey == today.rawValue)
    }

    @Test func seedMealsFourWeeksShape() throws {
      let env = try load(.seedMealsFourWeeks)
      let summaries = history(env, .seedMealsFourWeeks)
      #expect(summaries.count == 28)
      #expect(try env.count(LogEntry.self) == 28 * 14)
      #expect(
        summaries.values.allSatisfy { roughlyEqual($0.macros.kcal, 2545.64, tolerance: 1e-6) })
      #expect(summaries.values.allSatisfy { $0.completion == .complete })
      let weights = try weighIns(env)
      #expect(weights.count == 28)
      #expect(weights.allSatisfy { (69.6...70.8).contains($0.kg) })
      #expect(abs(try weeklyRate(env) - 0.10) < 0.1)
    }

    @Test func steadyGainerShape() throws {
      let env = try load(.steadyGainer)
      let summaries = history(env, .steadyGainer)
      #expect(summaries.count == 56)
      #expect(abs(meanKcal(summaries) - 3250) < 50)
      #expect((40...56).contains(try weighIns(env).count))
      #expect(abs(try weeklyRate(env) - 0.35) < 0.1)
    }

    @Test func sparseLoggerShape() throws {
      let env = try load(.sparseLogger)
      let summaries = history(env, .sparseLogger)
      let start = today.adding(days: -42)
      for week in 0..<6 {
        let days = (0..<7).map { start.adding(days: week * 7 + $0) }
        let logged = days.filter { summaries[$0] != nil }.count
        #expect((2...3).contains(logged), "week \(week)")
      }
      let weights = try weighIns(env)
      #expect(weights.count <= 12)
      #expect(weights.count >= 3)
      #expect(summaries.values.allSatisfy { $0.entryCount >= 9 })
    }

    @Test func noisyScaleShape() throws {
      let env = try load(.noisyScale)
      let summaries = history(env, .noisyScale)
      #expect(summaries.count == 42)
      #expect(abs(meanKcal(summaries) - 3200) < 50)
      let weights = try weighIns(env)
      #expect(weights.count == 42)
      let residuals = weights.enumerated().map { i, w in w.kg - (75 + 0.35 * Double(i) / 7) }
      #expect(residuals.allSatisfy { abs($0) <= 1.05 })
      #expect(residuals.contains { abs($0) > 0.6 })
    }

    @Test func taggedWeeksShape() throws {
      let env = try load(.taggedWeeks)
      let summaries = history(env, .taggedWeeks)
      #expect(summaries.count == 28)
      #expect(summaries.values.filter { $0.tags == [.sick] }.count == 3)
      #expect(summaries.values.filter { $0.tags == [.travelling] }.count == 2)
      #expect(
        summaries.values.filter { DayRules.isNeutral($0) }.allSatisfy { $0.macros.kcal < 2500 })
      #expect(try env.count(WeighIn.self) == 26)
      let estimates = try env.context.fetch(
        FetchDescriptor<LogEntry>(predicate: #Predicate { $0.isEstimate }))
      #expect(estimates.count == 2)
      let normal = summaries.values.filter { $0.tags.isEmpty }
      #expect(abs(normal.map(\.macros.kcal).reduce(0, +) / Double(normal.count) - 3200) < 60)
    }

    @Test func loadingReplacesThePreviousStore() throws {
      let env = try load(.steadyGainer)
      try env.service.quickAdd(
        name: "Extra", macros: Macros(kcal: 1, protein: 0, carbs: 0, fat: 0), on: today)
      try SyntheticHistory.load(
        .seedMealsFourWeeks, into: env.context, today: today, calendar: CoreEnv.calendar)
      #expect(try env.count(LogEntry.self) == 28 * 14)
      #expect(try env.count(Profile.self) == 1)
      #expect(try env.count(TargetSet.self) == 1)
      #expect(try env.count(Food.self) == 16)
    }

    @Test func eraseAllDeletesEveryModel() throws {
      let env = try load(.taggedWeeks)
      try env.service.setCompletion(.complete, on: today)
      env.context.insert(BackupState())
      try env.context.save()
      try SyntheticHistory.eraseAll(env.context)
      for type in SchemaV1.models {
        #expect(try count(type, env.context) == 0, "\(type)")
      }
    }

    private func count<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) throws -> Int {
      try context.fetchCount(FetchDescriptor<T>())
    }
  }
#endif

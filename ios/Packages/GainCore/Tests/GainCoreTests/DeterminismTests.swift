import Foundation
import Testing

@testable import GainCore

/// GainCore is deterministic: the same inputs give identical outputs, whatever the call
/// count or the order of unordered inputs (02 intro, ios/CLAUDE.md).
@Suite("Determinism")
struct DeterminismTests {
  private static let today = DayKey("2026-12-06")!

  private static let points: [WeightPoint] = [
    (-20, 70.1), (-18, 70.4), (-13, 70.0), (-11, 70.3), (-9, 73.2), (-7, 70.5), (-4, 70.4),
    (-2, 70.8), (0, 70.9),
  ].map { WeightPoint(day: today.adding(days: $0.0), kg: $0.1) }

  private static let summaries: [DayKey: DaySummary] = {
    var result: [DayKey: DaySummary] = [:]
    for i in 0...40 {
      let day = today.adding(days: i - 40)
      let entries = (i * 7) % 6
      let kcal = Double(1500 + (i * 137) % 1900)
      var tags: Set<DayTagKind> = []
      if i % 11 == 0 { tags.insert(.sick) }
      if i % 13 == 0 { tags.insert(.routineChange) }
      let completion: DayCompletion = i % 5 == 0 ? .complete : i % 7 == 0 ? .partial : .unknown
      result[day] = DaySummary(
        day: day, macros: Macros(kcal: kcal, protein: 120, carbs: 300, fat: 80),
        entryCount: entries, completion: completion, tags: tags)
    }
    return result
  }()

  private static func target(_ day: DayKey) -> Double {
    day < today.adding(days: -20) ? 3200 : 3450
  }

  @Test func sameInputsGiveIdenticalOutputs() {
    let inputs = BodyInputs(
      weightKg: 68.4, heightCm: 181, age: 23, sex: .preferNotToSay, activity: .moderate,
      experience: .intermediate)
    for _ in 0..<2 {
      #expect(StartingTargets.propose(inputs) == StartingTargets.propose(inputs))
      #expect(
        WeightMath.earlyEstimate(Self.points, today: Self.today)
          == WeightMath.earlyEstimate(Self.points, today: Self.today))
      #expect(WeightMath.smoothedTrend(Self.points) == WeightMath.smoothedTrend(Self.points))
      #expect(WeightMath.suspiciousDays(Self.points) == WeightMath.suspiciousDays(Self.points))
      #expect(
        Rhythm.week(
          today: Self.today, summaries: Self.summaries, caloriesTarget: Self.target, goal: 5,
          checkInWeekday: 4)
          == Rhythm.week(
            today: Self.today, summaries: Self.summaries, caloriesTarget: Self.target, goal: 5,
            checkInWeekday: 4))
      #expect(
        Rhythm.weeksOnRhythm(
          through: Self.today, summaries: Self.summaries, caloriesTarget: Self.target, goal: 4,
          checkInWeekday: 1)
          == Rhythm.weeksOnRhythm(
            through: Self.today, summaries: Self.summaries, caloriesTarget: Self.target, goal: 4,
            checkInWeekday: 1))
      let eaten = Macros(kcal: 2545.64, protein: 172.76, carbs: 251.56, fat: 93.6)
      #expect(
        Fuel.status(eaten: eaten, targets: .prototypeDefaults)
          == Fuel.status(eaten: eaten, targets: .prototypeDefaults))
    }
  }

  @Test func outputsDoNotDependOnInputOrder() {
    let reversed = Array(Self.points.reversed())
    // A fixed permutation (no randomness, so the test itself is deterministic).
    let permuted = [4, 0, 7, 2, 8, 5, 1, 6, 3].map { Self.points[$0] }
    for shuffled in [reversed, permuted] {
      #expect(WeightMath.weeklyRate(shuffled) == WeightMath.weeklyRate(Self.points))
      #expect(WeightMath.smoothedTrend(shuffled) == WeightMath.smoothedTrend(Self.points))
      #expect(WeightMath.suspiciousDays(shuffled) == WeightMath.suspiciousDays(Self.points))
      #expect(
        WeightMath.earlyEstimate(shuffled, today: Self.today)
          == WeightMath.earlyEstimate(Self.points, today: Self.today))
    }
    // The 73.2 kg weigh-in is the only one queried.
    #expect(WeightMath.suspiciousDays(Self.points) == [Self.today.adding(days: -9)])
  }
}

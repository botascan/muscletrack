import Foundation
import Testing

@testable import GainCore

@Suite("Day rules (02 §3.3, §3.4)")
struct DayRulesTests {
  private static let day = DayKey("2026-12-02")!

  private func summary(
    kcal: Double, entries: Int, completion: DayCompletion = .unknown, tags: Set<DayTagKind> = []
  ) -> DaySummary {
    DaySummary(
      day: Self.day, macros: Macros(kcal: kcal, protein: 0, carbs: 0, fat: 0), entryCount: entries,
      completion: completion, tags: tags)
  }

  // MARK: Presumed complete: 3+ entries and at least 60 % of target, not partial

  @Test func presumedCompleteAtThreeEntriesAndSixtyPercent() {
    // 60 % of 3200 = 1920.
    #expect(DayRules.isPresumedComplete(summary(kcal: 1920, entries: 3), caloriesTarget: 3200))
  }

  @Test func twoEntriesAreNotEnoughThreeAre() {
    #expect(!DayRules.isPresumedComplete(summary(kcal: 3200, entries: 2), caloriesTarget: 3200))
    #expect(DayRules.isPresumedComplete(summary(kcal: 3200, entries: 3), caloriesTarget: 3200))
  }

  @Test func fiftyNinePointNinePercentIsNotEnoughSixtyIs() {
    // 59.9 % of 3200 = 1916.8.
    #expect(!DayRules.isPresumedComplete(summary(kcal: 1916.8, entries: 5), caloriesTarget: 3200))
    #expect(DayRules.isPresumedComplete(summary(kcal: 1920, entries: 5), caloriesTarget: 3200))
  }

  @Test func sixtyPercentToleratesSummationNoise() {
    // Entry sums carry binary noise; 1920 - 1e-12 is 60 %, 1919.99 is not.
    #expect(
      DayRules.isPresumedComplete(summary(kcal: 1920 - 1e-12, entries: 3), caloriesTarget: 3200))
    #expect(!DayRules.isPresumedComplete(summary(kcal: 1919.99, entries: 3), caloriesTarget: 3200))
  }

  @Test func markedPartialIsNeverPresumedComplete() {
    let s = summary(kcal: 3500, entries: 6, completion: .partial)
    #expect(!DayRules.isPresumedComplete(s, caloriesTarget: 3200))
    #expect(!DayRules.isComplete(s, caloriesTarget: 3200))
  }

  @Test func presumedUsesConfig() {
    var config = CoachConfig.default
    config.presumedCompleteMinEntries = 4
    config.presumedCompleteMinFraction = 0.5
    let s = summary(kcal: 1600, entries: 3)
    #expect(!DayRules.isPresumedComplete(s, caloriesTarget: 3200, config: config))
    let four = summary(kcal: 1600, entries: 4)
    #expect(DayRules.isPresumedComplete(four, caloriesTarget: 3200, config: config))
  }

  // MARK: Complete

  @Test func confirmedCompleteCountsWhateverWasEaten() {
    // A confirmed day is complete even when low and with one entry: it does not need the target.
    let s = summary(kcal: 400, entries: 1, completion: .complete)
    #expect(DayRules.isComplete(s, caloriesTarget: 3200))
    #expect(!DayRules.isPresumedComplete(s, caloriesTarget: 3200))
  }

  @Test func presumedAndUnconfirmedIsComplete() {
    #expect(DayRules.isComplete(summary(kcal: 2000, entries: 3), caloriesTarget: 3200))
  }

  @Test func lowUnconfirmedDayIsNotComplete() {
    #expect(!DayRules.isComplete(summary(kcal: 1500, entries: 4), caloriesTarget: 3200))
    #expect(!DayRules.isComplete(summary(kcal: 0, entries: 0), caloriesTarget: 3200))
  }

  // MARK: Neutral (sick or travelling)

  @Test(arguments: [
    ([DayTagKind.sick], true), ([.travelling], true), ([.unusualTraining], false),
    ([.routineChange], false), ([], false), ([.routineChange, .sick], true),
  ])
  func neutralDays(tags: [DayTagKind], expected: Bool) {
    #expect(DayRules.isNeutral(summary(kcal: 0, entries: 0, tags: Set(tags))) == expected)
  }

  @Test func summaryDefaults() {
    let s = DaySummary(day: Self.day, macros: .zero, entryCount: 0)
    #expect(s.completion == .unknown)
    #expect(s.tags.isEmpty)
  }
}

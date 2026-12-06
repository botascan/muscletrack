import Foundation
import Testing

@testable import GainCore

@Suite("WeightMath (02 §3.1)")
struct WeightMathTests {
  private static let today = DayKey("2026-12-06")!

  /// Points at day offsets relative to `today` (negative = past).
  private static func points(_ pairs: [(Int, Double)]) -> [WeightPoint] {
    pairs.map { WeightPoint(day: today.adding(days: $0.0), kg: $0.1) }
  }

  // MARK: OLS slope

  @Test func slopeIsZeroWhenUndetermined() {
    #expect(WeightMath.slope(xs: [], ys: []) == 0)
    #expect(WeightMath.slope(xs: [3], ys: [70]) == 0)
    #expect(WeightMath.slope(xs: [2, 2, 2], ys: [70, 71, 72]) == 0)
  }

  @Test func slopeOfAPerfectLine() {
    #expect(abs(WeightMath.slope(xs: [0, 1, 2, 3], ys: [1, 3, 5, 7]) - 2) < 1e-12)
  }

  @Test func slopeUsesPairsOnlyWhenLengthsDiffer() {
    #expect(abs(WeightMath.slope(xs: [0, 1, 2], ys: [1, 3]) - 2) < 1e-12)
  }

  // MARK: Standard error

  @Test func slopeStandardErrorWorkedExample() throws {
    // xs 0,1,2; ys 0,1,1. Mean x 1, mean y 2/3, Sxx 2, Sxy 1, slope 0.5, intercept 1/6.
    // Residuals -1/6, 1/3, -1/6; SSR 6/36 = 1/6; s^2 = SSR/(n-2) = 1/6;
    // SE = sqrt(s^2 / Sxx) = sqrt(1/12) = 0.288675...
    let se = try #require(WeightMath.slopeStandardError(xs: [0, 1, 2], ys: [0, 1, 1]))
    #expect(abs(se - (1.0 / 12).squareRoot()) < 1e-12)
  }

  @Test func slopeStandardErrorOfAPerfectLineIsZero() throws {
    let se = try #require(WeightMath.slopeStandardError(xs: [0, 7, 13], ys: [70, 70.35, 70.65]))
    #expect(se < 1e-12)
  }

  @Test func slopeStandardErrorNeedsThreePointsAndSpread() {
    #expect(WeightMath.slopeStandardError(xs: [0, 1], ys: [70, 71]) == nil)
    #expect(WeightMath.slopeStandardError(xs: [4, 4, 4], ys: [70, 71, 72]) == nil)
    #expect(WeightMath.slopeStandardError(xs: [], ys: []) == nil)
  }

  // MARK: Weekly rate

  @Test func weeklyRateSortsByDayAndUsesDayNumbers() {
    let shuffled = Self.points([(-13 + 13, 70.65), (-13, 70.0), (-13 + 7, 70.35)])
    #expect(String(format: "%.4f", WeightMath.weeklyRate(shuffled)) == "0.3500")
  }

  @Test func weeklyRateIsZeroWithFewerThanTwoPoints() {
    #expect(WeightMath.weeklyRate([]) == 0)
    #expect(WeightMath.weeklyRate(Self.points([(0, 70)])) == 0)
  }

  // MARK: Display trend

  @Test func trendStartsAtTheFirstWeight() {
    let trend = WeightMath.smoothedTrend(Self.points([(-1, 70)]))
    #expect(trend == Self.points([(-1, 70)]))
    #expect(WeightMath.smoothedTrend([]).isEmpty)
  }

  @Test func trendMovesTenPercentPerDay() {
    // 70 then 71 a day later: 70 + 0.1 * (71 - 70) = 70.1.
    let trend = WeightMath.smoothedTrend(Self.points([(-1, 70), (0, 71)]))
    #expect(trend.map(\.day) == [Self.today.adding(days: -1), Self.today])
    #expect(abs(trend[1].kg - 70.1) < 1e-12)
  }

  @Test func trendIsGapAware() {
    // A 3-day gap applies 1 - 0.9^3 = 0.271: 70 + 0.271 * 1 = 70.271.
    let trend = WeightMath.smoothedTrend(Self.points([(-3, 70), (0, 71)]))
    #expect(abs(trend[1].kg - 70.271) < 1e-12)
    // Same as three daily steps toward the same weight.
    let daily = WeightMath.smoothedTrend(Self.points([(-3, 70), (-2, 71), (-1, 71), (0, 71)]))
    #expect(abs(daily[3].kg - trend[1].kg) < 1e-12)
  }

  @Test func trendSortsInputAndHonoursAlpha() {
    let trend = WeightMath.smoothedTrend(Self.points([(0, 72), (-1, 70)]), alpha: 0.5)
    #expect(trend.first?.kg == 70)
    #expect(abs(trend[1].kg - 71) < 1e-12)
  }

  @Test func trendDefaultAlphaComesFromConfig() {
    #expect(CoachConfig.default.trendSmoothing == 0.1)
  }

  // MARK: Outlier query

  @Test func flagsAWeighInMoreThanThresholdFromNeighbourMedian() {
    let pts = Self.points([(-6, 70), (-5, 70), (-4, 70), (-3, 73), (-2, 70), (-1, 70), (0, 70)])
    #expect(WeightMath.suspiciousDays(pts) == [Self.today.adding(days: -3)])
  }

  @Test func thresholdIsStrictlyGreaterThan() {
    let at = Self.points([(-4, 70), (-3, 70), (-2, 72.5), (-1, 70), (0, 70)])
    #expect(WeightMath.suspiciousDays(at).isEmpty)
    let over = Self.points([(-4, 70), (-3, 70), (-2, 72.51), (-1, 70), (0, 70)])
    #expect(WeightMath.suspiciousDays(over) == [Self.today.adding(days: -2)])
    let below = Self.points([(-4, 70), (-3, 70), (-2, 67.49), (-1, 70), (0, 70)])
    #expect(WeightMath.suspiciousDays(below) == [Self.today.adding(days: -2)])
  }

  @Test func customThreshold() {
    let pts = Self.points([(-4, 70), (-3, 70), (-2, 71.6), (-1, 70), (0, 70)])
    #expect(WeightMath.suspiciousDays(pts).isEmpty)
    #expect(WeightMath.suspiciousDays(pts, thresholdKg: 1.5) == [Self.today.adding(days: -2)])
  }

  @Test func needsAtLeastThreeNeighbours() {
    // Two neighbours: never queried, however far apart.
    #expect(WeightMath.suspiciousDays(Self.points([(-2, 70), (-1, 70), (0, 80)])).isEmpty)
    // Three neighbours: queried.
    let three = Self.points([(-3, 70), (-2, 70), (-1, 70), (0, 80)])
    #expect(WeightMath.suspiciousDays(three).contains(Self.today))
  }

  @Test func oneBadReadingDoesNotGetGoodNeighboursQueried() {
    // The reviewer's case: with a 2-neighbour minimum, 70, 70, 80 queried all three days.
    let pts = Self.points([(-3, 70), (-2, 70), (-1, 70), (0, 80), (1, 70), (2, 70)])
    #expect(WeightMath.suspiciousDays(pts) == [Self.today])
  }

  @Test func neighboursMustBeWithinFourteenDays() {
    // Neighbours 14 days away count; 15 days away do not.
    let within = Self.points([(-28, 70), (-14, 70), (-13, 70), (0, 75), (14, 70)])
    #expect(WeightMath.suspiciousDays(within).contains(Self.today))
    // Only two neighbours lie within 14 days; the ones 15 and 16 days back must not count.
    let outside = Self.points([(-16, 70), (-15, 70), (0, 75), (1, 70), (2, 70)])
    #expect(!WeightMath.suspiciousDays(outside).contains(Self.today))
  }

  @Test func usesAtMostThreeNeighboursOnEachSide() {
    // Nearest three before are 70 -> median 70, |72.6 - 70| = 2.6 > 2.5: queried.
    // If the four 74s further back were used, the median would be 74 and it would not be.
    let pts = Self.points([
      (-7, 74), (-6, 74), (-5, 74), (-4, 74), (-3, 70), (-2, 70), (-1, 70), (0, 72.6),
    ])
    #expect(WeightMath.suspiciousDays(pts).contains(Self.today))
  }

  @Test func evenNeighbourCountUsesMeanOfMiddleTwo() {
    // Neighbours 70, 70, 72, 72 -> median 71; 73.6 is 2.6 away -> queried; 73.4 is not.
    let flagged = Self.points([(-2, 70), (-1, 70), (0, 73.6), (1, 72), (2, 72)])
    #expect(WeightMath.suspiciousDays(flagged).contains(Self.today))
    let kept = Self.points([(-2, 70), (-1, 70), (0, 73.4), (1, 72), (2, 72)])
    #expect(!WeightMath.suspiciousDays(kept).contains(Self.today))
  }

  // MARK: Early estimate (prototype rule)

  @Test func earlyEstimateMatchesPrototypeSlope() throws {
    let pts = Self.points([(-13, 70), (-6, 70.35), (0, 70.65)])
    let estimate = try #require(WeightMath.earlyEstimate(pts, today: Self.today))
    #expect(String(format: "%.4f", estimate.kgPerWeek) == "0.3500")
    #expect(estimate.windowStart == Self.today.adding(days: -13))
    #expect(estimate.windowEnd == Self.today)
    #expect(estimate.pointCount == 3)
    #expect(estimate.spanDays == 13)
    #expect(try #require(estimate.standardError) < 1e-12)
  }

  @Test func earlyEstimateStandardErrorIsPerWeek() throws {
    // Same residuals as the worked example; per day sqrt(1/12), per week 7 * sqrt(1/12).
    let pts = Self.points([(-2, 70), (-1, 71), (0, 71)])
    var config = CoachConfig.default
    config.earlyMinSpanDays = 2
    let estimate = try #require(WeightMath.earlyEstimate(pts, today: Self.today, config: config))
    #expect(abs(try #require(estimate.standardError) - 7 * (1.0 / 12).squareRoot()) < 1e-12)
  }

  @Test func earlyEstimateWithTwoPointsHasNoStandardError() throws {
    let pts = Self.points([(-5, 70), (0, 70.5)])
    let estimate = try #require(WeightMath.earlyEstimate(pts, today: Self.today))
    #expect(estimate.standardError == nil)
    #expect(abs(estimate.kgPerWeek - 0.7) < 1e-12)
  }

  @Test func earlyEstimateNeedsFiveDaySpan() {
    // Span 4 days: none. Span 5 days: early estimate.
    #expect(WeightMath.earlyEstimate(Self.points([(-4, 70), (0, 70.2)]), today: Self.today) == nil)
    #expect(WeightMath.earlyEstimate(Self.points([(-5, 70), (0, 70.2)]), today: Self.today) != nil)
    // Many weigh-ins on few days still need the span.
    let dense = Self.points([(-4, 70), (-3, 70.1), (-2, 70), (-1, 70.2), (0, 70.1)])
    #expect(WeightMath.earlyEstimate(dense, today: Self.today) == nil)
  }

  @Test func earlyEstimateNeedsTwoWeighIns() {
    #expect(WeightMath.earlyEstimate([], today: Self.today) == nil)
    #expect(WeightMath.earlyEstimate(Self.points([(-6, 70)]), today: Self.today) == nil)
  }

  @Test func earlyEstimateWindowIncludesDay13BackButNot14() throws {
    // Day 13 back is in the window: 13 back and 8 back span 5 days.
    let in13 = Self.points([(-13, 70), (-8, 70.3)])
    let estimate = try #require(WeightMath.earlyEstimate(in13, today: Self.today))
    #expect(estimate.pointCount == 2)
    // Day 14 back is outside: only one weigh-in remains.
    #expect(
      WeightMath.earlyEstimate(Self.points([(-14, 70), (-9, 70.3)]), today: Self.today) == nil)
    // With a third weigh-in, the 14-back one is still left out of the count and the span.
    let mixed = try #require(
      WeightMath.earlyEstimate(Self.points([(-14, 60), (-9, 70), (0, 70.9)]), today: Self.today))
    #expect(mixed.pointCount == 2)
    #expect(mixed.spanDays == 9)
    #expect(abs(mixed.kgPerWeek - 0.7) < 1e-12)
  }

  @Test func earlyEstimateIgnoresFutureWeighIns() throws {
    let pts = Self.points([(-6, 70), (0, 70.6), (3, 90)])
    let estimate = try #require(WeightMath.earlyEstimate(pts, today: Self.today))
    #expect(estimate.pointCount == 2)
    #expect(abs(estimate.kgPerWeek - 0.7) < 1e-12)
  }

  @Test func earlyEstimateUsesConfig() {
    var config = CoachConfig.default
    config.earlyMinSpanDays = 7
    let pts = Self.points([(-5, 70), (0, 70.2)])
    #expect(WeightMath.earlyEstimate(pts, today: Self.today, config: config) == nil)
    config.earlyMinSpanDays = 5
    config.earlyMinWeighIns = 3
    #expect(WeightMath.earlyEstimate(pts, today: Self.today, config: config) == nil)
    config.earlyMinWeighIns = 2
    config.earlyWindowDays = 5
    #expect(WeightMath.earlyEstimate(pts, today: Self.today, config: config) == nil)
  }
}

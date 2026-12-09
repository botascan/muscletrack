import Foundation

/// One weigh-in (or one trend value) on a day.
public struct WeightPoint: Sendable, Hashable, Codable {
  public var day: DayKey
  public var kg: Double

  public init(day: DayKey, kg: Double) {
    self.day = day
    self.kg = kg
  }
}

/// A rate of weight change over a window of days.
public struct RateEstimate: Sendable, Hashable {
  /// OLS slope over day numbers times 7.
  public var kgPerWeek: Double
  /// Standard error of `kgPerWeek` (kg per week); nil with fewer than 3 points.
  public var standardError: Double?
  /// The window the rate describes ("rate over the last N days"), inclusive.
  public var windowStart: DayKey
  public var windowEnd: DayKey
  /// Weigh-ins used.
  public var pointCount: Int
  /// Days from the first to the last weigh-in used.
  public var spanDays: Int

  public init(
    kgPerWeek: Double, standardError: Double?, windowStart: DayKey, windowEnd: DayKey,
    pointCount: Int, spanDays: Int
  ) {
    self.kgPerWeek = kgPerWeek
    self.standardError = standardError
    self.windowStart = windowStart
    self.windowEnd = windowEnd
    self.pointCount = pointCount
    self.spanDays = spanDays
  }
}

/// Weight trend, rate and outlier logic (02 §3.1, §3.2).
public enum WeightMath {
  /// Least-squares slope dy/dx (prototype `linregress_slope`). 0 when undetermined
  /// (fewer than 2 points, or all x equal). Unequal lengths use the paired prefix.
  public static func slope(xs: [Double], ys: [Double]) -> Double {
    fit(xs: xs, ys: ys)?.slope ?? 0
  }

  /// Standard error of the OLS slope, in y per x: `sqrt(SSR / (n - 2) / Sxx)`.
  /// nil when there are fewer than 3 points or all x are equal.
  public static func slopeStandardError(xs: [Double], ys: [Double]) -> Double? {
    guard let f = fit(xs: xs, ys: ys), f.n >= 3 else { return nil }
    var ssr = 0.0
    for (x, y) in zip(xs, ys) {
      let residual = y - (f.intercept + f.slope * x)
      ssr += residual * residual
    }
    return (ssr / Double(f.n - 2) / f.sxx).squareRoot()
  }

  /// Weekly rate in kg per week: slope over day numbers times 7 (prototype
  /// `weekly_gain_rate`). Points are sorted by day; fewer than 2 give 0.
  public static func weeklyRate(_ points: [WeightPoint]) -> Double {
    let (xs, ys) = series(points)
    return slope(xs: xs, ys: ys) * 7
  }

  /// The display trend (02 §3.1): starts at the first weight, then per point
  /// `trend += (1 - (1 - alpha)^gapDays) * (weight - trend)`, which equals one daily step
  /// per day of the gap toward that weight. One output point per input point, by day.
  public static func smoothedTrend(
    _ points: [WeightPoint], alpha: Double = CoachConfig.default.trendSmoothing
  ) -> [WeightPoint] {
    let sorted = sortedByDay(points)
    guard let first = sorted.first else { return [] }
    var trend = first.kg
    var previousDay = first.day
    var result = [WeightPoint(day: first.day, kg: trend)]
    for point in sorted.dropFirst() {
      let gap = Double(point.day.days(since: previousDay))
      trend += (1 - pow(1 - alpha, gap)) * (point.kg - trend)
      previousDay = point.day
      result.append(WeightPoint(day: point.day, kg: trend))
    }
    return result
  }

  /// Days whose weigh-in is more than `thresholdKg` from the median of its neighbours: up to
  /// 3 weigh-ins before and 3 after, each within 14 days; at least 3 neighbours needed.
  /// These are queried with the user, never dropped (02 §3.1).
  public static func suspiciousDays(
    _ points: [WeightPoint], thresholdKg: Double = CoachConfig.default.outlierThresholdKg
  ) -> Set<DayKey> {
    var config = CoachConfig.default
    config.outlierThresholdKg = thresholdKg
    return suspiciousDays(points, config: config)
  }

  /// `suspiciousDays(_:thresholdKg:)` with every neighbourhood value from `config`.
  public static func suspiciousDays(_ points: [WeightPoint], config: CoachConfig) -> Set<DayKey> {
    let sorted = sortedByDay(points)
    let side = max(0, config.outlierNeighboursEachSide)
    let window = config.outlierNeighbourWindowDays
    var flagged = Set<DayKey>()
    for (index, point) in sorted.enumerated() {
      let before = sorted[..<index]
        .filter { point.day.days(since: $0.day) <= window }
        .suffix(side)
      let after = sorted[(index + 1)...]
        .filter { $0.day.days(since: point.day) <= window }
        .prefix(side)
      let neighbours = (before + after).map(\.kg)
      guard neighbours.count >= config.outlierMinNeighbours, !neighbours.isEmpty else { continue }
      if abs(point.kg - median(neighbours)) > config.outlierThresholdKg {
        flagged.insert(point.day)
      }
    }
    return flagged
  }

  /// The prototype's trailing rate, shown as an "early estimate" (02 §3.2): weigh-ins in
  /// `today - (earlyWindowDays - 1) ... today`, at least `earlyMinWeighIns` of them, spanning at
  /// least `earlyMinSpanDays`. nil otherwise ("no rate shown"). Never drives a target change.
  public static func earlyEstimate(
    _ points: [WeightPoint], today: DayKey, config: CoachConfig = .default
  ) -> RateEstimate? {
    let start = today.adding(days: -(config.earlyWindowDays - 1))
    let inWindow = sortedByDay(points.filter { $0.day >= start && $0.day <= today })
    guard inWindow.count >= max(2, config.earlyMinWeighIns),
      let first = inWindow.first, let last = inWindow.last
    else { return nil }
    let span = last.day.days(since: first.day)
    guard span >= config.earlyMinSpanDays else { return nil }
    let (xs, ys) = series(inWindow)
    return RateEstimate(
      kgPerWeek: slope(xs: xs, ys: ys) * 7,
      standardError: slopeStandardError(xs: xs, ys: ys).map { $0 * 7 },
      windowStart: start,
      windowEnd: today,
      pointCount: inWindow.count,
      spanDays: span)
  }

  // MARK: Helpers

  private struct Fit {
    let n: Int
    let slope: Double
    let intercept: Double
    let sxx: Double
  }

  private static func fit(xs: [Double], ys: [Double]) -> Fit? {
    let n = min(xs.count, ys.count)
    guard n >= 2 else { return nil }
    let x = xs.prefix(n)
    let y = ys.prefix(n)
    let meanX = x.reduce(0, +) / Double(n)
    let meanY = y.reduce(0, +) / Double(n)
    var sxx = 0.0
    var sxy = 0.0
    for (xi, yi) in zip(x, y) {
      sxx += (xi - meanX) * (xi - meanX)
      sxy += (xi - meanX) * (yi - meanY)
    }
    guard sxx != 0 else { return nil }
    let slope = sxy / sxx
    return Fit(n: n, slope: slope, intercept: meanY - slope * meanX, sxx: sxx)
  }

  /// x = days since the first point (the slope does not depend on the origin), y = kg.
  private static func series(_ points: [WeightPoint]) -> (xs: [Double], ys: [Double]) {
    let sorted = sortedByDay(points)
    guard let origin = sorted.first?.day else { return ([], []) }
    return (sorted.map { Double($0.day.days(since: origin)) }, sorted.map(\.kg))
  }

  /// Stable sort by day, so equal days keep their input order (deterministic).
  private static func sortedByDay(_ points: [WeightPoint]) -> [WeightPoint] {
    points.enumerated()
      .sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }
      .map(\.element)
  }

  private static func median(_ values: [Double]) -> Double {
    let s = values.sorted()
    let mid = s.count / 2
    return s.count % 2 == 1 ? s[mid] : (s[mid - 1] + s[mid]) / 2
  }
}

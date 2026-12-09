import Foundation

public enum Band {
  /// The band in kg/week for the current body weight (percent mode converts).
  ///
  /// In `percentPerWeek` mode `min` and `max` are percents: 0.25 % of 60 kg is 0.15 kg.
  /// Reversed bounds are put in order, so the result is always a valid range.
  public static func kgPerWeek(
    mode: BandMode, min: Double, max: Double, bodyWeightKg: Double
  ) -> ClosedRange<Double> {
    let (a, b): (Double, Double) =
      switch mode {
      case .kgPerWeek: (min, max)
      case .percentPerWeek: (min / 100 * bodyWeightKg, max / 100 * bodyWeightKg)
      }
    return Swift.min(a, b)...Swift.max(a, b)
  }
}

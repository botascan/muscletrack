import Foundation

public enum Rounding {
  /// Relative tolerance (in units of `step`) that absorbs binary noise at the halfway point,
  /// so `2750 * 1.1` (3025.0000000000005) and `3025 - 1e-12` both round like 3025.
  static let halfwayTolerance = 1e-9

  /// Rounds to the nearest multiple of `step`; exact halves go up (toward +infinity).
  ///
  /// `halfUp(2975, toNearest: 50) == 3000`, `halfUp(-25, toNearest: 50) == 0`.
  /// A step that is not positive and finite, or a non-finite value, returns `value` unchanged.
  public static func halfUp(_ value: Double, toNearest step: Double) -> Double {
    guard step > 0, step.isFinite, value.isFinite else { return value }
    let multiples = (value / step + 0.5 + halfwayTolerance).rounded(.down)
    let result = multiples * step
    return result == 0 ? 0 : result  // never -0.0
  }
}

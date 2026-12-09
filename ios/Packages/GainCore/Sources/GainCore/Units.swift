import Foundation

/// Metric and imperial display. Storage is always metric (01).
public enum Units {
  /// The international pound, exactly (kg).
  static let kgPerPound = 0.453_592_37
  /// The inch, exactly (cm).
  static let cmPerInch = 2.54
  static let inchesPerFoot = 12.0
  /// Absorbs binary noise so 182.88 cm is 6 ft 0 in, never 5 ft 12 in.
  static let inchTolerance = 1e-9

  public static func pounds(fromKg kg: Double) -> Double {
    kg / kgPerPound
  }

  public static func kg(fromPounds lb: Double) -> Double {
    lb * kgPerPound
  }

  /// Whole feet and the remaining inches (`0 <= inches < 12`). Zero, negative or non-finite
  /// heights give `(0, 0)`.
  public static func feetInches(fromCm cm: Double) -> (feet: Int, inches: Double) {
    guard cm > 0, cm.isFinite else { return (0, 0) }
    let totalInches = cm / cmPerInch
    var feet = Int((totalInches / inchesPerFoot).rounded(.down))
    var inches = totalInches - Double(feet) * inchesPerFoot
    if inches >= inchesPerFoot - inchTolerance {
      feet += 1
      inches = max(0, inches - inchesPerFoot)
    }
    return (feet, inches)
  }

  public static func cm(feet: Int, inches: Double) -> Double {
    (Double(feet) * inchesPerFoot + inches) * cmPerInch
  }
}

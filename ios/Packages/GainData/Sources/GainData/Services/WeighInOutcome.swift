import Foundation

/// What `LogService.recordWeighIn` did with a weigh-in (one per day, 02 §3.1).
public enum WeighInOutcome {
  /// The day had no weigh-in; this one was added.
  case inserted(WeighIn)
  /// The day's weigh-in was updated in place. The weigh-in sheet says what it replaced
  /// ("Replaces 70.2 kg from 07:10", 03).
  case replaced(WeighIn, previousKg: Double, previousMeasuredAt: Date)
  /// Nothing changed: for example a Health sample later than the day's earliest, a Health
  /// sample on a day with a manual entry, an import on a day that already has one, or a repeat.
  case keptExisting(WeighIn)

  /// The weigh-in the day keeps.
  public var weighIn: WeighIn {
    switch self {
    case .inserted(let w), .keptExisting(let w): w
    case .replaced(let w, _, _): w
    }
  }
}

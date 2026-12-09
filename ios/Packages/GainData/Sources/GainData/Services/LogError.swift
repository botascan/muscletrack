import Foundation

/// Errors thrown by `LogService`. Validation errors are thrown before anything is written.
public enum LogError: Error, Equatable {
  /// A quantity that is not finite or not greater than zero.
  case invalidQuantity
  /// A meal multiplier that is not finite or not greater than zero.
  case invalidMultiplier
  /// Quick-add macros: kcal must be greater than zero, every value finite and not negative.
  case invalidMacros
  /// A weight that is not finite or outside `LogService.weightRangeKg`.
  case invalidWeight
  /// Copying a day onto itself.
  case sameDay
  /// No log entry with the given identifier.
  case notFound
}

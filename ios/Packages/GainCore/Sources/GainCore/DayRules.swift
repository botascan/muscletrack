import Foundation

/// One day's log, aggregated. Built by `GainData` from entries, status and tags.
public struct DaySummary: Sendable, Hashable {
  public var day: DayKey
  public var macros: Macros
  public var entryCount: Int
  public var completion: DayCompletion
  public var tags: Set<DayTagKind>

  public init(
    day: DayKey, macros: Macros, entryCount: Int, completion: DayCompletion = .unknown,
    tags: Set<DayTagKind> = []
  ) {
    self.day = day
    self.macros = macros
    self.entryCount = entryCount
    self.completion = completion
    self.tags = tags
  }
}

/// Whether a day's intake can be used (02 §3.3) and whether it is neutral (02 §3.4).
public enum DayRules {
  /// Absorbs binary noise in summed entries, so 1919.9999999999998 kcal is 60 % of 3200.
  static let fractionTolerance = 1e-9

  /// Presumed complete: at least `presumedCompleteMinEntries` entries and at least
  /// `presumedCompleteMinFraction` of the calorie target, and not marked partial.
  public static func isPresumedComplete(
    _ s: DaySummary, caloriesTarget: Double, config: CoachConfig = .default
  ) -> Bool {
    s.completion != .partial
      && s.entryCount >= config.presumedCompleteMinEntries
      && s.macros.kcal >= config.presumedCompleteMinFraction * caloriesTarget - fractionTolerance
  }

  /// Usable: confirmed complete, or presumed complete and not marked partial.
  /// A complete day does not need to reach the target (02 §9).
  public static func isComplete(
    _ s: DaySummary, caloriesTarget: Double, config: CoachConfig = .default
  ) -> Bool {
    s.completion == .complete
      || isPresumedComplete(s, caloriesTarget: caloriesTarget, config: config)
  }

  /// Sick or travelling: left out of intake means and neutral for rhythm.
  public static func isNeutral(_ s: DaySummary) -> Bool {
    s.tags.contains { $0.isNeutralDay }
  }
}

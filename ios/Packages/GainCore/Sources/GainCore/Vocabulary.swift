import Foundation

// Shared vocabulary. Every enum has a stable `String` raw value: SwiftData stores the raw
// value (04-architecture.md), and exports use it. Never rename a raw value.

/// How a food's macros are expressed.
public enum FoodBasis: String, CaseIterable, Sendable, Codable {
  /// Macros per 100 g; quantities are grams.
  case per100g
  /// Macros per unit (egg, slice, tbsp); quantities are unit counts.
  case perUnit

  /// The prototype's `basis` column: `100g` or `unit`.
  public init?(cliValue: String) {
    switch cliValue {
    case "100g": self = .per100g
    case "unit": self = .perUnit
    default: return nil
    }
  }
}

public enum SexOption: String, CaseIterable, Sendable, Codable {
  case male, female, preferNotToSay
}

/// Activity, described to the user by daily life (02 §2), not adjectives.
public enum ActivityLevel: String, CaseIterable, Sendable, Codable {
  case sedentary, light, moderate, high

  public var multiplier: Double {
    switch self {
    case .sedentary: 1.2
    case .light: 1.375
    case .moderate: 1.55
    case .high: 1.725
    }
  }
}

public enum TrainingExperience: String, CaseIterable, Sendable, Codable {
  case novice, intermediate, advanced
}

public enum UnitSystem: String, CaseIterable, Sendable, Codable {
  case metric, imperial
}

/// How the weekly gain band is expressed.
public enum BandMode: String, CaseIterable, Sendable, Codable {
  /// kg per week (default 0.25 to 0.50).
  case kgPerWeek
  /// Percent of body weight per week (0.25 to 0.50 %).
  case percentPerWeek
}

public enum TargetSource: String, CaseIterable, Sendable, Codable {
  case onboarding, manual, coach, importCLI, restore
}

public enum WeighInSource: String, CaseIterable, Sendable, Codable {
  case manual, health, importCLI, watch
}

/// Whether a day's log is finished (02 §3.3).
public enum DayCompletion: String, CaseIterable, Sendable, Codable {
  case unknown, complete, partial
}

/// Private context for a day (02 §3.4).
public enum DayTagKind: String, CaseIterable, Sendable, Codable {
  case sick, travelling, unusualTraining, routineChange

  /// Sick and travelling days are left out of intake means and rhythm.
  public var isNeutralDay: Bool { self == .sick || self == .travelling }
}

/// Where a log entry was written from.
public enum EntrySource: String, CaseIterable, Sendable, Codable {
  case app, widget, intent, watch, notification, importCLI, restore, debug
}

/// Where a food came from.
public enum FoodOrigin: String, CaseIterable, Sendable, Codable {
  case seed, user, importCLI, barcode, recipe, quickAdd
}

/// Range status, replacing the prototype's emoji (03-design.md). Never red.
public enum RangeStatus: String, Sendable, Codable {
  case inRange, close, below, above
}

/// The eating-disorder screening answer (06).
public enum ScreeningAnswer: String, CaseIterable, Sendable, Codable {
  case unanswered, no, yes, skipped
}

/// "How did eating feel this week?" (02 §3.5).
public enum Appetite: String, CaseIterable, Sendable, Codable {
  case easy, fine, hard
}

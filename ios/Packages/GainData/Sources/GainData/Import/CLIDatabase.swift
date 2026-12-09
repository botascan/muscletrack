import Foundation
import GainCore

/// The contents of a command-line app database (`~/.muscletrack/data.db`), as read by
/// `CLIImporter.read(url:)`. Values are exactly as stored; nothing has been written yet.
public struct CLIDatabase: Sendable, Hashable {
  /// A row of `foods`.
  public struct FoodRow: Sendable, Hashable {
    public var id: Int64
    public var name: String
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var basis: FoodBasis
    public var unitName: String
  }

  /// A row of `meals`. `key` is the CLI's command name ("evening_snack").
  public struct MealRow: Sendable, Hashable {
    public var id: Int64
    public var key: String
    public var name: String
  }

  /// A row of `meal_components`.
  public struct ComponentRow: Sendable, Hashable {
    public var id: Int64
    public var mealID: Int64
    public var foodID: Int64
    public var quantity: Double
  }

  /// A row of `log_entries`, with the food name and unit resolved for both schema versions.
  public struct LogRow: Sendable, Hashable {
    public var id: Int64
    public var day: DayKey
    /// Nil when the food was deleted in the CLI.
    public var foodID: Int64?
    public var foodName: String
    public var unitName: String
    public var quantity: Double
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double

    public var macros: Macros { Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat) }
  }

  /// A row of `weight_entries` (one per day in the CLI).
  public struct WeightRow: Sendable, Hashable {
    public var id: Int64
    public var day: DayKey
    public var kg: Double
  }

  /// `PRAGMA user_version`: 0 before the CLI stored names on log entries, 1 after.
  public var schemaVersion: Int
  public var foods: [FoodRow]
  public var meals: [MealRow]
  public var components: [ComponentRow]
  public var logEntries: [LogRow]
  public var weights: [WeightRow]
  /// The `settings` table as stored (key to value).
  public var settings: [String: Double]
  /// Rows left out because their date could not be read. The CLI validates dates, so this is
  /// normally 0; it is kept so the app can say so instead of dropping rows silently.
  public var skippedRows: Int

  /// The CLI's targets: each `settings` row over the prototype defaults, as the CLI's
  /// `get_targets` does.
  public var targets: TargetValues {
    let d = TargetValues.prototypeDefaults
    func value(_ key: String, _ fallback: Double) -> Double { settings[key] ?? fallback }
    return TargetValues(
      calories: value("calories", d.calories),
      caloriesMin: value("calories_min", d.caloriesMin),
      caloriesMax: value("calories_max", d.caloriesMax),
      protein: value("protein", d.protein),
      proteinMin: value("protein_min", d.proteinMin),
      proteinMax: value("protein_max", d.proteinMax),
      fat: value("fat", d.fat),
      fatMin: value("fat_min", d.fatMin),
      fatMax: value("fat_max", d.fatMax))
  }

  /// The earliest day with a log entry or a weigh-in.
  public var firstDay: DayKey? {
    let days = logEntries.map(\.day) + weights.map(\.day)
    return days.min()
  }

  /// The latest day with a log entry or a weigh-in.
  public var lastDay: DayKey? {
    let days = logEntries.map(\.day) + weights.map(\.day)
    return days.max()
  }
}

/// Why a file could not be read as a command-line app database. Messages never contain file
/// paths or data from the file.
public enum CLIImportError: Error, Equatable, Sendable, CustomStringConvertible {
  /// The file could not be copied or opened (no permission, not downloaded, removed).
  case unreadable
  /// The file is not a SQLite database, or it is damaged.
  case notADatabase
  /// A SQLite database, but not the command-line app's: these tables are missing.
  case missingTables([String])
  /// Written by a newer command-line app (`PRAGMA user_version` above 1).
  case unsupportedVersion(Int)

  public var description: String {
    switch self {
    case .unreadable: "The file could not be read."
    case .notADatabase: "The file is not a MuscleTrack database, or it is damaged."
    case .missingTables(let tables):
      "The database is missing tables: \(tables.joined(separator: ", "))."
    case .unsupportedVersion(let version):
      "The database was written by a newer version of the command-line app (\(version))."
    }
  }
}

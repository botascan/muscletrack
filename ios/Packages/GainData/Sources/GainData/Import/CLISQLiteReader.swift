import Foundation
import GainCore
import SQLite3

/// Reads a command-line app database without ever writing to it (04-architecture.md,
/// "Import and export").
///
/// The file (and a `-wal` beside it, if any) is copied with coordinated reading into a private
/// temporary directory, and the copy is opened read-only. SQLite never touches the user's
/// file, so no `-wal` or `-shm` appears next to it and the CLI keeps working.
enum CLISQLiteReader {
  static let requiredTables = [
    "foods", "meals", "meal_components", "log_entries", "weight_entries", "settings",
  ]
  static let newestSchemaVersion = 1
  static let unknownFoodName = "Unknown food"
  static let defaultUnitName = "g"

  static func read(url: URL) throws(CLIImportError) -> CLIDatabase {
    let fm = FileManager.default
    let directory = fm.temporaryDirectory.appending(
      path: "MuscleTrack-CLIImport-\(UUID().uuidString)", directoryHint: .isDirectory)
    do {
      try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    } catch {
      throw .unreadable
    }
    defer { try? fm.removeItem(at: directory) }

    let copy = directory.appending(path: "data.db")
    try copyCoordinated(from: url, to: copy)
    let connection = try Connection(readOnly: copy)
    defer { connection.close() }
    return try readDatabase(connection)
  }

  // MARK: Copy

  private static func copyCoordinated(from source: URL, to copy: URL) throws(CLIImportError) {
    let scoped = source.startAccessingSecurityScopedResource()
    defer { if scoped { source.stopAccessingSecurityScopedResource() } }

    let fm = FileManager.default
    var coordinationError: NSError?
    var copied = false
    NSFileCoordinator(filePresenter: nil).coordinate(
      readingItemAt: source, options: [], error: &coordinationError
    ) { readURL in
      do {
        try fm.copyItem(at: readURL, to: copy)
        let wal = sidecar(readURL, "-wal")
        if fm.fileExists(atPath: wal.path(percentEncoded: false)) {
          try fm.copyItem(at: wal, to: sidecar(copy, "-wal"))
        }
        copied = true
      } catch {
        copied = false
      }
    }
    guard coordinationError == nil, copied else { throw .unreadable }
  }

  private static func sidecar(_ url: URL, _ suffix: String) -> URL {
    URL(filePath: url.path(percentEncoded: false) + suffix)
  }

  // MARK: Read

  private static func readDatabase(_ db: Connection) throws(CLIImportError) -> CLIDatabase {
    var tables = Set<String>()
    try db.query("SELECT name FROM sqlite_master WHERE type = 'table'") { row in
      tables.insert(row.text(0) ?? "")
    }
    let missing = requiredTables.filter { !tables.contains($0) }
    guard missing.isEmpty else { throw .missingTables(missing) }

    var version = 0
    try db.query("PRAGMA user_version") { row in version = Int(row.int(0)) }
    guard (0...newestSchemaVersion).contains(version) else { throw .unsupportedVersion(version) }

    // Version 1 stores the name and unit on each entry; version 0 takes them from `foods`, as
    // the CLI's `_migrate` does. Columns are checked too, in case the two ever disagree.
    var logColumns = Set<String>()
    try db.query("PRAGMA table_info(log_entries)") { row in logColumns.insert(row.text(1) ?? "") }
    let storesNames = logColumns.contains("food_name") && logColumns.contains("unit_name")

    var foods: [CLIDatabase.FoodRow] = []
    try db.query(
      "SELECT id, name, kcal, protein, carbs, fat, basis, unit_name FROM foods ORDER BY id"
    ) { row in
      foods.append(
        CLIDatabase.FoodRow(
          id: row.int(0), name: row.text(1) ?? "", kcal: row.double(2), protein: row.double(3),
          carbs: row.double(4), fat: row.double(5),
          basis: FoodBasis(cliValue: row.text(6) ?? "") ?? .per100g,
          unitName: nonEmpty(row.text(7)) ?? defaultUnitName))
    }

    var meals: [CLIDatabase.MealRow] = []
    try db.query("SELECT id, key, name FROM meals ORDER BY id") { row in
      meals.append(
        CLIDatabase.MealRow(id: row.int(0), key: row.text(1) ?? "", name: row.text(2) ?? ""))
    }

    var components: [CLIDatabase.ComponentRow] = []
    try db.query("SELECT id, meal_id, food_id, quantity FROM meal_components ORDER BY meal_id, id")
    {
      row in
      components.append(
        CLIDatabase.ComponentRow(
          id: row.int(0), mealID: row.int(1), foodID: row.int(2), quantity: row.double(3)))
    }

    let nameColumns =
      storesNames
      ? "COALESCE(NULLIF(le.food_name, ''), f.name), COALESCE(NULLIF(le.unit_name, ''), f.unit_name)"
      : "f.name, f.unit_name"
    var entries: [CLIDatabase.LogRow] = []
    var skipped = 0
    try db.query(
      """
      SELECT le.id, le.date, le.food_id, \(nameColumns),
             le.quantity, le.kcal, le.protein, le.carbs, le.fat
      FROM log_entries le LEFT JOIN foods f ON f.id = le.food_id
      ORDER BY le.date, le.id
      """
    ) { row in
      guard let day = parseDay(row.text(1)) else {
        skipped += 1
        return
      }
      entries.append(
        CLIDatabase.LogRow(
          id: row.int(0), day: day, foodID: row.isNull(2) ? nil : row.int(2),
          foodName: nonEmpty(row.text(3)) ?? unknownFoodName,
          unitName: nonEmpty(row.text(4)) ?? defaultUnitName,
          quantity: row.double(5), kcal: row.double(6), protein: row.double(7),
          carbs: row.double(8), fat: row.double(9)))
    }

    var weights: [CLIDatabase.WeightRow] = []
    try db.query("SELECT id, date, weight_kg FROM weight_entries ORDER BY date, id") { row in
      guard let day = parseDay(row.text(1)) else {
        skipped += 1
        return
      }
      weights.append(CLIDatabase.WeightRow(id: row.int(0), day: day, kg: row.double(2)))
    }

    var settings: [String: Double] = [:]
    try db.query("SELECT key, value FROM settings") { row in
      if let key = row.text(0) { settings[key] = row.double(1) }
    }

    return CLIDatabase(
      schemaVersion: version, foods: foods, meals: meals, components: components,
      logEntries: entries, weights: weights, settings: settings, skippedRows: skipped)
  }

  /// The CLI validates dates with `strptime("%Y-%m-%d")`, which also accepts unpadded months
  /// and days ("2026-1-5"), so parse leniently and normalise.
  static func parseDay(_ text: String?) -> DayKey? {
    guard let text else { return nil }
    let parts = text.trimmingCharacters(in: .whitespaces).split(
      separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) }),
      let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
      (0...9999).contains(year), (0...99).contains(month), (0...99).contains(day)
    else { return nil }
    return DayKey(String(format: "%04d-%02d-%02d", year, month, day))
  }

  private static func nonEmpty(_ text: String?) -> String? {
    guard let text, !text.isEmpty else { return nil }
    return text
  }
}

// MARK: SQLite

extension CLISQLiteReader {
  /// A read-only SQLite connection to the private copy.
  fileprivate final class Connection {
    private var handle: OpaquePointer?

    init(readOnly url: URL) throws(CLIImportError) {
      var components = URLComponents()
      components.scheme = "file"
      components.path = url.path(percentEncoded: false)
      components.queryItems = [URLQueryItem(name: "mode", value: "ro")]
      guard let uri = components.string else { throw .unreadable }
      let result = sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil)
      guard result == SQLITE_OK else {
        close()
        throw Self.error(for: result)
      }
    }

    func close() {
      if let handle { sqlite3_close_v2(handle) }
      handle = nil
    }

    func query(_ sql: String, _ each: (Row) throws(CLIImportError) -> Void) throws(CLIImportError) {
      var statement: OpaquePointer?
      let prepared = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
      defer { sqlite3_finalize(statement) }
      guard prepared == SQLITE_OK, let statement else { throw Self.error(for: prepared) }
      while true {
        let step = sqlite3_step(statement)
        if step == SQLITE_DONE { return }
        guard step == SQLITE_ROW else { throw Self.error(for: step) }
        try each(Row(statement: statement))
      }
    }

    static func error(for result: Int32) -> CLIImportError {
      switch result & 0xFF {
      case SQLITE_NOTADB, SQLITE_CORRUPT: .notADatabase
      default: .unreadable
      }
    }
  }

  fileprivate struct Row {
    let statement: OpaquePointer

    func isNull(_ column: Int32) -> Bool {
      sqlite3_column_type(statement, column) == SQLITE_NULL
    }

    func int(_ column: Int32) -> Int64 {
      sqlite3_column_int64(statement, column)
    }

    func double(_ column: Int32) -> Double {
      sqlite3_column_double(statement, column)
    }

    func text(_ column: Int32) -> String? {
      guard !isNull(column), let bytes = sqlite3_column_text(statement, column) else { return nil }
      let count = Int(sqlite3_column_bytes(statement, column))
      return String(decoding: UnsafeBufferPointer(start: bytes, count: count), as: UTF8.self)
    }
  }
}

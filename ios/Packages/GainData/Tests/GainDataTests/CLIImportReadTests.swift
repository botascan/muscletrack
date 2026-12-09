import CryptoKit
import Foundation
import GainCore
import SQLite3
import Testing

@testable import GainData

/// Synthetic CLI fixtures (`ios/Fixtures/make_cli_fixtures.py`) and helpers to make variants.
enum CLIFixture {
  static let foodCount = 17
  static let mealCount = 5
  static let componentCount = 14
  static let logEntryCount = 410
  static let weightCount = 20
  static let firstDay = DayKey(year: 2026, month: 10, day: 1)
  static let lastDay = DayKey(year: 2026, month: 11, day: 9)
  static let orphanEntryID: Int64 = 114
  static let orphanName = "Granola bar (discontinued)"
  static let customFood = "Protein shake (homemade)"
  static let targets = TargetValues(
    calories: 3000, caloriesMin: 2900, caloriesMax: 3300, protein: 150, proteinMin: 140,
    proteinMax: 165, fat: 90, fatMin: 75, fatMax: 105)

  static func url(_ name: String) throws -> URL {
    try #require(
      Bundle.module.url(forResource: name, withExtension: "db", subdirectory: "Resources"))
  }

  /// A private copy of a fixture in a new temporary directory.
  static func temporaryCopy(_ name: String) throws -> (directory: URL, file: URL) {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "CLIFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let file = directory.appending(path: "data.db")
    try FileManager.default.copyItem(at: url(name), to: file)
    return (directory, file)
  }

  struct SQLiteFailure: Error {}

  /// Opens a test-owned database read-write (never a user file).
  static func open(_ url: URL) throws -> OpaquePointer {
    var db: OpaquePointer?
    guard
      sqlite3_open_v2(url.path(percentEncoded: false), &db, SQLITE_OPEN_READWRITE, nil)
        == SQLITE_OK,
      let db
    else {
      sqlite3_close_v2(db)
      throw SQLiteFailure()
    }
    return db
  }

  static func exec(_ db: OpaquePointer, _ sql: String) throws {
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw SQLiteFailure() }
  }

  static func modify(_ url: URL, _ sql: String) throws {
    let db = try open(url)
    defer { sqlite3_close_v2(db) }
    try exec(db, sql)
  }

  static func sha256(_ url: URL) throws -> String {
    SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
  }

  static func importTempDirectoryCount() throws -> Int {
    try FileManager.default.contentsOfDirectory(
      atPath: FileManager.default.temporaryDirectory.path(percentEncoded: false)
    ).filter { $0.hasPrefix("MuscleTrack-CLIImport-") }.count
  }
}

@Suite("CLI import: reading")
@MainActor
struct CLIImportReadTests {
  @Test func readsVersion1() throws {
    let db = try CLIImporter.read(url: CLIFixture.url("cli-v1"))
    #expect(db.schemaVersion == 1)
    #expect(db.foods.count == CLIFixture.foodCount)
    #expect(db.meals.count == CLIFixture.mealCount)
    #expect(db.components.count == CLIFixture.componentCount)
    #expect(db.logEntries.count == CLIFixture.logEntryCount)
    #expect(db.weights.count == CLIFixture.weightCount)
    #expect(db.settings.count == 9)
    #expect(db.skippedRows == 0)
    #expect(db.targets == CLIFixture.targets)
    #expect(db.firstDay == CLIFixture.firstDay)
    #expect(db.lastDay == CLIFixture.lastDay)

    let shake = try #require(db.foods.first { $0.name == CLIFixture.customFood })
    #expect(shake.basis == .perUnit)
    #expect(shake.unitName == "shake")
    let oats = try #require(db.foods.first { $0.name == "Oats (dry)" })
    #expect(oats.basis == .per100g)
    #expect(oats.unitName == "g")
    #expect(db.meals.map(\.key) == ["breakfast", "lunch", "snack", "dinner", "evening_snack"])
    #expect(db.meals.last?.name == "Evening Snack")

    let orphan = try #require(db.logEntries.first { $0.foodID == nil })
    #expect(db.logEntries.filter { $0.foodID == nil }.count == 1)
    #expect(orphan.id == CLIFixture.orphanEntryID)
    #expect(orphan.foodName == CLIFixture.orphanName)
    #expect(orphan.unitName == "bar")
    #expect(orphan.kcal == 190)
    #expect(Set(db.weights.map(\.day)).count == CLIFixture.weightCount)
  }

  @Test func readsVersion0WithNamesFromFoods() throws {
    let v0 = try CLIImporter.read(url: CLIFixture.url("cli-v0"))
    let v1 = try CLIImporter.read(url: CLIFixture.url("cli-v1"))
    #expect(v0.schemaVersion == 0)
    #expect(v0.foods == v1.foods)
    #expect(v0.meals == v1.meals)
    #expect(v0.components == v1.components)
    #expect(v0.weights == v1.weights)
    #expect(v0.targets == CLIFixture.targets)

    // The food is gone and version 0 stored no name: "Unknown food", unit "g".
    let orphan = try #require(v0.logEntries.first { $0.foodID == nil })
    #expect(orphan.id == CLIFixture.orphanEntryID)
    #expect(orphan.foodName == CLIImporter.unknownFoodName)
    #expect(orphan.unitName == "g")
    #expect(orphan.kcal == 190)

    // Every other entry has the same names, units and stored macros in both versions.
    let others0 = v0.logEntries.filter { $0.foodID != nil }
    let others1 = v1.logEntries.filter { $0.foodID != nil }
    #expect(others0 == others1)
    #expect(others0.count == CLIFixture.logEntryCount - 1)
  }

  @Test func neverWritesToTheSourceFile() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    let before = try CLIFixture.sha256(file)
    let modified =
      try FileManager.default.attributesOfItem(
        atPath: file.path(percentEncoded: false))[.modificationDate] as? Date
    let tempDirectories = try CLIFixture.importTempDirectoryCount()

    // Read-only file in a read-only folder: any attempt to write or create a -wal, -shm or
    // -journal beside it would fail.
    let fm = FileManager.default
    try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path(percentEncoded: false))
    try fm.setAttributes(
      [.posixPermissions: 0o555], ofItemAtPath: directory.path(percentEncoded: false))
    defer {
      try? fm.setAttributes(
        [.posixPermissions: 0o755], ofItemAtPath: directory.path(percentEncoded: false))
      try? fm.setAttributes(
        [.posixPermissions: 0o644], ofItemAtPath: file.path(percentEncoded: false))
    }

    _ = try CLIImporter.read(url: file)
    _ = try CLIImporter.read(url: file)

    #expect(try CLIFixture.sha256(file) == before)
    #expect(
      try fm.contentsOfDirectory(atPath: directory.path(percentEncoded: false)) == ["data.db"])
    let modifiedAfter =
      try fm.attributesOfItem(
        atPath: file.path(percentEncoded: false))[.modificationDate] as? Date
    #expect(modifiedAfter == modified)
    // The private copy is cleaned up.
    #expect(try CLIFixture.importTempDirectoryCount() == tempDirectories)
  }

  @Test func readsRowsStillInTheWriteAheadLog() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    // Simulates the CLI holding the database open in WAL mode with an uncheckpointed write.
    let writer = try CLIFixture.open(file)
    defer { sqlite3_close_v2(writer) }
    try CLIFixture.exec(writer, "PRAGMA journal_mode = WAL")
    try CLIFixture.exec(
      writer, "INSERT INTO weight_entries (date, weight_kg) VALUES ('2026-11-20', 74.4)")
    let wal = directory.appending(path: "data.db-wal")
    #expect(FileManager.default.fileExists(atPath: wal.path(percentEncoded: false)))

    let db = try CLIImporter.read(url: file)
    #expect(db.weights.count == CLIFixture.weightCount + 1)
    #expect(db.weights.last?.day == DayKey(year: 2026, month: 11, day: 20))
    #expect(db.weights.last?.kg == 74.4)
  }

  @Test func textFileIsNotADatabase() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: "CLIFixture-\(UUID())")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "notes.db")
    try Data(String(repeating: "date,food,kcal\n2026-10-01,Oats,300\n", count: 200).utf8)
      .write(to: file)
    #expect(throws: CLIImportError.notADatabase) { try CLIImporter.read(url: file) }

    let random = directory.appending(path: "random.db")
    var generator = SystemRandomNumberGenerator()
    try Data((0..<8192).map { _ in UInt8.random(in: 0...255, using: &generator) }).write(to: random)
    #expect(throws: CLIImportError.notADatabase) { try CLIImporter.read(url: random) }
  }

  @Test func damagedDatabaseIsReported() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    // Keep the valid header page, then overwrite the rest with garbage.
    var data = try Data(contentsOf: file)
    for index in 4096..<data.count { data[index] = UInt8(truncatingIfNeeded: index &* 31) }
    try data.write(to: file)
    #expect(throws: CLIImportError.notADatabase) { try CLIImporter.read(url: file) }
  }

  @Test func otherDatabaseHasMissingTables() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    try CLIFixture.modify(file, "DROP TABLE weight_entries; DROP TABLE settings;")
    #expect(throws: CLIImportError.missingTables(["weight_entries", "settings"])) {
      try CLIImporter.read(url: file)
    }
  }

  @Test func newerSchemaVersionIsRefused() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    try CLIFixture.modify(file, "PRAGMA user_version = 2")
    #expect(throws: CLIImportError.unsupportedVersion(2)) { try CLIImporter.read(url: file) }
  }

  @Test func missingFileIsUnreadable() throws {
    let missing = FileManager.default.temporaryDirectory.appending(
      path: "CLIFixture-\(UUID())/data.db")
    #expect(throws: CLIImportError.unreadable) { try CLIImporter.read(url: missing) }
  }

  @Test func errorMessagesContainNoPathOrData() throws {
    let errors: [CLIImportError] = [
      .unreadable, .notADatabase, .missingTables(["settings"]), .unsupportedVersion(2),
    ]
    for error in errors {
      let text = String(describing: error)
      #expect(!text.contains("/"))
      #expect(!text.isEmpty)
    }
  }

  @Test func datesAreReadLikeTheCLIWritesThem() {
    #expect(CLISQLiteReader.parseDay("2026-10-01") == DayKey(year: 2026, month: 10, day: 1))
    #expect(CLISQLiteReader.parseDay("2026-1-5") == DayKey(year: 2026, month: 1, day: 5))
    #expect(CLISQLiteReader.parseDay("2026-02-30") == nil)
    #expect(CLISQLiteReader.parseDay("01/10/2026") == nil)
    #expect(CLISQLiteReader.parseDay("") == nil)
    #expect(CLISQLiteReader.parseDay(nil) == nil)
  }

  @Test func unreadableDatesAreCountedNotImported() throws {
    let (directory, file) = try CLIFixture.temporaryCopy("cli-v1")
    defer { try? FileManager.default.removeItem(at: directory) }
    try CLIFixture.modify(
      file,
      "UPDATE log_entries SET date = 'yesterday' WHERE id = 1; UPDATE log_entries SET date = '2026-10-1' WHERE id = 2;"
    )
    let db = try CLIImporter.read(url: file)
    #expect(db.skippedRows == 1)
    #expect(db.logEntries.count == CLIFixture.logEntryCount - 1)
    #expect(db.logEntries.first { $0.id == 2 }?.day == CLIFixture.firstDay)
  }
}

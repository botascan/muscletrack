import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

/// A `BackupFolderAccess` over plain temporary directories. The bookmark is
/// `"<generation>|<path>"`, so tests can see when it was refreshed.
struct TemporaryFolderAccess: BackupFolderAccess {
  struct Failure: Error {}

  var generation = 1
  var stale = false
  var failResolve = false
  var failBookmark = false

  func bookmark(for url: URL) throws -> Data {
    if failBookmark { throw Failure() }
    return Data("\(generation)|\(url.path(percentEncoded: false))".utf8)
  }

  func resolve(_ bookmark: Data) throws -> (url: URL, isStale: Bool) {
    if failResolve { throw Failure() }
    let text = String(decoding: bookmark, as: UTF8.self)
    guard let bar = text.firstIndex(of: "|") else { throw Failure() }
    return (
      URL(filePath: String(text[text.index(after: bar)...]), directoryHint: .isDirectory), stale
    )
  }

  func withAccess<T>(to url: URL, _ body: (URL) throws -> T) throws -> T {
    try body(url)
  }

  static func generation(of bookmark: Data?) -> String? {
    bookmark.map { String(decoding: $0, as: UTF8.self) }?.split(separator: "|").first.map(
      String.init)
  }
}

@Suite("Backup")
@MainActor
struct BackupServiceTests {
  let container: ModelContainer
  var context: ModelContext { container.mainContext }
  let calendar: Calendar
  let folder: URL

  init() throws {
    container = try GainStore.makeContainer(.inMemory)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Vienna"))
    self.calendar = calendar
    folder = FileManager.default.temporaryDirectory.appending(
      path: "BackupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }

  // MARK: Helpers

  /// Local time in Vienna.
  func at(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(
      from: DateComponents(
        year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))!
  }

  func service(at date: Date, access: TemporaryFolderAccess = TemporaryFolderAccess())
    -> BackupService
  {
    BackupService(context: context, clock: FixedClock(date), calendar: calendar, access: access)
  }

  func files() throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
  }

  func states() throws -> [BackupState] {
    try context.fetch(FetchDescriptor<BackupState>())
  }

  let day = DayKey(year: 2026, month: 12, day: 6)

  func cleanUp() {
    try? FileManager.default.removeItem(at: folder)
  }

  // MARK: Folder

  @Test func withoutAFolderNothingIsWrittenOrRecorded() throws {
    defer { cleanUp() }
    let backups = service(at: at(day, 10))
    #expect(backups.backupIfDue() == .noFolder)
    #expect(backups.backup(reason: .beforeImport) == .noFolder)
    #expect(backups.state() == nil)
    #expect(try states().isEmpty)
    #expect(try files().isEmpty)
  }

  @Test func folderBookmarkLivesInTheSingleState() throws {
    defer { cleanUp() }
    let backups = service(at: at(day, 10))
    try backups.setFolder(folder)
    var second = TemporaryFolderAccess()
    second.generation = 2
    try service(at: at(day, 11), access: second).setFolder(folder)
    #expect(try states().count == 1)
    let state = try #require(backups.state())
    #expect(TemporaryFolderAccess.generation(of: state.folderBookmark) == "2")
    #expect(state.folderDisplayName == folder.lastPathComponent)
    #expect(state.lastBackupAt == nil)
  }

  @Test func settingAFolderFailsLoudly() throws {
    defer { cleanUp() }
    var failing = TemporaryFolderAccess()
    failing.failBookmark = true
    #expect(throws: TemporaryFolderAccess.Failure.self) {
      try service(at: at(day, 10), access: failing).setFolder(folder)
    }
  }

  // MARK: Writing

  @Test func firstBackupWritesTheExportJSON() throws {
    defer { cleanUp() }
    try ExportSampleStore.populate(context)
    let now = at(day, 10, 30)
    let backups = service(at: now)
    try backups.setFolder(folder)

    #expect(backups.backupIfDue() == .written(fileName: "MuscleTrack-2026-12-06.json"))
    #expect(try files() == ["MuscleTrack-2026-12-06.json"])
    let data = try Data(contentsOf: folder.appending(path: "MuscleTrack-2026-12-06.json"))
    #expect(data == (try Exporter.json(Exporter.document(context, exportedAt: now))))
    let restored = try Exporter.decode(data)
    #expect(restored.exportedAt == now)
    #expect(restored.foods.count == 3)

    let state = try #require(backups.state())
    #expect(state.lastBackupAt == now)
    #expect(state.lastAttemptAt == now)
    #expect(state.lastError == nil)
  }

  @Test func fileNameUsesTheLocalDateOfTheInjectedCalendar() throws {
    defer { cleanUp() }
    // 23:30 UTC on 6 December is already 7 December in Vienna.
    let late = ISO8601DateFormatter().date(from: "2026-12-06T23:30:00Z")!
    let backups = service(at: late)
    try backups.setFolder(folder)
    #expect(backups.backup(reason: .manual) == .written(fileName: "MuscleTrack-2026-12-07.json"))
  }

  @Test func sameDayOverwrites() throws {
    defer { cleanUp() }
    let morning = service(at: at(day, 9))
    try morning.setFolder(folder)
    #expect(morning.backup(reason: .manual) == .written(fileName: "MuscleTrack-2026-12-06.json"))
    let evening = at(day, 18)
    #expect(
      service(at: evening).backup(reason: .beforeTargetChange)
        == .written(fileName: "MuscleTrack-2026-12-06.json"))
    #expect(try files() == ["MuscleTrack-2026-12-06.json"])
    let data = try Data(contentsOf: folder.appending(path: "MuscleTrack-2026-12-06.json"))
    #expect(try Exporter.decode(data).exportedAt == evening)
  }

  // MARK: Weekly

  @Test func weeklyBackupIsDueAfterSevenLocalDays() throws {
    defer { cleanUp() }
    let first = service(at: at(day, 10))
    try first.setFolder(folder)
    #expect(first.backupIfDue() == .written(fileName: "MuscleTrack-2026-12-06.json"))
    #expect(service(at: at(day, 22)).backupIfDue() == .notDue)
    #expect(service(at: at(day.adding(days: 6), 23, 59)).backupIfDue() == .notDue)
    // Seven local days later, even at an earlier hour.
    let due = at(day.adding(days: 7), 0, 30)
    #expect(service(at: due).backupIfDue() == .written(fileName: "MuscleTrack-2026-12-13.json"))
    #expect(try #require(first.state()).lastBackupAt == due)
    #expect(service(at: at(day.adding(days: 8), 9)).backupIfDue() == .notDue)
  }

  @Test func backupWithAReasonIgnoresTheWeeklySchedule() throws {
    defer { cleanUp() }
    let backups = service(at: at(day, 10))
    try backups.setFolder(folder)
    #expect(backups.backupIfDue() == .written(fileName: "MuscleTrack-2026-12-06.json"))
    let tomorrow = service(at: at(day.adding(days: 1), 10))
    #expect(tomorrow.backupIfDue() == .notDue)
    for reason in [BackupReason.beforeImport, .beforeRestore, .beforeTargetChange, .manual] {
      #expect(tomorrow.backup(reason: reason) == .written(fileName: "MuscleTrack-2026-12-07.json"))
    }
  }

  @Test func aBackupDatedInTheFutureDoesNotStopWeeklyBackups() throws {
    defer { cleanUp() }
    let future = service(at: at(day.adding(days: 30), 10))
    try future.setFolder(folder)
    #expect(future.backupIfDue() == .written(fileName: "MuscleTrack-2027-01-05.json"))
    #expect(
      service(at: at(day, 10)).backupIfDue() == .written(fileName: "MuscleTrack-2026-12-06.json"))
  }

  // MARK: Rotation

  @Test func rotationKeepsTheNewestEightAndLeavesOtherFilesAlone() throws {
    defer { cleanUp() }
    let unrelated = [
      "notes.txt", "MuscleTrack-2020-01-01.json.bak", "MuscleTrack-2020-1-01.json",
      "muscletrack-2020-01-01.json", "MuscleTrack-2020-01-01 copy.json",
      "MuscleTrack-2020-01-02.JSON", ".MuscleTrack-2020-01-01.json.icloud",
      "MuscleTrack-20200101.json",
    ]
    for name in unrelated {
      try Data("keep".utf8).write(to: folder.appending(path: name))
    }
    try service(at: at(day, 10)).setFolder(folder)

    var written: [String] = []
    for offset in 0..<10 {
      let outcome = service(at: at(day.adding(days: offset * 7), 10)).backupIfDue()
      guard case .written(let name) = outcome else {
        Issue.record("Expected a backup, got \(outcome)")
        return
      }
      written.append(name)
    }
    #expect(Set(written).count == 10)
    let backups = try files().filter(BackupService.isBackupFileName)
    #expect(backups.count == BackupService.keepCount)
    #expect(backups == Array(written.suffix(8)).sorted())
    #expect(!backups.contains(written[0]))
    #expect(!backups.contains(written[1]))
    for name in unrelated {
      let path = folder.appending(path: name).path(percentEncoded: false)
      #expect(FileManager.default.fileExists(atPath: path), "\(name)")
      #expect(try String(contentsOfFile: path, encoding: .utf8) == "keep")
    }
    let remaining = try files()
    #expect(remaining == (unrelated + written.suffix(8)).sorted())
  }

  @Test func rotationNeverDeletesTheFileJustWritten() throws {
    defer { cleanUp() }
    // Eight newer backups already exist (for example after the clock was moved back).
    for offset in 1...8 {
      let name = BackupService.fileName(for: day.adding(days: offset))
      try Data("{}".utf8).write(to: folder.appending(path: name))
    }
    let backups = service(at: at(day, 10))
    try backups.setFolder(folder)
    #expect(backups.backup(reason: .manual) == .written(fileName: "MuscleTrack-2026-12-06.json"))
    #expect(try files().contains("MuscleTrack-2026-12-06.json"))
    #expect(try files().count == 9)
  }

  /// A file dated after today (written while the clock was wrong) does not take one of the
  /// eight places, so real restore points are not deleted early (D4).
  @Test func futureDatedFilesDoNotPushOutRealBackups() throws {
    defer { cleanUp() }
    let future = BackupService.fileName(for: day.adding(days: 400))
    try Data("{}".utf8).write(to: folder.appending(path: future))
    try service(at: at(day, 10)).setFolder(folder)
    for offset in 0..<8 {
      _ = service(at: at(day.adding(days: offset * 7), 10)).backupIfDue()
    }
    let backups = try files().filter(BackupService.isBackupFileName)
    #expect(backups.count == 9)
    #expect(backups.contains(future))
    #expect(backups.contains(BackupService.fileName(for: day)))
  }

  @Test func backupFileNamesAreMatchedExactly() {
    defer { cleanUp() }
    #expect(BackupService.isBackupFileName("MuscleTrack-2026-12-06.json"))
    #expect(!BackupService.isBackupFileName("MuscleTrack-2026-12-6.json"))
    #expect(!BackupService.isBackupFileName("MuscleTrack-2026-12-06.json.tmp"))
    #expect(!BackupService.isBackupFileName("MuscleTrack-2026_12_06.json"))
    #expect(!BackupService.isBackupFileName("MuscleTrack-２０２６-12-06.json"))  // full-width digits
    #expect(!BackupService.isBackupFileName("XMuscleTrack-2026-12-06.json"))
    #expect(BackupService.fileName(for: day) == "MuscleTrack-2026-12-06.json")
  }

  // MARK: Bookmarks and errors

  @Test func staleBookmarkIsRefreshed() throws {
    defer { cleanUp() }
    try service(at: at(day, 9)).setFolder(folder)
    var stale = TemporaryFolderAccess()
    stale.stale = true
    stale.generation = 2
    let backups = service(at: at(day, 10), access: stale)
    #expect(backups.backup(reason: .manual) == .written(fileName: "MuscleTrack-2026-12-06.json"))
    let state = try #require(backups.state())
    #expect(TemporaryFolderAccess.generation(of: state.folderBookmark) == "2")
    #expect(state.lastError == nil)
  }

  @Test func staleBookmarkThatCannotBeRefreshedAsksForTheFolderAgain() throws {
    defer { cleanUp() }
    try service(at: at(day, 9)).setFolder(folder)
    var stale = TemporaryFolderAccess()
    stale.stale = true
    stale.failBookmark = true
    let now = at(day, 10)
    let backups = service(at: now, access: stale)
    #expect(backups.backupIfDue() == .needsFolderAgain)
    let state = try #require(backups.state())
    #expect(state.lastError == BackupService.Message.folderUnavailable)
    #expect(state.lastAttemptAt == now)
    #expect(state.lastBackupAt == nil)
    #expect(TemporaryFolderAccess.generation(of: state.folderBookmark) == "1")
    #expect(try files().isEmpty)
  }

  @Test func unresolvableBookmarkAsksForTheFolderAgainUntilChosen() throws {
    defer { cleanUp() }
    try service(at: at(day, 9)).setFolder(folder)
    var broken = TemporaryFolderAccess()
    broken.failResolve = true
    let now = at(day, 10)
    let backups = service(at: now, access: broken)
    #expect(backups.backup(reason: .beforeImport) == .needsFolderAgain)
    var state = try #require(backups.state())
    #expect(state.lastError == BackupService.Message.folderUnavailable)
    #expect(state.lastAttemptAt == now)
    #expect(try files().isEmpty)

    // Choosing the folder again clears the error; the next backup succeeds.
    let fixed = service(at: at(day, 11))
    try fixed.setFolder(folder)
    #expect(try #require(fixed.state()).lastError == nil)
    #expect(
      fixed.backup(reason: .beforeImport) == .written(fileName: "MuscleTrack-2026-12-06.json"))
    state = try #require(fixed.state())
    #expect(state.lastBackupAt == at(day, 11))
  }

  @Test func writeFailureIsRecordedWithoutPathsAndClearedBySuccess() throws {
    defer { cleanUp() }
    let gone = folder.appending(path: "removed", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: gone, withIntermediateDirectories: true)
    let backups = service(at: at(day, 10))
    try backups.setFolder(gone)
    try FileManager.default.removeItem(at: gone)

    let outcome = backups.backupIfDue()
    guard case .failed(let message) = outcome else {
      Issue.record("Expected a failure, got \(outcome)")
      return
    }
    #expect(message.hasPrefix(BackupService.Message.writeFailed))
    #expect(!message.contains("/"))
    #expect(!message.contains("removed"))
    var state = try #require(backups.state())
    #expect(state.lastError == message)
    #expect(state.lastAttemptAt == at(day, 10))
    #expect(state.lastBackupAt == nil)

    // A failed attempt does not count as a backup: still due an hour later, and success clears
    // the error.
    try FileManager.default.createDirectory(at: gone, withIntermediateDirectories: true)
    let later = service(at: at(day, 11))
    #expect(later.backupIfDue() == .written(fileName: "MuscleTrack-2026-12-06.json"))
    state = try #require(later.state())
    #expect(state.lastError == nil)
    #expect(state.lastBackupAt == at(day, 11))
  }

  @Test func securityScopedAccessRoundTripsAFolder() throws {
    defer { cleanUp() }
    let access = SecurityScopedFolderAccess()
    let bookmark = try access.bookmark(for: folder)
    let resolved = try access.resolve(bookmark)
    #expect(
      resolved.url.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        == folder.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false))
    let wrote = try access.withAccess(to: resolved.url) { url in
      try Data("x".utf8).write(to: url.appending(path: "probe.txt"))
      return true
    }
    #expect(wrote)
  }
}

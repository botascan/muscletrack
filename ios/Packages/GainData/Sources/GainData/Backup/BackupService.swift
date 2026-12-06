import Foundation
import GainCore
import SwiftData

public enum BackupReason: String, Sendable {
  case weekly, beforeImport, beforeRestore, beforeTargetChange, manual
}

public enum BackupOutcome: Sendable, Equatable {
  case written(fileName: String)
  case notDue
  case noFolder
  case needsFolderAgain
  case failed(String)
}

/// Automatic backup (F25): `MuscleTrack-yyyy-MM-dd.json` (the export JSON) in a folder the user
/// picked once, weekly and before imports, restores and target changes. Keeps the newest 8.
///
/// Never fails silently: every failure is returned and recorded in the single `BackupState`
/// (`lastError`, `lastAttemptAt`). Messages never contain file paths or personal data.
@MainActor public final class BackupService {
  public static let keepCount = 8
  /// A weekly backup is due when the last one is at least this many local days old.
  public static let intervalDays = 7
  static let fileNamePrefix = "MuscleTrack-"
  static let fileNameSuffix = ".json"

  enum Message {
    static let folderUnavailable = "The backup folder is no longer available. Choose it again."
    static let exportFailed = "The backup could not be created."
    static let writeFailed = "The backup could not be saved in the backup folder."
    static let rotationFailed = "The backup was saved, but older backups could not be removed."
    static let stateNotSaved = "The backup was saved, but its status could not be recorded."
  }

  private let context: ModelContext
  private let clock: any GainClock
  private let calendar: Calendar
  private let access: any BackupFolderAccess

  public init(
    context: ModelContext, clock: any GainClock = SystemClock(), calendar: Calendar = .current,
    access: any BackupFolderAccess = SecurityScopedFolderAccess()
  ) {
    self.context = context
    self.clock = clock
    self.calendar = calendar
    self.access = access
  }

  /// Stores the folder the user picked. Clears an earlier error.
  public func setFolder(_ url: URL) throws {
    let bookmark = try access.bookmark(for: url)
    let state = try currentState() ?? insertState()
    state.folderBookmark = bookmark
    state.folderDisplayName = url.lastPathComponent
    state.lastError = nil
    do {
      try context.save()
    } catch {
      context.rollback()
      throw error
    }
  }

  /// The single backup state, if a folder was ever chosen.
  public func state() -> BackupState? {
    try? currentState()
  }

  /// Writes the weekly backup when none exists yet or the last is 7 or more local days old.
  @discardableResult public func backupIfDue() -> BackupOutcome {
    let now = clock.now()
    let state: BackupState?
    do {
      state = try currentState()
    } catch {
      return .failed(Message.exportFailed)
    }
    guard let state, state.folderBookmark != nil else { return .noFolder }
    if let last = state.lastBackupAt, !isDue(lastBackupAt: last, now: now) { return .notDue }
    return perform(state: state, now: now)
  }

  /// Writes a backup now, whatever the date of the last one.
  @discardableResult public func backup(reason: BackupReason) -> BackupOutcome {
    let now = clock.now()
    let state: BackupState?
    do {
      state = try currentState()
    } catch {
      return .failed(Message.exportFailed)
    }
    guard let state, state.folderBookmark != nil else { return .noFolder }
    return perform(state: state, now: now)
  }

  // MARK: Rules

  /// Due at 7 or more local days, or when the last backup is dated in the future (the clock
  /// was changed), so backups never stop.
  func isDue(lastBackupAt last: Date, now: Date) -> Bool {
    let days = localDay(now).days(since: localDay(last))
    return days >= Self.intervalDays || days < 0
  }

  static func fileName(for day: DayKey) -> String {
    fileNamePrefix + day.rawValue + fileNameSuffix
  }

  /// Exactly `MuscleTrack-dddd-dd-dd.json` with ASCII digits.
  static func isBackupFileName(_ name: String) -> Bool {
    guard name.hasPrefix(fileNamePrefix), name.hasSuffix(fileNameSuffix) else { return false }
    let middle = Array(
      name.utf8.dropFirst(fileNamePrefix.utf8.count).dropLast(fileNameSuffix.utf8.count))
    guard middle.count == 10 else { return false }
    for (index, byte) in middle.enumerated() {
      let isDigit = (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
      let ok = (index == 4 || index == 7) ? byte == UInt8(ascii: "-") : isDigit
      guard ok else { return false }
    }
    return true
  }

  // MARK: Writing

  private func perform(state: BackupState, now: Date) -> BackupOutcome {
    guard let bookmark = state.folderBookmark else { return .noFolder }

    let folder: URL
    do {
      let resolved = try access.resolve(bookmark)
      folder = resolved.url
      if resolved.isStale {
        state.folderBookmark = try access.withAccess(to: folder) { try access.bookmark(for: $0) }
      }
    } catch {
      return fail(state, now: now, outcome: .needsFolderAgain, message: Message.folderUnavailable)
    }

    let data: Data
    do {
      data = try Exporter.json(Exporter.document(context, exportedAt: now))
    } catch {
      return fail(state, now: now, message: Message.exportFailed, error: error)
    }

    let fileName = Self.fileName(for: localDay(now))
    var rotationError: (any Error)?
    do {
      try access.withAccess(to: folder) { directory in
        try Self.writeCoordinated(data, to: directory.appending(path: fileName))
        do {
          try Self.rotate(in: directory, keeping: fileName)
        } catch {
          rotationError = error
        }
      }
    } catch {
      return fail(state, now: now, message: Message.writeFailed, error: error)
    }

    // The new file is written even when older ones could not be removed: report it as written
    // and keep the rotation problem as the status note (K5).
    state.lastBackupAt = now
    state.lastAttemptAt = now
    state.lastError = rotationError.map { Message.rotationFailed + Self.code($0) }
    do {
      try context.save()
    } catch {
      return .failed(Message.stateNotSaved + Self.code(error))
    }
    return .written(fileName: fileName)
  }

  /// Records a failure and returns it.
  private func fail(
    _ state: BackupState, now: Date, outcome: BackupOutcome? = nil, message: String,
    error: (any Error)? = nil
  ) -> BackupOutcome {
    let text = message + (error.map(Self.code) ?? "")
    state.lastAttemptAt = now
    state.lastError = text
    do {
      try context.save()
    } catch {
      return .failed(text + " " + Message.stateNotSaved)
    }
    return outcome ?? .failed(text)
  }

  /// The error's domain and code, which carry no path or personal data.
  private static func code(_ error: any Error) -> String {
    let ns = error as NSError
    return " (\(ns.domain) \(ns.code))"
  }

  private static func writeCoordinated(_ data: Data, to url: URL) throws {
    var coordinationError: NSError?
    var writeError: (any Error)?
    NSFileCoordinator(filePresenter: nil).coordinate(
      writingItemAt: url, options: .forReplacing, error: &coordinationError
    ) { target in
      do {
        try data.write(to: target, options: .atomic)
      } catch {
        writeError = error
      }
    }
    if let coordinationError { throw coordinationError }
    if let writeError { throw writeError }
  }

  /// Keeps the newest `keepCount` backup files and deletes older ones. Touches only files named
  /// exactly like a backup, and never the one just written. Files dated after it (written while
  /// the clock was wrong) are left alone and do not take a place among the kept ones (D4).
  private static func rotate(in directory: URL, keeping current: String) throws {
    let names = try FileManager.default.contentsOfDirectory(
      atPath: directory.path(percentEncoded: false))
    let backups = names.filter { isBackupFileName($0) && $0 <= current }.sorted(by: >)
    for name in backups.dropFirst(keepCount) where name != current {
      try deleteCoordinated(directory.appending(path: name))
    }
  }

  private static func deleteCoordinated(_ url: URL) throws {
    var coordinationError: NSError?
    var deleteError: (any Error)?
    NSFileCoordinator(filePresenter: nil).coordinate(
      writingItemAt: url, options: .forDeleting, error: &coordinationError
    ) { target in
      do {
        try FileManager.default.removeItem(at: target)
      } catch {
        deleteError = error
      }
    }
    if let coordinationError { throw coordinationError }
    if let deleteError { throw deleteError }
  }

  // MARK: State

  private func localDay(_ date: Date) -> DayKey {
    DayKey.containing(date, calendar: calendar, dayStartHour: 0)
  }

  private func currentState() throws -> BackupState? {
    let all = try context.fetch(FetchDescriptor<BackupState>())
    return all.first { $0.folderBookmark != nil } ?? all.first
  }

  private func insertState() -> BackupState {
    let state = BackupState()
    context.insert(state)
    return state
  }
}

import Foundation
import GainCore
import GainData
import Observation

/// The CLI import flow (F22, 04 Import and export): pick the file, read it, show a preview,
/// back up, import, show what was imported. Every store and file operation is injected, so
/// the flow is tested without files or a real backup folder.
@Observable
@MainActor
final class CLIImportModel {
  /// The operations the flow needs.
  struct Operations {
    /// Reads the database. Runs off the main actor; must not touch the store.
    var read: @Sendable (URL) throws -> CLIDatabase
    /// Counts what an import would write, without writing.
    var preview: @MainActor (CLIDatabase) throws -> CLIImportPreview
    /// Writes a backup before the import (04: "backs up first").
    var backup: @MainActor () -> BackupOutcome
    /// Writes the import and returns what was written.
    var apply: @MainActor (CLIDatabase) throws -> CLIImportPreview
  }

  /// Why no backup was written before the import.
  enum BackupProblem: Equatable {
    case noFolder
    case needsFolderAgain
    case failed
  }

  enum Phase: Equatable {
    /// Explains where the file is and offers the file picker.
    case start
    case reading
    /// The file was read; nothing has been written.
    case preview(CLIImportPreview)
    /// The backup did not happen; the person can import anyway or cancel.
    case backupProblem(BackupProblem, CLIImportPreview)
    case importing
    /// The import is written; the counts are what it wrote.
    case done(CLIImportPreview)
    /// Something went wrong; the message says what, kindly.
    case failed(String)
  }

  private(set) var phase: Phase = .start
  /// Rows the CLI file had that could not be read (bad dates). Said, never hidden.
  private(set) var skippedRows = 0

  private let operations: Operations
  private var database: CLIDatabase?

  init(operations: Operations) {
    self.operations = operations
  }

  /// The preview has nothing new to write: everything is already here (importing twice).
  /// Targets count only when the person can see them (`showsTargets`).
  static func hasNothingNew(_ preview: CLIImportPreview, countingTargets: Bool = true) -> Bool {
    preview.newFoods == 0 && preview.meals == 0 && preview.newLogEntries == 0
      && preview.newWeighIns == 0 && (!countingTargets || preview.targets == nil)
  }

  /// Whether the preview and the done screen show targets: only to an adult (06: no targets
  /// for under-18s), so never while the age is unknown, as in onboarding before it is asked.
  static func showsTargets(profile: Profile?, today: DayKey) -> Bool {
    SettingsSafety.state(profile: profile, today: today).targetsVisible
  }

  // MARK: Steps

  /// The file picker finished.
  func fileChosen(_ result: Result<URL, any Error>) async {
    switch result {
    case .success(let url):
      await read(url)
    case .failure:
      phase = .failed(Self.message(for: CLIImportError.unreadable))
    }
  }

  /// Reads the file off the main actor, then previews it against the store.
  func read(_ url: URL) async {
    phase = .reading
    let read = operations.read
    do {
      let db = try await Task.detached(priority: .userInitiated) { try read(url) }.value
      database = db
      skippedRows = db.skippedRows
      phase = .preview(try operations.preview(db))
    } catch {
      database = nil
      phase = .failed(Self.message(for: error))
    }
  }

  /// "Import": backs up first, then imports, or asks when the backup did not happen.
  /// "Importing…" shows before the backup and the import, which run on the main actor.
  func startImport() async {
    guard case .preview(let preview) = phase, database != nil else { return }
    await show(.importing)
    switch operations.backup() {
    case .written, .notDue:
      // `.written` also covers a backup whose older copies could not be rotated away: the new
      // backup exists, so the import goes ahead, and Settings shows the rotation note from
      // `BackupState.lastError` (K5).
      await apply()
    case .noFolder:
      phase = .backupProblem(.noFolder, preview)
    case .needsFolderAgain:
      phase = .backupProblem(.needsFolderAgain, preview)
    case .failed:
      phase = .backupProblem(.failed, preview)
    }
  }

  /// "Import without a backup", after a backup problem.
  func continueWithoutBackup() async {
    guard case .backupProblem = phase else { return }
    await apply()
  }

  /// Back from a backup problem to the preview, without importing.
  func cancelImport() {
    if case .backupProblem(_, let preview) = phase {
      phase = .preview(preview)
    }
  }

  /// Back to the start, to choose another file.
  func reset() {
    database = nil
    skippedRows = 0
    phase = .start
  }

  private func apply() async {
    guard let database else { return }
    await show(.importing)
    do {
      phase = .done(try operations.apply(database))
    } catch {
      phase = .failed(Self.message(for: error))
    }
  }

  /// Sets the phase and lets SwiftUI draw it before synchronous work on the main actor.
  private func show(_ next: Phase) async {
    guard phase != next else { return }
    phase = next
    await Task.yield()
    // One yield does not always reach a frame; a short pause does, and is not noticeable.
    try? await Task.sleep(for: .milliseconds(50))
  }

  // MARK: Copy

  /// Plain, kind words for each read error (02 §10). Never a file path.
  static func message(for error: any Error) -> String {
    guard let error = error as? CLIImportError else {
      return String(
        localized: "The import couldn't be finished. Nothing was changed. Try again in a moment.",
        comment: "CLI import: an unexpected error.")
    }
    switch error {
    case .unreadable:
      return String(
        localized:
          "MuscleTrack couldn't open that file. If it is in iCloud Drive, wait until it has finished downloading, then choose it again.",
        comment: "CLI import: the file could not be opened.")
    case .notADatabase:
      return String(
        localized:
          "That file isn't a MuscleTrack database, or it is damaged. Choose data.db from the command-line app.",
        comment: "CLI import: not a SQLite database.")
    case .missingTables:
      return String(
        localized:
          "That database isn't from the MuscleTrack command-line app. Choose data.db from the .muscletrack folder.",
        comment: "CLI import: a database without the command-line app's tables.")
    case .unsupportedVersion:
      return String(
        localized:
          "That database comes from a newer version of the command-line app than this app can read yet. Nothing was changed.",
        comment: "CLI import: the database schema is newer than supported.")
    }
  }

  /// What the backup problem means and what the person can do.
  static func message(for problem: BackupProblem) -> String {
    switch problem {
    case .noFolder:
      String(
        localized:
          "There is no backup folder yet, so MuscleTrack can't save a copy of your current data first. You can choose a folder in Settings, or import without a backup.",
        comment: "CLI import: no backup folder is set up.")
    case .needsFolderAgain:
      String(
        localized:
          "The backup folder can't be reached any more, so no backup was made. Choose the folder again in Settings, or import without a backup.",
        comment: "CLI import: the backup folder bookmark is stale.")
    case .failed:
      String(
        localized:
          "The backup couldn't be saved, so no backup was made. You can import without a backup, or cancel and try later.",
        comment: "CLI import: the backup failed.")
    }
  }
}

extension CLIImportModel.Operations {
  /// The real operations against the app's store and a security-scoped file.
  static func live(model: AppModel) -> Self {
    Self(
      read: { url in
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
          if scoped { url.stopAccessingSecurityScopedResource() }
        }
        return try CLIImporter.read(url: url)
      },
      preview: { db in
        try CLIImporter.preview(db, context: model.context)
      },
      backup: {
        BackupService(context: model.context, clock: model.clock, calendar: model.calendar)
          .backup(reason: .beforeImport)
      },
      apply: { db in
        let written = try CLIImporter.apply(
          db, context: model.context, calendar: model.calendar, today: model.today())
        // The importer saves without the cross-process signal; refresh every view.
        model.storeMayHaveChanged()
        return written
      })
  }
}

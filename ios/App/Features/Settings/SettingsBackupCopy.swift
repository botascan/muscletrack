import Foundation
import GainData

/// Backup status in plain, localised words (F25). GainData records English messages with an
/// error domain and code (never a path); the UI maps them to localised copy.
enum SettingsBackupCopy {
  /// What a "Back up now" or automatic backup result means for the person.
  static func message(for outcome: BackupOutcome) -> String {
    switch outcome {
    case .written(let fileName):
      String(
        localized: "Backup saved as \(fileName).",
        comment: "Backup result. The argument is a file name.")
    case .notDue:
      String(localized: "Your backup is up to date.", comment: "Backup result: none was due.")
    case .noFolder:
      String(localized: "Choose a backup folder first.", comment: "Backup result: no folder.")
    case .needsFolderAgain:
      folderUnavailable
    case .failed(let stored):
      plainError(stored)
        ?? String(
          localized: "The backup did not complete. Try again, or choose another folder.",
          comment: "Backup result: an unknown failure.")
    }
  }

  static var folderUnavailable: String {
    String(
      localized: "The backup folder is no longer available. Choose it again.",
      comment: "Backup status: the saved folder cannot be found or opened.")
  }

  /// A stored `BackupState.lastError` in plain words, or nil when there is none.
  static func plainError(_ stored: String?) -> String? {
    guard let stored, !stored.isEmpty else { return nil }
    if stored.hasPrefix("The backup folder is no longer available") {
      return folderUnavailable
    }
    if stored.hasPrefix("The backup could not be created") {
      return String(
        localized: "The backup could not be created. Try again later.",
        comment: "Backup status: exporting the data did not work.")
    }
    if stored.hasPrefix("The backup could not be saved") {
      return String(
        localized:
          "The backup could not be saved in the folder. Check that it still exists and has space.",
        comment: "Backup status: writing the file did not work.")
    }
    if stored.hasPrefix("The backup was saved, but older backups could not be removed") {
      return String(
        localized: "The backup was saved, but older backups could not be removed.",
        comment: "Backup status: rotation did not work.")
    }
    if stored.hasPrefix("The backup was saved, but its status could not be recorded") {
      return String(
        localized: "The backup was saved, but its status could not be recorded.",
        comment: "Backup status: saving the status did not work.")
    }
    return String(
      localized: "The last backup did not complete. Try again, or choose another folder.",
      comment: "Backup status: an unknown failure.")
  }

  /// Whether to ask for the folder again: the last attempt could not open it.
  static func needsFolderAgain(lastError: String?, lastOutcome: BackupOutcome?) -> Bool {
    if lastOutcome == .needsFolderAgain { return true }
    return lastError?.hasPrefix("The backup folder is no longer available") ?? false
  }
}

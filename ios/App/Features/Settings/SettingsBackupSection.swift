import GainCore
import GainData
import GainUI
import SwiftUI

/// Automatic backup (F25): the folder, the plain-JSON warning (06 Privacy), the last backup,
/// the last error in plain words, a prompt to choose a stale folder again, and "Back up now".
/// The folder picker itself is attached by `SettingsScreen`, outside the lazy list.
struct SettingsBackupSection: View {
  @Binding var choosingFolder: Bool
  @Binding var message: String?
  @Environment(AppModel.self) private var model

  var body: some View {
    let _ = model.storeRevision
    let state = service.state()
    let hasFolder = state?.folderBookmark != nil
    let needsAgain = SettingsBackupCopy.needsFolderAgain(
      lastError: state?.lastError, lastOutcome: model.lastBackupOutcome)

    Section {
      LabeledContent {
        Text(folderName(state))
          .foregroundStyle(Color.primary)
      } label: {
        Text("Folder")
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("settings-backup-folder")

      if needsAgain {
        SettingsNote(
          text: SettingsBackupCopy.folderUnavailable, systemImage: "folder.badge.questionmark"
        )
        .accessibilityIdentifier("settings-backup-stale")
      }

      Button {
        choosingFolder = true
      } label: {
        chooseTitle(needsAgain: needsAgain, hasFolder: hasFolder)
          .frame(minHeight: 44)
      }
      .accessibilityIdentifier("settings-backup-choose")

      LabeledContent {
        Text(lastBackupText(state))
          .foregroundStyle(Color.primary)
      } label: {
        Text("Last backup")
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("settings-backup-last")

      if !needsAgain, let error = SettingsBackupCopy.plainError(state?.lastError) {
        SettingsNote(text: error, systemImage: "exclamationmark.circle")
          .accessibilityIdentifier("settings-backup-error")
      }

      // Shown only with a folder: a disabled row's grey label fails the contrast audit, and
      // "Choose a folder" above is the action that applies until then.
      if hasFolder {
        Button {
          backUpNow()
        } label: {
          Text("Back up now")
            .frame(minHeight: 44)
        }
        .accessibilityIdentifier("settings-backup-now")
      }

      if let message {
        SettingsNote(text: message)
          .accessibilityIdentifier("settings-backup-message")
      }
    } header: {
      Text("Backup")
        .foregroundStyle(Color.primary)
    } footer: {
      Text(
        "Backups are plain JSON files. Anyone with access to the folder you choose can read them. MuscleTrack backs up weekly and before target changes and imports, and keeps the newest 8."
      )
      .foregroundStyle(Color.primary)
    }
  }

  private var service: BackupService {
    BackupService(context: model.context, clock: model.clock, calendar: model.calendar)
  }

  private func chooseTitle(needsAgain: Bool, hasFolder: Bool) -> Text {
    if needsAgain {
      Text("Choose the folder again")
    } else if hasFolder {
      Text("Choose another folder")
    } else {
      Text("Choose a folder")
    }
  }

  private func folderName(_ state: BackupState?) -> String {
    guard state?.folderBookmark != nil else {
      return String(localized: "Not chosen", comment: "Backup folder: none chosen yet.")
    }
    let name = state?.folderDisplayName ?? ""
    return name.isEmpty
      ? String(localized: "Chosen", comment: "Backup folder chosen, name unknown.") : name
  }

  private func lastBackupText(_ state: BackupState?) -> String {
    guard let date = state?.lastBackupAt else {
      return String(localized: "None yet", comment: "Last backup: never.")
    }
    return date.formatted(date: .abbreviated, time: .shortened)
  }

  private func backUpNow() {
    let outcome = service.backup(reason: .manual)
    message = SettingsBackupCopy.message(for: outcome)
    model.storeMayHaveChanged()
  }
}

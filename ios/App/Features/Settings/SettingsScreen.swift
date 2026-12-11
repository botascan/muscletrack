import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Settings (03 Settings, phase 2 scope), opened from the avatar button on Today. The shell
/// presents it in a sheet with its own navigation stack and a Close button.
///
/// Notifications, quiet hours, Apple Health and barcode settings arrive with their phases and
/// are left out rather than shown as rows that do nothing.
struct SettingsScreen: View {
  @Environment(AppModel.self) private var model
  @Query(sort: \Profile.createdAt) private var profiles: [Profile]
  @State private var choosingFolder = false
  @State private var backupMessage: String?
  @State private var errorMessage: String?
  @State private var showsExport = false
  @State private var deleteFailure: SettingsDataEraseError?

  var body: some View {
    List {
      if let profile = profiles.first {
        let safety = SettingsSafety.state(profile: profile, today: model.today())
        youSection(profile, safety: safety)
        rhythmSection(profile)
        coachingSection(profile, safety: safety)
        SettingsBackupSection(choosingFolder: $choosingFolder, message: $backupMessage)
        SettingsDataSection(showsExport: $showsExport, deleteFailure: $deleteFailure)
        aboutSection
        #if DEBUG
          Section {
            NavigationLink {
              DebugMenu()
            } label: {
              Label("Developer", systemImage: "hammer")
            }
            .accessibilityIdentifier("settings-developer")
          }
        #endif
      }
    }
    .navigationTitle("Settings")
    .navigationDestination(isPresented: $showsExport) {
      DataTransferView()
    }
    .alert(
      deleteFailure.map(Self.deleteFailureTitle) ?? "",
      isPresented: Binding(get: { deleteFailure != nil }, set: { if !$0 { deleteFailure = nil } }),
      presenting: deleteFailure
    ) { _ in
      Button("OK", role: .cancel) {}
    } message: { failure in
      Text(Self.deleteFailureMessage(failure))
    }
    .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
      chooseFolder(result)
    }
    .alert(
      "The change could not be saved",
      isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(errorMessage ?? "")
    }
  }

  // MARK: Sections

  private func youSection(_ profile: Profile, safety: SafetyState) -> some View {
    Section {
      NavigationLink {
        SettingsProfileView()
      } label: {
        Label("Profile and units", systemImage: "person")
      }
      .accessibilityIdentifier("settings-profile")
      if safety.targetsVisible {
        NavigationLink {
          SettingsTargetsView()
        } label: {
          IconText(systemImage: "target") { Text("Targets and band") }
        }
        .accessibilityIdentifier("settings-targets")
      } else {
        SettingsNote(text: SettingsCopy.targetsWaitForAdult, systemImage: "info.circle")
          .accessibilityIdentifier("settings-targets-wait")
      }
    } header: {
      Text("You")
        .foregroundStyle(Color.primary)
    }
  }

  private func rhythmSection(_ profile: Profile) -> some View {
    Section {
      Stepper(
        value: profileBinding(profile, \.rhythmGoal), in: 3...7, step: 1
      ) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Weekly rhythm goal")
          Text("\(profile.rhythmGoal) days a week")
            .font(.subheadline)
            .accessibilityHidden(true)
        }
      }
      .accessibilityValue(Text("\(profile.rhythmGoal) days a week"))
      .accessibilityIdentifier("settings-rhythm-goal")

      Picker(selection: profileBinding(profile, \.checkInWeekday)) {
        ForEach(Self.weekdayOrder(), id: \.self) { weekday in
          Text(Self.weekdayName(weekday)).tag(weekday)
        }
      } label: {
        Text("Check-in day")
      }
      .accessibilityIdentifier("settings-check-in-day")

      Picker(selection: profileBinding(profile, \.dayStartHour)) {
        ForEach(DayKey.dayStartHourRange, id: \.self) { hour in
          Text(Self.dayStartName(hour)).tag(hour)
        }
      } label: {
        VStack(alignment: .leading, spacing: 2) {
          Text("Day starts at")
          Text("For late eaters: food logged before this time counts for the day before.")
            .font(.subheadline)
        }
      }
      .accessibilityIdentifier("settings-day-start")

      Toggle(isOn: profileBinding(profile, \.cycleMode)) {
        VStack(alignment: .leading, spacing: 2) {
          Text("My weight swings with a monthly cycle")
          Text("The coach waits for a longer trend. No cycle data is read or stored.")
            .font(.subheadline)
        }
      }
      .tint(GainColor.accentFuel)
      .accessibilityIdentifier("settings-cycle-mode")

      NavigationLink {
        SettingsExclusionsView()
      } label: {
        Text("Never suggest")
      }
      .accessibilityIdentifier("settings-exclusions")
    } header: {
      Text("Rhythm and days")
        .foregroundStyle(Color.primary)
    } footer: {
      Text("Rhythm counts days you log completely. The other days are rest days by design.")
        .foregroundStyle(Color.primary)
    }
  }

  private func coachingSection(_ profile: Profile, safety: SafetyState) -> some View {
    Section {
      Toggle(isOn: profileBinding(profile, \.numbersLight)) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Numbers-light mode")
          Text("Shows meals and gauges without calorie figures.")
            .font(.subheadline)
        }
      }
      .tint(GainColor.accentFuel)
      .accessibilityIdentifier("settings-numbers-light")

      Toggle(isOn: profileBinding(profile, \.hideLockScreenNumbers)) {
        Text("Hide numbers on Lock Screen")
      }
      .tint(GainColor.accentFuel)
      .accessibilityIdentifier("settings-hide-lock-screen")

      if safety.coachVisible {
        Toggle(isOn: profileBinding(profile, \.coachingPaused)) {
          VStack(alignment: .leading, spacing: 2) {
            Text("Pause coaching")
            Text("Silences every coach prompt. Logging keeps working.")
              .font(.subheadline)
          }
        }
        .tint(GainColor.accentFuel)
        .accessibilityIdentifier("settings-pause-coaching")
      }

      NavigationLink {
        SettingsWellbeingView()
      } label: {
        Text("Eating and health questions")
      }
      .accessibilityIdentifier("settings-wellbeing")
    } header: {
      Text("Coaching and display")
        .foregroundStyle(Color.primary)
    }
  }

  private var aboutSection: some View {
    Section {
      NavigationLink {
        SettingsAboutView()
      } label: {
        IconText(systemImage: "info.circle") { Text("About, safety and not medical advice") }
      }
      .accessibilityIdentifier("settings-about")

      NavigationLink {
        MethodScreen()
      } label: {
        IconText(systemImage: "function") { Text("How the numbers work") }
      }
      .accessibilityIdentifier("settings-method")
    } header: {
      // No fixedSize, as for the other headers: with it the audit reported the header clipped.
      Text("About")
        .foregroundStyle(Color.primary)
    }
  }

  // MARK: Helpers

  static func deleteFailureTitle(_ failure: SettingsDataEraseError) -> String {
    switch failure {
    case .nothingRemoved:
      String(
        localized: "Your data could not be deleted", comment: "Delete all data failed: title.")
    case .partlyRemoved:
      String(
        localized: "Some data could not be deleted",
        comment: "Delete all data stopped partway: title.")
    }
  }

  static func deleteFailureMessage(_ failure: SettingsDataEraseError) -> String {
    switch failure {
    case .nothingRemoved:
      String(
        localized: "Nothing was removed. Please try again.",
        comment: "Delete all data failed before anything was removed.")
    case .partlyRemoved:
      String(
        localized: "Some data was removed. Try again to remove the rest.",
        comment: "Delete all data stopped partway.")
    }
  }

  /// A binding to a profile field that saves each change.
  private func profileBinding<Value>(
    _ profile: Profile, _ keyPath: ReferenceWritableKeyPath<Profile, Value>
  ) -> Binding<Value> {
    Binding(
      get: { profile[keyPath: keyPath] },
      set: { newValue in
        do {
          try SettingsProfileWriter(context: model.context).update {
            $0[keyPath: keyPath] = newValue
          }
        } catch {
          errorMessage = String(
            localized: "Please try again.", comment: "Settings save failure message.")
        }
      })
  }

  private func chooseFolder(_ result: Result<URL, any Error>) {
    guard case .success(let url) = result else { return }
    let service = BackupService(
      context: model.context, clock: model.clock, calendar: model.calendar)
    do {
      try service.setFolder(url)
      backupMessage = String(
        localized: "Backup folder saved.", comment: "Shown after choosing a backup folder.")
    } catch {
      backupMessage = String(
        localized: "That folder could not be used. Try another one.",
        comment: "Shown when a chosen backup folder cannot be bookmarked.")
    }
    model.storeMayHaveChanged()
  }

  /// Weekdays starting from the calendar's first weekday (1 = Sunday).
  static func weekdayOrder(calendar: Calendar = .autoupdatingCurrent) -> [Int] {
    (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
  }

  static func weekdayName(_ weekday: Int, calendar: Calendar = .autoupdatingCurrent) -> String {
    let symbols = calendar.standaloneWeekdaySymbols
    guard (1...symbols.count).contains(weekday) else { return "" }
    return symbols[weekday - 1]
  }

  /// "Midnight", or a time such as "02:00" in the person's format.
  static func dayStartName(_ hour: Int, calendar: Calendar = .autoupdatingCurrent) -> String {
    guard hour > 0,
      let date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: hour))
    else {
      return String(localized: "Midnight", comment: "Day start option: 00:00.")
    }
    return date.formatted(.dateTime.hour().minute())
  }
}

/// Export and import, and "Delete all data" with export offered first (06 Privacy).
private struct SettingsDataSection: View {
  @Binding var showsExport: Bool
  @Binding var deleteFailure: SettingsDataEraseError?
  @Environment(AppModel.self) private var model
  @State private var confirmsDelete = false

  var body: some View {
    Section {
      NavigationLink {
        DataTransferView()
      } label: {
        Label("Export and import", systemImage: "square.and.arrow.up.on.square")
      }
      .accessibilityIdentifier("settings-data-transfer")

      // Primary text and a red icon: the system red label measured under 4.5 : 1. The
      // confirmation dialog keeps the destructive role.
      Button {
        confirmsDelete = true
      } label: {
        Label {
          Text("Delete all data")
            .foregroundStyle(Color.primary)
        } icon: {
          Image(systemName: "trash")
            .foregroundStyle(.red)
        }
        .frame(minHeight: 44)
      }
      .accessibilityIdentifier("settings-delete-all")
      .confirmationDialog(
        "Delete all data?", isPresented: $confirmsDelete, titleVisibility: .visible
      ) {
        Button("Export first") {
          showsExport = true
        }
        .accessibilityIdentifier("settings-delete-export-first")
        Button("Delete all data", role: .destructive, action: erase)
          .accessibilityIdentifier("settings-delete-confirm")
        Button("Cancel", role: .cancel) {}
      } message: {
        Text(deleteMessage)
      }
    } header: {
      Text("Data")
        .foregroundStyle(Color.primary)
    }
  }

  /// Names the backup folder, whose files are not deleted (06).
  private var deleteMessage: String {
    let folder = BackupService(context: model.context).state()?.folderDisplayName
    if let folder, !folder.isEmpty {
      return String(
        localized:
          "This removes every food, meal, log entry, weigh-in, target and setting from this iPhone. It can't be undone. Backup files in “\(folder)” are not deleted.",
        comment: "Delete all data confirmation. The argument is the backup folder's name.")
    }
    return String(
      localized:
        "This removes every food, meal, log entry, weigh-in, target and setting from this iPhone. It can't be undone. Backup files you saved elsewhere are not deleted.",
      comment: "Delete all data confirmation, no backup folder chosen.")
  }

  private func erase() {
    do {
      try SettingsDataEraser.eraseEverything(model.context)
      model.viewedDay = nil
      model.storeMayHaveChanged()
    } catch {
      let failure = error as? SettingsDataEraseError ?? .nothingRemoved
      if failure == .partlyRemoved {
        model.viewedDay = nil
        model.storeMayHaveChanged()
      }
      deleteFailure = failure
    }
  }
}

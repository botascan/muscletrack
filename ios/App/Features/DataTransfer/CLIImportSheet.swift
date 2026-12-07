import GainCore
import GainData
import GainUI
import SwiftUI
import UniformTypeIdentifiers

/// Import the command-line app's database (F22): where to find it, pick it in Files, preview,
/// back up, import, and show what was imported. Used by onboarding's "Import from the CLI",
/// by Settings and by `DataTransferView`. It owns its navigation stack.
///
/// `onFinished` is called once after an import was written, when the person closes the sheet.
struct CLIImportSheet: View {
  let onFinished: () -> Void

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  @State private var flow: CLIImportModel?
  @State private var picking = false
  @State private var finished = false

  var body: some View {
    NavigationStack {
      Form {
        if let flow {
          content(flow)
        }
      }
      .navigationTitle("Import from the CLI")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if isDone {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done", action: finish)
              .accessibilityIdentifier("cli-import-done")
          }
        } else {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", role: .cancel) { dismiss() }
              .accessibilityIdentifier("cli-import-cancel")
          }
        }
      }
      .fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { result in
        Task { await flow?.fileChosen(result) }
      }
      .interactiveDismissDisabled(isBusy)
      .onAppear {
        if flow == nil { flow = CLIImportModel(operations: .live(model: model)) }
      }
      .onDisappear {
        if isDone && !finished {
          finished = true
          onFinished()
        }
      }
    }
  }

  private var isDone: Bool {
    if case .done = flow?.phase { return true }
    return false
  }

  private var isBusy: Bool {
    switch flow?.phase {
    case .reading, .importing: true
    default: false
    }
  }

  private var numbersLight: Bool {
    ProfileRepository(context: model.context).current()?.numbersLight ?? false
  }

  /// Targets are shown to adults only, never while the age is unknown (06).
  private var showsTargets: Bool {
    CLIImportModel.showsTargets(
      profile: ProfileRepository(context: model.context).current(), today: model.today())
  }

  // MARK: Phases

  @ViewBuilder
  private func content(_ flow: CLIImportModel) -> some View {
    switch flow.phase {
    case .start:
      startSections
    case .reading:
      progressRow(Text("Reading the file…"))
    case .preview(let preview):
      previewSections(preview, flow: flow)
    case .backupProblem(let problem, _):
      Section {
        Label {
          Text(verbatim: CLIImportModel.message(for: problem))
        } icon: {
          Image(systemName: "externaldrive.badge.questionmark")
        }
        .accessibilityIdentifier("cli-import-backup-problem")
        Button("Import without a backup") { Task { await flow.continueWithoutBackup() } }
          .accessibilityIdentifier("cli-import-without-backup")
        Button("Cancel", role: .cancel) { flow.cancelImport() }
          .accessibilityIdentifier("cli-import-cancel-import")
      } header: {
        Group {
          Text("No backup made")
        }
        .foregroundStyle(SubtleText.color)
      }
    case .importing:
      progressRow(Text("Importing…"))
    case .done(let written):
      doneSections(written)
    case .failed(let message):
      Section {
        Label {
          Text(verbatim: message)
        } icon: {
          Image(systemName: "doc.badge.ellipsis")
        }
        .accessibilityIdentifier("cli-import-error")
        Button("Choose a file") {
          flow.reset()
          picking = true
        }
        .accessibilityIdentifier("cli-import-choose-again")
      }
    }
  }

  @ViewBuilder
  private var startSections: some View {
    Section {
      Text(
        "On your Mac, the command-line app keeps everything in one file: data.db in the hidden folder ~/.muscletrack."
      )
      .accessibilityIdentifier("cli-import-explanation")
      IconText(systemImage: "1.circle") {
        Text("In Finder, choose Go, then Go to Folder, and enter ~/.muscletrack.")
      }
      IconText(systemImage: "2.circle") {
        Text("Copy data.db to iCloud Drive, or AirDrop it to this iPhone.")
      }
      IconText(systemImage: "3.circle") {
        Text("Choose it here.")
      }
    } header: {
      Group {
        Text("Where the file is")
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        Text(
          "MuscleTrack only reads the file, so the command-line app keeps working. Importing the same file again adds nothing twice."
        )
      }
      .foregroundStyle(SubtleText.color)
    }
    Section {
      Button {
        picking = true
      } label: {
        Label("Choose data.db", systemImage: "folder")
      }
      .accessibilityIdentifier("cli-import-choose")
    }
  }

  private func progressRow(_ text: Text) -> some View {
    Section {
      HStack(spacing: 12) {
        ProgressView()
        text
      }
      .frame(minHeight: 44)
      .accessibilityElement(children: .combine)
    }
  }

  @ViewBuilder
  private func previewSections(_ preview: CLIImportPreview, flow: CLIImportModel) -> some View {
    Section {
      countRow(Text("Foods"), total: preview.foods, new: preview.newFoods)
      LabeledContent {
        Text("\(preview.meals) new")
      } label: {
        Text("Meals")
      }
      countRow(Text("Log entries"), total: preview.logEntries, new: preview.newLogEntries)
      countRow(Text("Weigh-ins"), total: preview.weighIns, new: preview.newWeighIns)
      if let range = dateRange(preview) {
        LabeledContent {
          Text(verbatim: range)
        } label: {
          Text("Dates")
        }
      }
      if showsTargets {
        LabeledContent {
          if let targets = preview.targets {
            Text(
              verbatim: ProgressCopy.targetValues(
                targets, numbersLight: numbersLight, locale: locale)
            )
          } else {
            Text("Already imported")
          }
        } label: {
          Text("Targets")
        }
        .accessibilityIdentifier("cli-import-targets")
      }
      if flow.skippedRows > 0 {
        Text(
          "Rows left out because their date couldn't be read: \(flow.skippedRows)."
        )
        .font(.subheadline)
      }
    } header: {
      Group {
        Text("In this file")
      }
      .foregroundStyle(SubtleText.color)
    }
    .accessibilityIdentifier("cli-import-preview")

    if CLIImportModel.hasNothingNew(preview, countingTargets: showsTargets) {
      Section {
        Text(
          "Everything in this file is already in MuscleTrack, so there is nothing new to import."
        )
        .accessibilityIdentifier("cli-import-nothing-new")
        Button("Choose another file") {
          flow.reset()
          picking = true
        }
      }
    } else {
      Section {
        Button {
          Task { await flow.startImport() }
        } label: {
          Label("Import", systemImage: "square.and.arrow.down")
        }
        .accessibilityIdentifier("cli-import-import")
        Button("Choose another file") {
          flow.reset()
          picking = true
        }
      } footer: {
        Group {
          Text(
            "MuscleTrack saves a backup of your current data first. Foods you already have are kept as they are."
          )
        }
        .foregroundStyle(SubtleText.color)
      }
    }
  }

  private func addedRow(_ label: Text, _ count: Int) -> some View {
    LabeledContent {
      Text("\(count) added")
    } label: {
      label
    }
  }

  private func countRow(_ label: Text, total: Int, new: Int) -> some View {
    LabeledContent {
      Text("\(total) in the file, \(new) new")
    } label: {
      label
    }
  }

  @ViewBuilder
  private func doneSections(_ written: CLIImportPreview) -> some View {
    Section {
      Label {
        Text("The import is done.")
      } icon: {
        Image(systemName: "checkmark.circle")
          .foregroundStyle(GainColor.accentFuel)
      }
      .accessibilityIdentifier("cli-import-result")
      addedRow(Text("Foods"), written.newFoods)
      addedRow(Text("Meals"), written.meals)
      addedRow(Text("Log entries"), written.newLogEntries)
      addedRow(Text("Weigh-ins"), written.newWeighIns)
      if written.targets != nil, showsTargets {
        Text("Your targets from the command-line app now apply from your first imported day.")
      }
    } header: {
      Group {
        Text("Imported")
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        Text("Your history is in Today and Progress now.")
      }
      .foregroundStyle(SubtleText.color)
    }
    Section {
      Button("Done", action: finish)
    }
  }

  private func dateRange(_ preview: CLIImportPreview) -> String? {
    guard let first = preview.firstDay, let last = preview.lastDay else { return nil }
    let calendar = model.calendar
    let style = Date.IntervalFormatStyle(
      date: .abbreviated, time: .omitted, locale: locale, calendar: calendar,
      timeZone: calendar.timeZone)
    return (first.noon(calendar: calendar)..<last.noon(calendar: calendar)).formatted(style)
  }

  private func finish() {
    if !finished {
      finished = true
      onFinished()
    }
    dismiss()
  }
}

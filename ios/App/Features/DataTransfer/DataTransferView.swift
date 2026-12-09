import GainCore
import GainData
import SwiftUI

/// Export (JSON, CSV) and import from the command-line app (F12, F22). Shown from the Food tab
/// and from Settings; the presenter owns the navigation stack.
///
/// Exports are plain files, and the screen says so before sharing (06 Privacy). Each file is
/// built from the store only when the person shares it, and written to a temporary file then
/// (`ExportShare`); opening the screen or changing the store builds nothing.
struct DataTransferView: View {
  @Environment(AppModel.self) private var model
  @State private var status = ExportStatus()
  @State private var importing = false

  var body: some View {
    let day = model.today()
    List {
      Section {
        shareRow(
          share(.json, day: day), title: Text("Everything (JSON)"),
          detail: Text("Foods, meals, recipes, log, weigh-ins, targets and settings"),
          systemImage: "doc.text", identifier: "export-json")
        shareRow(
          share(.logCSV, day: day), title: Text("Food log (CSV)"),
          detail: Text("Every log entry, for a spreadsheet"),
          systemImage: "tablecells", identifier: "export-log-csv")
        shareRow(
          share(.weightsCSV, day: day), title: Text("Weigh-ins (CSV)"),
          detail: Text("Every weigh-in, for a spreadsheet"),
          systemImage: "tablecells", identifier: "export-weights-csv")
        if status.problem {
          Text("The export couldn't be prepared just now. Try again in a moment.")
            .accessibilityIdentifier("export-problem")
        }
      } header: {
        Group {
          Text("Export")
        }
        .foregroundStyle(SubtleText.color)
      } footer: {
        Group {
          Text(
            "Exports are plain files. Anyone who can open a file can read your log, weigh-ins and targets, so share them only with people and places you trust."
          )
          .accessibilityIdentifier("export-privacy-note")
        }
        .foregroundStyle(SubtleText.color)
      }

      Section {
        Button {
          importing = true
        } label: {
          IconText(systemImage: "square.and.arrow.down") {
            Text("Import from the command-line app")
          }
        }
        .accessibilityIdentifier("import-cli")
      } header: {
        Group {
          Text("Import")
        }
        .foregroundStyle(SubtleText.color)
      } footer: {
        Group {
          Text("Brings in foods, meals, your log, weigh-ins and targets from data.db.")
        }
        .foregroundStyle(SubtleText.color)
      }
    }
    .navigationTitle("Export and import")
    .onAppear {
      // Shared files from an earlier visit are not needed any more.
      ExportFile.removeOldFiles()
      status.problem = false
    }
    .sheet(isPresented: $importing) {
      CLIImportSheet {}
    }
  }

  private func shareRow(
    _ file: ExportShare, title: Text, detail: Text, systemImage: String, identifier: String
  ) -> some View {
    ShareLink(
      item: file,
      preview: SharePreview(Text(verbatim: file.fileName), image: Image(systemName: systemImage))
    ) {
      IconText(systemImage: systemImage) {
        VStack(alignment: .leading, spacing: 2) {
          title
          detail
            .font(.subheadline)
            .foregroundStyle(SubtleText.color)
        }
      }
    }
    .accessibilityIdentifier(identifier)
  }

  /// The export of `kind`, built from the store when the share sheet asks for it.
  private func share(_ kind: ExportKind, day: DayKey) -> ExportShare {
    let model = model
    let status = status
    return ExportShare(kind: kind, fileName: kind.fileName(on: day)) {
      do {
        let data = try ExportBundle.data(
          kind, context: model.context, exportedAt: model.clock.now())
        status.problem = false
        return data
      } catch {
        status.problem = true
        throw error
      }
    }
  }
}

/// Whether the last export could not be built, so the screen can say so.
@Observable
final class ExportStatus {
  var problem = false
}

#Preview("Export and import") {
  DataTransferPreview()
}

private struct DataTransferPreview: View {
  @State private var model = try! AppModel(
    launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))

  var body: some View {
    NavigationStack {
      DataTransferView()
    }
    .environment(model)
  }
}

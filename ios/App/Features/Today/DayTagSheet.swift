import GainCore
import GainData
import SwiftUI

/// Day tags (F26, 02 §3.4): sick, travelling, unusual training, routine change. Private
/// context, never judged. Each switch writes straight away through `model.logService`.
struct DayTagSheet: View {
  let day: DayKey

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var problem = false

  var body: some View {
    let tags = currentTags
    NavigationStack {
      Form {
        Section {
          ForEach(DayTagKind.allCases, id: \.self) { kind in
            Toggle(isOn: binding(kind, tags: tags)) {
              Label {
                VStack(alignment: .leading, spacing: 2) {
                  Text(kind.title)
                  Text(kind.explanation)
                    .font(.footnote)
                    .foregroundStyle(TodayColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
              } icon: {
                Image(systemName: kind.symbolName)
              }
            }
            .accessibilityIdentifier("tag-toggle-\(kind.rawValue)")
          }
        } header: {
          Group {
            Text(DayTitle.long(day, calendar: model.calendar))
          }
          .foregroundStyle(TodayColor.secondaryText)
        } footer: {
          Group {
            Text(
              "Tags stay on this phone. They explain the scale and the week; nothing is judged.",
              comment: "Footer of the day tag sheet (02 §3.4: private context, never judged).")
          }
          .foregroundStyle(TodayColor.secondaryText)
        }
      }
      .navigationTitle(Text("Tag day", comment: "Title of the day tag sheet."))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
            .accessibilityIdentifier("close-tags")
        }
      }
      .writeProblemAlert($problem)
    }
    .presentationDetents([.medium, .large])
  }

  private var currentTags: Set<DayTagKind> {
    _ = model.storeRevision
    return JournalRepository(context: model.context).tags(on: day)
  }

  private func binding(_ kind: DayTagKind, tags: Set<DayTagKind>) -> Binding<Bool> {
    Binding(
      get: { tags.contains(kind) },
      set: { enabled in
        do {
          try model.logService.setTag(kind, on: day, enabled: enabled)
        } catch {
          problem = true
        }
      })
  }
}

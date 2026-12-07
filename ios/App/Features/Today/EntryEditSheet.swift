import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Changes a logged entry (F05): the quantity of a food entry, or the name and figures of a
/// quick add (F24). The entry's stored snapshot is scaled, never re-read from the food.
struct EntryEditSheet: View {
  let entryID: UUID

  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts
  @Environment(\.dismiss) private var dismiss
  @State private var original: EntryItem?
  @State private var quantityText = ""
  @State private var selection: TextSelection?
  @State private var draft = QuickAddDraft()
  @State private var problem = false
  @FocusState private var quantityFocused: Bool
  @FocusState private var estimateFocus: QuickAddField?

  var body: some View {
    NavigationStack {
      Form {
        if let original {
          if original.isEstimate {
            estimateSection
          } else {
            quantitySection(original)
          }
          Section {
            Button(role: .destructive) {
              delete(original)
            } label: {
              Label {
                Text("Delete entry", comment: "Deletes a logged entry. Undo is offered.")
              } icon: {
                Image(systemName: "trash")
              }
              .frame(minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("entry-delete")
          }
        }
      }
      .navigationTitle(original?.displayName ?? "")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .cancel) {
            dismiss()
          } label: {
            Text("Cancel", comment: "Closes a sheet without saving.")
          }
          .accessibilityIdentifier("entry-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button {
            save()
          } label: {
            Text("Save", comment: "Saves a changed log entry.")
              .foregroundStyle(GainColor.onAccentFuel)
          }
          .buttonStyle(.glassProminent)
          .disabled(!canSave)
          .accessibilityIdentifier("entry-save")
        }
      }
      .writeProblemAlert($problem)
    }
    .task {
      guard original == nil else { return }
      load()
    }
  }

  // MARK: Sections

  private func quantitySection(_ entry: EntryItem) -> some View {
    Section {
      FieldRow(
        label: Text("Amount", comment: "Label of the quantity field when logging a food."),
        unit: unitLabel(entry)
      ) {
        TextField(text: $quantityText, selection: $selection) {
          Text("Amount", comment: "Label of the quantity field when logging a food.")
        }
        .keyboardType(.decimalPad)
        .multilineTextAlignment(.trailing)
        .font(.gainNumber(.title3))
        .focused($quantityFocused)
        .accessibilityIdentifier("entry-quantity-field")
        .accessibilityLabel(QuantityFieldLabel.text(unit: unitLabel(entry)))
      }
    } footer: {
      Group {
        if let macros = LivePreview.scaled(
          snapshot: entry.macros, from: entry.quantity, to: QuantityText.positive(quantityText))
        {
          Text(previewString(macros))
            .font(.gainNumber(.subheadline))
        } else {
          Text(
            "Type an amount above zero.",
            comment: "Shown under the quantity field when the amount cannot be logged.")
        }
      }
      .foregroundStyle(TodayColor.secondaryText)
    }
  }

  private var estimateSection: some View {
    Section {
      QuickAddFields(draft: $draft, focus: $estimateFocus, identifierPrefix: "estimate")
    } footer: {
      Group {
        Text(
          "An estimate. Protein, carbs and fat are optional.",
          comment: "Footer when editing a quick add.")
      }
      .foregroundStyle(TodayColor.secondaryText)
    }
  }

  private func unitLabel(_ entry: EntryItem) -> String {
    entry.unitName == "g"
      ? String(localized: "g", comment: "Unit label next to a quantity in grams.")
      : entry.unitName
  }

  private func previewString(_ macros: Macros) -> String {
    let protein = GainFormat.grams(macros.protein)
    if numbersLight {
      return String(
        localized: "\(protein) protein", comment: "Protein amount, like 40 g protein.")
    }
    let kcal = GainFormat.kcal(macros.kcal)
    return String(
      localized: "\(kcal) · \(protein) protein",
      comment: "Energy and protein of a meal or food, like 812 kcal · 40 g protein.")
  }

  private var numbersLight: Bool {
    ProfileRepository(context: model.context).current()?.numbersLight ?? false
  }

  // MARK: Actions

  private var canSave: Bool {
    guard let original else { return false }
    if original.isEstimate { return draft.macros() != nil }
    return QuantityText.positive(quantityText) != nil
  }

  private func load() {
    var descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate { $0.uuid == entryID })
    descriptor.fetchLimit = 1
    guard let entry = try? model.context.fetch(descriptor).first else { return }
    let item = EntryItem(entry)
    original = item
    if item.isEstimate {
      let name = item.foodName == LogService.quickAddDefaultName ? "" : item.foodName
      draft = QuickAddDraft(name: name, macros: item.macros)
      estimateFocus = .kcal
    } else {
      quantityText = QuantityText.editing(item.quantity)
      selection = TextSelection(range: quantityText.startIndex..<quantityText.endIndex)
      quantityFocused = true
    }
  }

  private func save() {
    guard let original else { return }
    let service = model.logService
    let model = model
    do {
      if original.isEstimate {
        guard let macros = draft.macros() else { return }
        try service.updateEstimate(entryID: entryID, name: draft.trimmedName, macros: macros)
        toasts.showUndo(
          changedMessage(draft.trimmedName.isEmpty ? original.displayName : draft.trimmedName)
        ) {
          LogActions.attempt {
            try model.logService.updateEstimate(
              entryID: original.id, name: original.foodName, macros: original.macros)
          }
        }
      } else {
        guard let quantity = QuantityText.positive(quantityText) else { return }
        guard quantity != original.quantity else {
          dismiss()
          return
        }
        try service.updateQuantity(entryID: entryID, to: quantity)
        toasts.showUndo(changedMessage(original.displayName)) {
          LogActions.attempt {
            try model.logService.updateQuantity(entryID: original.id, to: original.quantity)
          }
        }
      }
      dismiss()
    } catch {
      problem = true
    }
  }

  private func changedMessage(_ name: String) -> String {
    String(
      localized: "\(name) changed",
      comment: "Undo toast after changing a logged entry. Argument: the entry's name.")
  }

  private func delete(_ entry: EntryItem) {
    do {
      try LogActions(model: model, toasts: toasts).delete([entry.id], name: entry.displayName)
      dismiss()
    } catch {
      problem = true
    }
  }
}

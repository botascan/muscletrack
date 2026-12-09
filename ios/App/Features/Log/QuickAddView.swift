import GainCore
import GainUI
import SwiftUI

/// Quick add (F24): calories and optional macros without a food, saved as an estimate.
/// "Restaurant, about 900 kcal, 40 g protein". Two taps from the Log sheet: "Quick add",
/// then "Log" once the calories are typed.
struct QuickAddView: View {
  /// Called after the entry was written.
  let onLogged: () -> Void

  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts
  @State private var draft = QuickAddDraft()
  @State private var problem = false
  /// One entry per screen: a second tap on Log finds it and writes nothing (04).
  @State private var entryID = UUID()
  @FocusState private var focus: QuickAddField?

  var body: some View {
    Form {
      Section {
        QuickAddFields(draft: $draft, focus: $focus, identifierPrefix: "quick-add")
      } footer: {
        Group {
          Text(
            "Saved as an estimate. Protein, carbs and fat are optional.",
            comment: "Footer of the quick add form.")
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
    }
    .navigationTitle(Text("Quick add", comment: "Title of the quick add form."))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        Button {
          log()
        } label: {
          Text("Log", comment: "Logs the quick add.")
            .foregroundStyle(GainColor.onAccentFuel)
        }
        .buttonStyle(.glassProminent)
        .disabled(draft.macros() == nil)
        .accessibilityIdentifier("quick-add-log")
      }
    }
    .writeProblemAlert($problem)
    .onAppear {
      focus = .kcal
    }
  }

  private func log() {
    guard let macros = draft.macros() else { return }
    do {
      try LogActions(model: model, toasts: toasts).quickAdd(
        draft, macros: macros, entryID: entryID)
      onLogged()
    } catch {
      problem = true
    }
  }
}

/// The fields of a quick add, shared by the form and by editing a logged estimate.
enum QuickAddField: Hashable {
  case name, kcal, protein, carbs, fat
}

struct QuickAddFields: View {
  @Binding var draft: QuickAddDraft
  var focus: FocusState<QuickAddField?>.Binding
  /// "quick-add" or "estimate": identifiers are `<prefix>-kcal` and so on.
  let identifierPrefix: String

  var body: some View {
    TextField(text: $draft.name, axis: .vertical) {
      Text("Name (optional)", comment: "Quick add field: what was eaten, such as Restaurant.")
    }
    .textInputAutocapitalization(.sentences)
    .focused(focus, equals: .name)
    .accessibilityIdentifier("\(identifierPrefix)-name")
    numberField(
      $draft.kcal, unit: String(localized: "kcal", comment: "Unit next to the calories field."),
      label: String(localized: "Calories", comment: "Quick add field: energy, required."),
      field: .kcal)
    numberField(
      $draft.protein, unit: gramsUnit,
      label: String(localized: "Protein (optional)", comment: "Quick add field."),
      field: .protein)
    numberField(
      $draft.carbs, unit: gramsUnit,
      label: String(localized: "Carbs (optional)", comment: "Quick add field."), field: .carbs)
    numberField(
      $draft.fat, unit: gramsUnit,
      label: String(localized: "Fat (optional)", comment: "Quick add field."), field: .fat)
  }

  private var gramsUnit: String {
    String(localized: "g", comment: "Unit label next to a quantity in grams.")
  }

  private func numberField(
    _ text: Binding<String>, unit: String, label: String, field: QuickAddField
  ) -> some View {
    FieldRow(label: Text(label), unit: unit) {
      TextField(text: text, prompt: Text(verbatim: "0")) {
        Text(label)
      }
      .keyboardType(.decimalPad)
      .multilineTextAlignment(.trailing)
      .focused(focus, equals: field)
      .accessibilityLabel(QuantityFieldLabel.text(unit: unit, name: label))
      .accessibilityIdentifier("\(identifierPrefix)-\(fieldName(field))")
    }
  }

  private func fieldName(_ field: QuickAddField) -> String {
    switch field {
    case .name: "name"
    case .kcal: "kcal"
    case .protein: "protein"
    case .carbs: "carbs"
    case .fat: "fat"
    }
  }
}

/// A number field with its label and unit. Side by side at most sizes; at accessibility sizes
/// the label goes above the field so neither is cut off.
struct FieldRow<Field: View>: View {
  let label: Text
  let unit: String
  @ViewBuilder let field: Field

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    if dynamicTypeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 4) {
        label
          .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 8) {
          field
          unitText
        }
      }
    } else {
      LabeledContent {
        HStack(spacing: 8) {
          field
          unitText
        }
      } label: {
        label
      }
    }
  }

  private var unitText: some View {
    Text(unit)
      .foregroundStyle(TodayColor.secondaryText)
      .accessibilityHidden(true)
  }
}

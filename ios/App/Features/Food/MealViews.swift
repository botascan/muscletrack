import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Saved meals in their order (F06). Each opens the meal editor.
struct MealListView: View {
  @Environment(AppModel.self) private var model
  @State private var editor: MealEditorTarget?

  var body: some View {
    let _ = model.storeRevision
    let repository = MealRepository(context: model.context)
    let meals = repository.all()
    let numbersLight = ProfileRepository(context: model.context).current()?.numbersLight ?? false

    List {
      Section {
        ForEach(meals) { meal in
          Button {
            editor = MealEditorTarget(meal: meal)
          } label: {
            MealRow(
              meal: meal, macros: repository.macros(of: meal), numbersLight: numbersLight)
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(.isButton)
          .accessibilityHint(Text("Opens the meal to edit it."))
        }
      } footer: {
        Group {
          if !meals.isEmpty {
            Text("Meals log every food in one tap from Today and the Log sheet.")
          }
        }
        .foregroundStyle(SubtleText.color)
      }
    }
    .overlay {
      if meals.isEmpty {
        ContentUnavailableView {
          Label("No saved meals yet", systemImage: "takeoutbag.and.cup.and.straw")
        } description: {
          Text("Save a meal you eat often, and it logs in one tap.")
        } actions: {
          Button {
            editor = MealEditorTarget(meal: nil)
          } label: {
            Text("New meal")
              .foregroundStyle(GainColor.onAccentFuel)
              .frame(minHeight: 44)
          }
          .buttonStyle(.borderedProminent)
        }
      }
    }
    .navigationTitle("Meals")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          editor = MealEditorTarget(meal: nil)
        } label: {
          Label("New meal", systemImage: "plus")
        }
        .accessibilityIdentifier("meal-new")
      }
    }
    .sheet(item: $editor) { target in
      MealEditorSheet(meal: target.meal)
    }
  }
}

/// Which meal the editor opens: nil for a new one.
struct MealEditorTarget: Identifiable {
  let id = UUID()
  let meal: Meal?
}

private struct MealRow: View {
  let meal: Meal
  let macros: Macros
  let numbersLight: Bool

  var body: some View {
    let count = meal.orderedComponents.count
    VStack(alignment: .leading, spacing: 2) {
      Text(verbatim: meal.name)
      Text(
        "^[\(count) food](inflect: true) · \(LibraryMacroText.short(macros, numbersLight: numbersLight))",
        comment: "Meal rows: the number of foods and the meal's energy and protein."
      )
      .font(.subheadline)
      .foregroundStyle(SubtleText.color)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: meal.name))
    .accessibilityValue(
      Text(
        "^[\(count) food](inflect: true), \(LibraryMacroText.shortSpoken(macros, numbersLight: numbersLight))",
        comment: "VoiceOver, meal rows: the number of foods and the meal's values.")
    )
    .accessibilityIdentifier("meal-row")
  }
}

/// Create or edit a saved meal: name, foods with amounts, order, and the meal's total (F06).
///
/// Nothing is written until Save. Past log entries keep their own snapshot, so changing or
/// removing a meal never rewrites history.
struct MealEditorSheet: View {
  let meal: Meal?

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  @State private var draft = MealDraft()
  @State private var loaded = false
  @State private var problem: String?
  @State private var confirmingRemove = false

  var body: some View {
    let numbersLight = ProfileRepository(context: model.context).current()?.numbersLight ?? false
    NavigationStack {
      Form {
        Section {
          TextField(
            "Name", text: $draft.name, prompt: Text("For example, breakfast"), axis: .vertical
          )
          .textInputAutocapitalization(.sentences)
          .accessibilityIdentifier("meal-editor-name")
        }
        LibraryComponentsSection(
          items: $draft.components, title: Text("Foods"), addTitle: Text("Add a food"),
          numbersLight: numbersLight, excluding: [], identifier: "meal-editor-foods")
        Section {
          LibraryTotalsRows(
            macros: draft.components.total(locale: locale), numbersLight: numbersLight)
        } header: {
          Group {
            Text("Meal total")
          }
          .foregroundStyle(SubtleText.color)
        }
        .accessibilityIdentifier("meal-editor-total")
        if let meal {
          Section {
            Button("Remove this meal") { confirmingRemove = true }
              .accessibilityIdentifier("meal-editor-remove")
              .confirmationDialog(
                Text("Remove \(meal.name)?"), isPresented: $confirmingRemove,
                titleVisibility: .visible
              ) {
                Button("Remove") { remove(meal) }
                Button("Keep", role: .cancel) {}
              } message: {
                Text("Past log entries keep their values.")
              }
          } footer: {
            Group {
              Text("Past log entries keep their values.")
            }
            .foregroundStyle(SubtleText.color)
          }
        }
      }
      .navigationTitle(meal == nil ? Text("New meal") : Text("Edit meal"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", role: .cancel) { dismiss() }
            .accessibilityIdentifier("meal-editor-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", action: save)
            .accessibilityIdentifier("meal-editor-save")
        }
      }
      .alert(
        "Not saved yet", isPresented: isShowingProblem, presenting: problem,
        actions: { _ in Button("OK") {} },
        message: { Text($0) }
      )
      .onAppear {
        guard !loaded else { return }
        loaded = true
        if let meal { draft = MealDraft(meal: meal, locale: locale) }
      }
    }
  }

  private var isShowingProblem: Binding<Bool> {
    Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
  }

  private func save() {
    let repository = MealRepository(context: model.context)
    do {
      let values = try draft.validated(locale: locale)
      if let meal {
        // MealRepository has no rename; the new name is saved with the components in one
        // transaction by `setComponents` (reported to the lead).
        meal.name = values.name
        try repository.setComponents(meal, values.components)
      } else {
        try repository.create(name: values.name, components: values.components)
      }
      dismiss()
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }

  private func remove(_ meal: Meal) {
    do {
      try MealRepository(context: model.context).remove(meal)
      dismiss()
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }
}

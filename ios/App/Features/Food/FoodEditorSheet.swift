import GainCore
import GainData
import GainUI
import SwiftUI

/// Create or edit a food (F06). Used by the Food tab and by the Log sheet's "New food".
///
/// Edits stay in a local `FoodDraft` until Save, so Cancel leaves the store untouched. Saving
/// goes through `FoodRepository` (`create`, or edit and `save()`); a repository error rolls
/// the shared context back and is shown in plain words. Removing a food never rewrites past
/// log entries: they keep their own snapshot of name and values (F05, F06).
struct FoodEditorSheet: View {
  let food: Food?
  let onSaved: (Food) -> Void

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  @State private var draft = FoodDraft()
  @State private var knownCategories: [String] = []
  @State private var loaded = false
  @State private var newCategory = ""
  @State private var problem: String?
  @State private var confirmingRemove = false

  var body: some View {
    NavigationStack {
      Form {
        nameSection
        nutritionSection
        lightToEatSection
        suggestionsSection
        categoriesSection
        if food != nil {
          removeSection
        }
      }
      .navigationTitle(food == nil ? Text("New food") : Text("Edit food"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", role: .cancel) { dismiss() }
            .accessibilityIdentifier("food-editor-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", action: save)
            .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("food-editor-save")
        }
      }
      .alert(
        "Not saved yet", isPresented: isShowingProblem, presenting: problem,
        actions: { _ in Button("OK") {} },
        message: { Text($0) }
      )
      .onAppear(perform: load)
    }
  }

  // MARK: Sections

  private var isRecipeFood: Bool { food?.sourceRecipe != nil }

  private var nameSection: some View {
    Section {
      TextField(
        "Name", text: $draft.name, prompt: Text("For example, rolled oats"), axis: .vertical
      )
      .textInputAutocapitalization(.sentences)
      .accessibilityIdentifier("food-editor-name")
      Picker("Values are given", selection: $draft.basis) {
        Text("Per 100 g").tag(FoodBasis.per100g)
        Text("Per unit").tag(FoodBasis.perUnit)
      }
      .disabled(draft.isBasisLocked)
      .accessibilityIdentifier("food-editor-basis")
      if draft.basis == .perUnit {
        TextField("Unit", text: $draft.unitName, prompt: Text("For example, egg or slice"))
          .textInputAutocapitalization(.never)
          .accessibilityIdentifier("food-editor-unit")
        numberField(
          Text("Grams per unit"), text: $draft.gramsPerUnit, unit: FoodUnitText.grams(locale),
          spokenUnit: Text("grams, optional"), identifier: "food-editor-grams-per-unit")
      }
    } footer: {
      Group {
        if isRecipeFood {
          Text("This food comes from a batch recipe. Change its name and values in Batch recipes.")
        } else if draft.isBasisLocked {
          Text(FoodDraft.basisLockedNote)
            .accessibilityIdentifier("food-editor-basis-locked")
        }
      }
      .foregroundStyle(SubtleText.color)
    }
    .disabled(isRecipeFood)
  }

  private var nutritionSection: some View {
    Section {
      numberField(
        Text("Energy"), text: $draft.kcal, unit: FoodUnitText.kcal(locale),
        spokenUnit: Text("kilocalories"),
        identifier: "food-editor-kcal")
      numberField(
        Text("Protein"), text: $draft.protein, unit: FoodUnitText.grams(locale),
        spokenUnit: Text("grams"),
        identifier: "food-editor-protein")
      numberField(
        Text("Carbs"), text: $draft.carbs, unit: FoodUnitText.grams(locale),
        spokenUnit: Text("grams"),
        identifier: "food-editor-carbs")
      numberField(
        Text("Fat"), text: $draft.fat, unit: FoodUnitText.grams(locale), spokenUnit: Text("grams"),
        identifier: "food-editor-fat")
    } header: {
      Group {
        basisHeader
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        if let mismatch = draft.atwaterMismatch(locale: locale) {
          Label {
            Text(
              "Protein, carbs and fat add up to about \(GainFormat.kcal(mismatch.computed)), not \(GainFormat.kcal(mismatch.entered)). Labels can differ because of fibre or alcohol, so this is only worth a quick check."
            )
          } icon: {
            Image(systemName: "info.circle")
          }
          .accessibilityIdentifier("food-editor-atwater-note")
        }
      }
      .foregroundStyle(SubtleText.color)
    }
    .disabled(isRecipeFood)
  }

  private var basisHeader: Text {
    switch draft.basis {
    case .per100g:
      return Text("Per 100 g")
    case .perUnit:
      let unit = draft.unitName.trimmingCharacters(in: .whitespacesAndNewlines)
      return unit.isEmpty ? Text("Per unit") : Text("Per \(unit)")
    }
  }

  private var lightToEatSection: some View {
    Section {
      Toggle(isOn: $draft.isLiquid) {
        Text("Easy to drink")
        Text("A liquid, such as milk or a shake")
          .foregroundStyle(SubtleText.color)
      }
      .accessibilityIdentifier("food-editor-liquid")
      Toggle(isOn: $draft.isTopper) {
        Text("Easy to add on top")
        Text("A topper, such as peanut butter, honey or oil")
          .foregroundStyle(SubtleText.color)
      }
      .accessibilityIdentifier("food-editor-topper")
      numberField(
        Text("Largest add-on portion"), text: $draft.maxPortion,
        unit: draft.basis == .per100g ? FoodUnitText.grams(locale) : unitDisplay,
        spokenUnit: draft.basis == .per100g ? Text("grams, optional") : Text("units, optional"),
        identifier: "food-editor-max-portion")
    } header: {
      Group {
        Text("Light to eat")
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        Text("The coach uses these to suggest small additions that are easy to get down.")
      }
      .foregroundStyle(SubtleText.color)
    }
  }

  private var unitDisplay: String {
    let unit = draft.unitName.trimmingCharacters(in: .whitespacesAndNewlines)
    return unit.isEmpty
      ? String(localized: "units", comment: "Unit label when none is named.") : unit
  }

  private var suggestionsSection: some View {
    Section {
      Toggle("Favourite", isOn: $draft.favourite)
        .accessibilityIdentifier("food-editor-favourite")
      Toggle(isOn: $draft.neverSuggest) {
        Text("Never suggest")
        Text("The coach leaves this food out of its options.")
          .foregroundStyle(SubtleText.color)
      }
      .accessibilityIdentifier("food-editor-never-suggest")
    }
  }

  private var categoriesSection: some View {
    Section {
      ForEach(knownCategories, id: \.self) { category in
        Toggle(
          isOn: Binding(
            get: { draft.categories.contains(category) },
            set: { draft.setCategory(category, enabled: $0) })
        ) {
          Text(verbatim: SettingsCopy.category(category))
        }
      }
      HStack {
        TextField("New category", text: $newCategory, prompt: Text("For example, dairy"))
          .textInputAutocapitalization(.never)
          .onSubmit(addCategory)
          .accessibilityIdentifier("food-editor-new-category")
        Button("Add", action: addCategory)
          .disabled(FoodDraft.normalizedCategory(newCategory) == nil)
      }
    } header: {
      Group {
        Text("Categories")
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        Text("Settings can leave a whole category out of suggestions.")
      }
      .foregroundStyle(SubtleText.color)
    }
  }

  private var removeSection: some View {
    Section {
      Button("Remove from my foods") { confirmingRemove = true }
        .accessibilityIdentifier("food-editor-remove")
        .confirmationDialog(
          Text("Remove \(draft.name)?"), isPresented: $confirmingRemove,
          titleVisibility: .visible
        ) {
          Button("Remove") { remove() }
          Button("Keep", role: .cancel) {}
        } message: {
          Text("Past log entries keep their values. Meals that use this food are not changed.")
        }
    } footer: {
      Group {
        Text("Past log entries keep their values.")
      }
      .foregroundStyle(SubtleText.color)
    }
  }

  // MARK: Fields

  /// A labelled decimal field with its unit; VoiceOver reads the unit in full. `unit` is
  /// already localised (`FoodUnitText`) or a unit the person named, so it is shown as is.
  private func numberField(
    _ label: Text, text: Binding<String>, unit: String, spokenUnit: Text, identifier: String
  ) -> some View {
    LabeledContent {
      HStack(spacing: 6) {
        TextField(text: text, prompt: Text(verbatim: "0")) { label }
          .keyboardType(.decimalPad)
          .multilineTextAlignment(.trailing)
          .font(.gainNumber(.body))
          .accessibilityLabel(Text("\(label), \(spokenUnit)"))
          .accessibilityIdentifier(identifier)
        Text(verbatim: unit)
          .foregroundStyle(SubtleText.color)
          .accessibilityHidden(true)
      }
    } label: {
      label
    }
  }

  // MARK: Actions

  private var isShowingProblem: Binding<Bool> {
    Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
  }

  private func load() {
    guard !loaded else { return }
    loaded = true
    if let food {
      draft = FoodDraft(
        food: food, inUse: FoodRepository(context: model.context).isInUse(food), locale: locale)
    }
    let repository = FoodRepository(context: model.context)
    let profile = ProfileRepository(context: model.context).current()
    var categories = Set(repository.all(includeArchived: true).flatMap(\.categories))
    categories.formUnion(profile?.exclusions ?? [])
    categories.formUnion(draft.categories)
    categories.insert("dairy")
    knownCategories = categories.compactMap(FoodDraft.normalizedCategory).reduce(into: []) {
      if !$0.contains($1) { $0.append($1) }
    }.sorted()
  }

  private func addCategory() {
    guard let category = FoodDraft.normalizedCategory(newCategory) else { return }
    if !knownCategories.contains(category) {
      knownCategories.append(category)
      knownCategories.sort()
    }
    draft.setCategory(category, enabled: true)
    newCategory = ""
  }

  private func save() {
    let repository = FoodRepository(context: model.context)
    do {
      let values = try draft.validated(locale: locale)
      let saved: Food
      if let food {
        values.apply(to: food)
        try repository.save()
        saved = food
      } else {
        let created = try repository.create(
          name: values.name, macros: values.macros, basis: values.basis,
          unitName: values.unitName, gramsPerUnit: values.gramsPerUnit, origin: .user)
        values.applyDetails(to: created)
        try repository.save()
        saved = created
      }
      onSaved(saved)
      dismiss()
    } catch {
      // Nothing half-finished may stay in the shared context (DECISIONS: GainData).
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }

  private func remove() {
    guard let food else { return }
    do {
      try FoodRepository(context: model.context).remove(food)
      dismiss()
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }
}

#Preview("New food") {
  FoodEditorPreview(editing: false)
}

#Preview("Edit food, dark") {
  FoodEditorPreview(editing: true)
    .preferredColorScheme(.dark)
}

private struct FoodEditorPreview: View {
  let editing: Bool
  @State private var model = try! AppModel(
    launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))

  var body: some View {
    FoodEditorSheet(food: editing ? FoodRepository(context: model.context).all().first : nil) { _ in
    }
    .environment(model)
  }
}

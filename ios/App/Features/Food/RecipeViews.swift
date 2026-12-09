import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Batch-cook recipes (F07). Each makes a food per 100 g or per serving that can be logged
/// and used in meals like any other.
struct RecipeListView: View {
  @Environment(AppModel.self) private var model
  @State private var editor: RecipeEditorTarget?

  var body: some View {
    let _ = model.storeRevision
    let recipes = RecipeRepository(context: model.context).all()
    let numbersLight = ProfileRepository(context: model.context).current()?.numbersLight ?? false

    List {
      Section {
        ForEach(recipes) { recipe in
          Button {
            editor = RecipeEditorTarget(recipe: recipe)
          } label: {
            RecipeRow(recipe: recipe, numbersLight: numbersLight)
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(.isButton)
          .accessibilityHint(Text("Opens the recipe to edit it."))
        }
      } footer: {
        Group {
          if !recipes.isEmpty {
            Text("Each recipe is also a food in My foods, ready to log and to use in meals.")
          }
        }
        .foregroundStyle(SubtleText.color)
      }
    }
    .overlay {
      if recipes.isEmpty {
        ContentUnavailableView {
          Label("No batch recipes yet", systemImage: "frying.pan")
        } description: {
          Text(
            "Cook once, log all week: enter the ingredients and the cooked weight, and get a food per 100 g."
          )
          .fixedSize(horizontal: false, vertical: true)
        } actions: {
          Button {
            editor = RecipeEditorTarget(recipe: nil)
          } label: {
            Text("New batch recipe")
              .foregroundStyle(GainColor.onAccentFuel)
              .frame(minHeight: 44)
          }
          .buttonStyle(.borderedProminent)
        }
      }
    }
    .navigationTitle("Batch recipes")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          editor = RecipeEditorTarget(recipe: nil)
        } label: {
          Label("New batch recipe", systemImage: "plus")
        }
        .accessibilityIdentifier("recipe-new")
      }
    }
    .sheet(item: $editor) { target in
      RecipeEditorSheet(recipe: target.recipe)
    }
  }
}

/// Which recipe the editor opens: nil for a new one.
struct RecipeEditorTarget: Identifiable {
  let id = UUID()
  let recipe: BatchRecipe?
}

private struct RecipeRow: View {
  let recipe: BatchRecipe
  let numbersLight: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(verbatim: recipe.name)
      Text(verbatim: detail)
        .font(.subheadline)
        .foregroundStyle(SubtleText.color)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("recipe-row")
  }

  private var detail: String {
    var parts: [String] = []
    if let grams = recipe.cookedGrams {
      parts.append(
        String(
          localized: "\(GainFormat.grams(grams)) cooked",
          comment: "Recipe rows: the cooked total weight, like 1,450 g cooked."))
    } else if let servings = recipe.servings {
      parts.append(
        String(
          localized: "Servings: \(FoodDecimal.text(servings))",
          comment: "Recipe rows: the number of servings the batch makes, like Servings: 4."))
    }
    if let food = recipe.resultFood {
      parts.append(LibraryMacroText.basis(of: food))
      parts.append(LibraryMacroText.short(food.macrosPerBasis, numbersLight: numbersLight))
    }
    return parts.joined(separator: " · ")
  }
}

/// Create or edit a batch recipe (F07): ingredients and amounts, the cooked total weight or a
/// serving count, and a live preview of the food it makes. Saved with `RecipeRepository.save`,
/// which creates or updates the resulting food.
struct RecipeEditorSheet: View {
  let recipe: BatchRecipe?

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  @State private var draft = RecipeDraft()
  @State private var loaded = false
  @State private var problem: String?
  @FocusState private var nameFocused: Bool

  var body: some View {
    let numbersLight = ProfileRepository(context: model.context).current()?.numbersLight ?? false
    let excluded: Set<PersistentIdentifier> =
      recipe?.resultFood.map { [$0.persistentModelID] } ?? []
    NavigationStack {
      Form {
        Section {
          TextField(
            "Name", text: $draft.name, prompt: Text("For example, chilli batch"), axis: .vertical
          )
          .textInputAutocapitalization(.sentences)
          .focused($nameFocused)
          .accessibilityIdentifier("recipe-editor-name")
        }
        LibraryComponentsSection(
          items: $draft.ingredients, title: Text("Ingredients"),
          addTitle: Text("Add an ingredient"), numbersLight: numbersLight, excluding: excluded,
          identifier: "recipe-editor-ingredients")
        yieldSection
        previewSection(numbersLight: numbersLight)
      }
      // Picking an ingredient pops back to this form, and UIKit gives the name field its focus
      // back, which would raise the keyboard over the form. Take the focus away again.
      .onChange(of: draft.ingredients.count) {
        nameFocused = false
        Task { @MainActor in nameFocused = false }
      }
      .navigationTitle(recipe == nil ? Text("New batch recipe") : Text("Edit batch recipe"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", role: .cancel) { dismiss() }
            .accessibilityIdentifier("recipe-editor-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", action: save)
            .accessibilityIdentifier("recipe-editor-save")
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
        if let recipe { draft = RecipeDraft(recipe: recipe, locale: locale) }
      }
    }
  }

  private var yieldSection: some View {
    Section {
      Picker("Yield", selection: $draft.yieldMode) {
        Text("Cooked weight").tag(RecipeYieldMode.cookedWeight)
        Text("Servings").tag(RecipeYieldMode.servings)
      }
      .pickerStyle(.segmented)
      .accessibilityIdentifier("recipe-editor-yield-mode")
      switch draft.yieldMode {
      case .cookedWeight:
        yieldField(
          Text("Cooked weight"), text: $draft.cookedGrams, unit: FoodUnitText.grams(locale),
          spoken: Text("grams"), identifier: "recipe-editor-cooked-grams")
      case .servings:
        yieldField(
          Text("Servings"), text: $draft.servings, unit: nil, spoken: Text("servings"),
          identifier: "recipe-editor-servings")
      }
    } header: {
      Group {
        Text("What it makes")
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        switch draft.yieldMode {
        case .cookedWeight:
          Text("Weigh the whole pot after cooking, without the pot. You get a food per 100 g.")
        case .servings:
          Text("Split the batch into equal servings. You get a food per serving.")
        }
      }
      .foregroundStyle(SubtleText.color)
    }
  }

  private func yieldField(
    _ label: Text, text: Binding<String>, unit: String?, spoken: Text, identifier: String
  ) -> some View {
    LabeledContent {
      HStack(spacing: 6) {
        TextField(text: text, prompt: Text(verbatim: "0")) { label }
          .keyboardType(.decimalPad)
          .multilineTextAlignment(.trailing)
          .font(.gainNumber(.body))
          .accessibilityLabel(Text("\(label), \(spoken)"))
          .accessibilityIdentifier(identifier)
        if let unit {
          Text(verbatim: unit)
            .foregroundStyle(SubtleText.color)
            .accessibilityHidden(true)
        }
      }
    } label: {
      label
    }
  }

  @ViewBuilder
  private func previewSection(numbersLight: Bool) -> some View {
    Section {
      if let preview = draft.preview(locale: locale) {
        LibraryTotalsRows(macros: preview.perBasis, numbersLight: numbersLight)
      } else {
        Text("Add ingredients and the cooked weight or servings to see the food this makes.")
          .foregroundStyle(SubtleText.color)
      }
    } header: {
      Group {
        switch draft.preview(locale: locale)?.basis {
        case .perUnit: Text("Per serving")
        default: Text("Per 100 g")
        }
      }
      .foregroundStyle(SubtleText.color)
    }
    .accessibilityIdentifier("recipe-editor-preview")
  }

  private var isShowingProblem: Binding<Bool> {
    Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
  }

  private func save() {
    do {
      let values = try draft.validated(locale: locale)
      try RecipeRepository(context: model.context).save(
        name: values.name, ingredients: values.ingredients, cookedGrams: values.cookedGrams,
        servings: values.servings, existing: recipe)
      dismiss()
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }
}

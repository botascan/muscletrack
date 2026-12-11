import GainCore
import GainData
import GainUI
import SwiftUI

/// The Food tab's root (03 Food): foods with search and favourites, and links to meals,
/// batch recipes, the preset library, and export and import. The grocery list is V1 (F21). The shell owns the
/// navigation stack.
struct FoodScreen: View {
  @Environment(AppModel.self) private var model
  @State private var query = ""
  @State private var editor: FoodTabEditorTarget?
  @State private var removal: Food?
  @State private var problem: String?

  var body: some View {
    let _ = model.storeRevision
    let foods = FoodRepository(context: model.context)
    let profile = ProfileRepository(context: model.context).current()
    let numbersLight = profile?.numbersLight ?? false
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let results = foods.search(trimmed)

    List {
      if trimmed.isEmpty {
        librarySection
        let favourites = foods.favourites()
        if !favourites.isEmpty {
          Section {
            ForEach(favourites) { food in
              row(food, numbersLight: numbersLight)
            }
          } header: {
            Group {
              Text("Favourites")
            }
            .foregroundStyle(SubtleText.color)
          }
        }
        Section {
          ForEach(results) { food in
            row(food, numbersLight: numbersLight)
          }
        } header: {
          Group {
            Text("My foods")
          }
          .foregroundStyle(SubtleText.color)
        } footer: {
          Group {
            Text("Removing a food never changes past log entries: they keep their own values.")
          }
          .foregroundStyle(SubtleText.color)
        }
      } else {
        Section {
          ForEach(results) { food in
            row(food, numbersLight: numbersLight)
          }
        }
      }
    }
    .overlay {
      if !trimmed.isEmpty && results.isEmpty {
        ContentUnavailableView.search(text: trimmed)
      }
    }
    .searchable(text: $query, prompt: Text("Search foods"))
    .navigationTitle("Food")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          editor = FoodTabEditorTarget(food: nil)
        } label: {
          Label("New food", systemImage: "plus")
        }
        .accessibilityIdentifier("food-new")
      }
    }
    .sheet(item: $editor) { target in
      FoodEditorSheet(food: target.food) { _ in }
    }
    .confirmationDialog(
      Text("Remove this food?"), isPresented: isConfirmingRemoval, titleVisibility: .visible,
      presenting: removal
    ) { food in
      Button("Remove \(food.name)") { remove(food) }
      Button("Keep", role: .cancel) {}
    } message: { _ in
      Text("Past log entries keep their values. Meals that use this food are not changed.")
    }
    .alert(
      "Not changed", isPresented: isShowingProblem, presenting: problem,
      actions: { _ in Button("OK") {} },
      message: { Text($0) }
    )
  }

  private var librarySection: some View {
    let meals = MealRepository(context: model.context).all().count
    let recipes = RecipeRepository(context: model.context).all().count
    return Section {
      NavigationLink {
        MealListView()
      } label: {
        IconText(systemImage: "takeoutbag.and.cup.and.straw") { Text("Meals") }
      }
      .badge(meals)
      .accessibilityIdentifier("food-meals-link")
      NavigationLink {
        RecipeListView()
      } label: {
        IconText(systemImage: "frying.pan") { Text("Batch recipes") }
      }
      .badge(recipes)
      .accessibilityIdentifier("food-recipes-link")
      NavigationLink {
        PresetLibraryView()
      } label: {
        IconText(systemImage: "books.vertical") { Text("Preset library") }
      }
      .accessibilityIdentifier("food-presets-link")
      NavigationLink {
        DataTransferView()
      } label: {
        IconText(systemImage: "square.and.arrow.up.on.square") { Text("Export and import") }
      }
      .accessibilityIdentifier("food-data-transfer-link")
    }
  }

  private func row(_ food: Food, numbersLight: Bool) -> some View {
    Button {
      editor = FoodTabEditorTarget(food: food)
    } label: {
      FoodLibraryRow(food: food, numbersLight: numbersLight)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(.isButton)
    .accessibilityHint(Text("Opens the food to edit it."))
    .accessibilityIdentifier("food-row")
    .swipeActions(edge: .leading) {
      Button {
        toggleFavourite(food)
      } label: {
        food.favourite
          ? Label("Remove from favourites", systemImage: "star.slash")
          : Label("Favourite", systemImage: "star")
      }
      .tint(GainColor.accentFuel)
    }
    .swipeActions(edge: .trailing) {
      Button {
        removal = food
      } label: {
        Label("Remove", systemImage: "archivebox")
      }
    }
    .accessibilityActions {
      Button {
        toggleFavourite(food)
      } label: {
        food.favourite ? Text("Remove from favourites") : Text("Favourite")
      }
      Button("Remove") { removal = food }
    }
  }

  // MARK: Actions

  private var isConfirmingRemoval: Binding<Bool> {
    Binding(get: { removal != nil }, set: { if !$0 { removal = nil } })
  }

  private var isShowingProblem: Binding<Bool> {
    Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
  }

  private func toggleFavourite(_ food: Food) {
    food.favourite.toggle()
    do {
      try FoodRepository(context: model.context).save()
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }

  private func remove(_ food: Food) {
    do {
      try FoodRepository(context: model.context).remove(food)
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }
}

/// Which food the editor sheet opens: nil for a new one.
struct FoodTabEditorTarget: Identifiable {
  let id = UUID()
  let food: Food?
}

#Preview("Food, light") {
  FoodScreenPreview()
}

#Preview("Food, dark") {
  FoodScreenPreview()
    .preferredColorScheme(.dark)
}

private struct FoodScreenPreview: View {
  @State private var model = try! AppModel(
    launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))

  var body: some View {
    NavigationStack {
      FoodScreen()
    }
    .environment(model)
  }
}

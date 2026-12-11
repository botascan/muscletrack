import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// What the preset library offers one person: the presets their "never suggest" list allows,
/// which of those they already have, and adding one.
@MainActor
struct PresetShelf {
  let meals: [PresetMeal]
  let batches: [PresetBatch]
  let present: PresetInstaller.Present
  let numbersLight: Bool
  /// Whether the "never suggest" list leaves any preset out.
  let hidesSome: Bool

  init(context: ModelContext) {
    let profile = ProfileRepository(context: context).current()
    let excluded = Self.excludedTraits(context: context)
    meals = PresetPlanner.allowedMeals(excluding: excluded)
    batches = PresetPlanner.allowedBatches(excluding: excluded)
    present = PresetInstaller.present(in: context)
    numbersLight = profile?.numbersLight ?? false
    hidesSome =
      meals.count < PresetCatalog.allMeals.count || batches.count < PresetCatalog.allBatches.count
  }

  /// The parts of the day with at least one preset to offer, in day order.
  var slots: [MealSlot] { MealSlot.allCases.filter { !meals(in: $0).isEmpty } }

  func meals(in slot: MealSlot) -> [PresetMeal] {
    meals.filter { $0.slot == slot }
  }

  // MARK: Adding

  /// Adds one preset meal. A meal the "never suggest" list rules out is not added.
  static func add(_ meal: PresetMeal, context: ModelContext) throws {
    guard meal.isAllowed(excluding: excludedTraits(context: context)) else { return }
    try PresetInstaller.install(PresetSuggestion(meals: [meal], batches: []), in: context)
  }

  /// Adds one preset batch recipe, with the same rule.
  static func add(_ batch: PresetBatch, context: ModelContext) throws {
    guard batch.isAllowed(excluding: excludedTraits(context: context)) else { return }
    try PresetInstaller.install(PresetSuggestion(meals: [], batches: [batch]), in: context)
  }

  private static func excludedTraits(context: ModelContext) -> Set<FoodTrait> {
    PresetPlanner.excludedTraits(
      fromCategories: ProfileRepository(context: context).current()?.exclusions ?? [])
  }

  // MARK: Row text

  static func detail(_ meal: PresetMeal, numbersLight: Bool) -> String {
    LibraryMacroText.short(meal.macros, numbersLight: numbersLight)
  }

  /// A batch's values for one portion of its result food: 100 g or a serving.
  static func detail(_ batch: PresetBatch, numbersLight: Bool) -> String {
    let values = LibraryMacroText.short(
      PresetCatalog.resultMacros(of: batch), numbersLight: numbersLight)
    return "\(basis(batch)) · \(values)"
  }

  static func spokenDetail(_ meal: PresetMeal, numbersLight: Bool) -> String {
    LibraryMacroText.shortSpoken(meal.macros, numbersLight: numbersLight)
  }

  static func spokenDetail(_ batch: PresetBatch, numbersLight: Bool) -> String {
    let values = LibraryMacroText.shortSpoken(
      PresetCatalog.resultMacros(of: batch), numbersLight: numbersLight)
    return "\(basis(batch)), \(values)"
  }

  static func foodNames(_ components: [PresetComponent]) -> String {
    components.map(\.food).formatted(.list(type: .and))
  }

  private static func basis(_ batch: PresetBatch) -> String {
    switch batch.yield {
    case .cookedFraction:
      LibraryMacroText.basis(.per100g, unitName: "g")
    case .servings:
      LibraryMacroText.basis(.perUnit, unitName: RecipeRepository.servingUnitName)
    }
  }
}

/// The preset library (F06, F07): ready-made meals by part of the day, and batch recipes, to
/// add to your own. The shell owns the navigation stack.
struct PresetLibraryView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let _ = model.storeRevision
    let shelf = PresetShelf(context: model.context)

    List {
      if !shelf.slots.isEmpty {
        Section {
          ForEach(shelf.slots, id: \.self) { slot in
            NavigationLink {
              PresetMealListView(slot: slot)
            } label: {
              IconText(systemImage: Self.icon(slot)) {
                PresetGroupLabel(
                  title: Text(FoodQuestionnaireCopy.slot(slot)),
                  count: Text(
                    "^[\(shelf.meals(in: slot).count) meal](inflect: true)",
                    comment: "Preset library: how many meals a part of the day offers."))
              }
            }
            .accessibilityIdentifier("preset-slot-\(slot.rawValue)")
          }
        } header: {
          Group {
            Text("Meals by part of the day")
          }
          .foregroundStyle(SubtleText.color)
        }
      }
      Section {
        if !shelf.batches.isEmpty {
          NavigationLink {
            PresetBatchListView()
          } label: {
            IconText(systemImage: "frying.pan") {
              PresetGroupLabel(
                title: Text("Batch recipes"),
                count: Text(
                  "^[\(shelf.batches.count) recipe](inflect: true)",
                  comment: "Preset library: how many batch recipes are offered."))
            }
          }
          .accessibilityIdentifier("preset-batches-link")
        }
      } footer: {
        Group {
          VStack(alignment: .leading, spacing: 8) {
            Text("Anything you add is yours to change or remove.")
            if shelf.hidesSome {
              Text(
                "Meals and recipes with foods on your Never suggest list in Settings are left out. Packaged food can hide ingredients, so please keep checking labels if you have an allergy."
              )
              .accessibilityIdentifier("preset-hidden-note")
            }
          }
        }
        .foregroundStyle(SubtleText.color)
      }
    }
    .navigationTitle("Preset library")
    .navigationBarTitleDisplayMode(.inline)
  }

  private static func icon(_ slot: MealSlot) -> String {
    switch slot {
    case .breakfast: "sunrise"
    case .lunch: "sun.max"
    case .snack: "carrot"
    case .dinner: "fork.knife"
    case .eveningSnack: "moon"
    }
  }
}

/// A group in the preset library and how much is in it. Written out under the title: the
/// system badge's grey misses the contrast audit.
private struct PresetGroupLabel: View {
  let title: Text
  let count: Text

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      title
      count
        .font(.subheadline)
        .foregroundStyle(SubtleText.color)
    }
  }
}

/// The preset meals of one part of the day.
struct PresetMealListView: View {
  let slot: MealSlot

  @Environment(AppModel.self) private var model
  @State private var problem: String?

  var body: some View {
    let _ = model.storeRevision
    let shelf = PresetShelf(context: model.context)

    List {
      Section {
        ForEach(shelf.meals(in: slot)) { meal in
          PresetRow(
            id: meal.id, name: meal.name,
            detail: PresetShelf.detail(meal, numbersLight: shelf.numbersLight),
            spokenDetail: PresetShelf.spokenDetail(meal, numbersLight: shelf.numbersLight),
            foods: PresetShelf.foodNames(meal.components),
            presentLabel: shelf.present.mealIDs.contains(meal.id) ? Text("In your meals") : nil
          ) {
            add(meal)
          }
        }
      } footer: {
        Group {
          Text("An added meal is in Meals and on Today, and logs in one tap.")
        }
        .foregroundStyle(SubtleText.color)
      }
    }
    .navigationTitle(FoodQuestionnaireCopy.slot(slot))
    .navigationBarTitleDisplayMode(.inline)
    .presetProblemAlert($problem)
  }

  private func add(_ meal: PresetMeal) {
    do {
      try PresetShelf.add(meal, context: model.context)
      AccessibilityNotification.Announcement(
        String(
          localized: "\(meal.name) added to your meals",
          comment: "VoiceOver announcement. The argument is the name of a preset meal.")
      ).post()
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }
}

/// The preset batch recipes.
struct PresetBatchListView: View {
  @Environment(AppModel.self) private var model
  @State private var problem: String?

  var body: some View {
    let _ = model.storeRevision
    let shelf = PresetShelf(context: model.context)

    List {
      Section {
        ForEach(shelf.batches) { batch in
          PresetRow(
            id: batch.id, name: batch.name,
            detail: PresetShelf.detail(batch, numbersLight: shelf.numbersLight),
            spokenDetail: PresetShelf.spokenDetail(batch, numbersLight: shelf.numbersLight),
            foods: PresetShelf.foodNames(batch.components),
            presentLabel: shelf.present.batchIDs.contains(batch.id)
              ? Text("In your library") : nil
          ) {
            add(batch)
          }
        }
      } footer: {
        Group {
          Text("An added recipe is in Batch recipes, and as a food in My foods.")
        }
        .foregroundStyle(SubtleText.color)
      }
    }
    .navigationTitle("Batch recipes")
    .navigationBarTitleDisplayMode(.inline)
    .presetProblemAlert($problem)
  }

  private func add(_ batch: PresetBatch) {
    do {
      try PresetShelf.add(batch, context: model.context)
      AccessibilityNotification.Announcement(
        String(
          localized: "\(batch.name) added to your batch recipes",
          comment: "VoiceOver announcement. The argument is the name of a preset batch recipe.")
      ).post()
    } catch {
      model.context.rollback()
      problem = FoodLibraryCopy.message(for: error)
    }
  }
}

/// One preset: what is in it, its values, and a button to add it. `presentLabel` replaces the
/// button once the person has it.
private struct PresetRow: View {
  let id: String
  let name: String
  let detail: String
  let spokenDetail: String
  let foods: String
  let presentLabel: Text?
  let add: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
    layout {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: name)
        Text(verbatim: detail)
          .font(.subheadline)
          .foregroundStyle(SubtleText.color)
        Text(verbatim: foods)
          .font(.footnote)
          .foregroundStyle(SubtleText.color)
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: name))
      .accessibilityValue(Text(verbatim: "\(spokenDetail). \(foods)"))
      .accessibilityIdentifier("preset-row-\(id)")

      if let presentLabel {
        HStack(spacing: 4) {
          Image(systemName: "checkmark")
            .accessibilityHidden(true)
          presentLabel
        }
        .font(.footnote)
        .foregroundStyle(SubtleText.color)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("preset-present-\(id)")
      } else {
        Button(action: add) {
          Text("Add")
            .foregroundStyle(GainColor.onAccentFuel)
            .frame(minWidth: 44, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityLabel(Text("Add \(name)"))
        .accessibilityIdentifier("preset-add-\(id)")
      }
    }
  }
}

extension View {
  fileprivate func presetProblemAlert(_ problem: Binding<String?>) -> some View {
    alert(
      "Not added",
      isPresented: Binding(
        get: { problem.wrappedValue != nil }, set: { if !$0 { problem.wrappedValue = nil } }),
      presenting: problem.wrappedValue,
      actions: { _ in Button("OK") {} },
      message: { Text($0) }
    )
  }
}

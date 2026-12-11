import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// The preset library on the Food tab: what "never suggest" leaves out, adding, and the row
/// text in numbers-light mode.
@MainActor
struct PresetShelfTests {
  private func makeAppModel() throws -> AppModel {
    try AppModel(
      launch: LaunchOptions(
        arguments: ["app", "-ui-testing", "-skip-onboarding", "-today", "2026-12-06"]))
  }

  private func setProfile(_ app: AppModel, _ change: (Profile) -> Void) throws {
    let profile = try ProfileRepository(context: app.context).ensure()
    change(profile)
    try app.context.save()
  }

  @Test func everyPresetIsOfferedWithoutRestrictions() throws {
    let app = try makeAppModel()
    let shelf = PresetShelf(context: app.context)
    #expect(shelf.meals.count == PresetCatalog.allMeals.count)
    #expect(shelf.batches.count == PresetCatalog.allBatches.count)
    #expect(!shelf.hidesSome)
    #expect(shelf.slots == MealSlot.allCases)
  }

  @Test func presetsThatBreakARestrictionAreNotOffered() throws {
    let app = try makeAppModel()
    try setProfile(app) { $0.exclusions = ["dairy", "gluten", "fruit"] }
    let shelf = PresetShelf(context: app.context)
    let banned: Set<FoodTrait> = [.dairy, .gluten]
    #expect(shelf.hidesSome)
    #expect(!shelf.meals.isEmpty && !shelf.batches.isEmpty)
    #expect(shelf.meals.allSatisfy { $0.traits.isDisjoint(with: banned) })
    #expect(shelf.batches.allSatisfy { $0.traits.isDisjoint(with: banned) })
    #expect(!shelf.meals.contains { $0.id == "bf-pb-banana-oats" })
  }

  @Test func addingAMealPutsItInMeals() throws {
    let app = try makeAppModel()
    let preset = try #require(PresetCatalog.meal(id: "bf-pb-banana-oats"))
    let before = MealRepository(context: app.context).all().count
    try PresetShelf.add(preset, context: app.context)
    try PresetShelf.add(preset, context: app.context)
    let meals = MealRepository(context: app.context).all()
    #expect(meals.count == before + 1)
    #expect(meals.last?.name == preset.name)
    #expect(PresetShelf(context: app.context).present.mealIDs == [preset.id])
  }

  @Test func addingABatchPutsItInRecipes() throws {
    let app = try makeAppModel()
    let preset = try #require(PresetCatalog.allBatches.first)
    try PresetShelf.add(preset, context: app.context)
    #expect(RecipeRepository(context: app.context).all().map(\.name) == [preset.name])
    #expect(PresetShelf(context: app.context).present.batchIDs == [preset.id])
  }

  @Test func aForbiddenPresetIsNeverAdded() throws {
    let app = try makeAppModel()
    try setProfile(app) { $0.exclusions = ["dairy"] }
    let preset = try #require(PresetCatalog.meal(id: "bf-pb-banana-oats"))
    let before = MealRepository(context: app.context).all().count
    try PresetShelf.add(preset, context: app.context)
    #expect(MealRepository(context: app.context).all().count == before)
  }

  @Test func numbersLightLeavesOutEnergy() throws {
    let app = try makeAppModel()
    try setProfile(app) { $0.numbersLight = true }
    let shelf = PresetShelf(context: app.context)
    #expect(shelf.numbersLight)
    let meal = try #require(shelf.meals.first)
    let batch = try #require(shelf.batches.first)
    for text in [
      PresetShelf.detail(meal, numbersLight: true),
      PresetShelf.spokenDetail(meal, numbersLight: true),
      PresetShelf.detail(batch, numbersLight: true),
      PresetShelf.spokenDetail(batch, numbersLight: true),
    ] {
      #expect(!text.localizedCaseInsensitiveContains("kcal"), "\(text)")
      #expect(!text.localizedCaseInsensitiveContains("calorie"), "\(text)")
    }
    #expect(PresetShelf.detail(meal, numbersLight: false).contains("kcal"))
  }
}

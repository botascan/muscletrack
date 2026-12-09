import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

@MainActor
struct RecipeDraftTests {
  let us = Locale(identifier: "en_US")

  private func makeModel() throws -> AppModel {
    try AppModel(launch: LaunchOptions(arguments: ["-ui-testing"]))
  }

  private func food(_ name: String, in model: AppModel) throws -> Food {
    try #require(FoodRepository(context: model.context).all().first { $0.name == name })
  }

  private func chilli(in model: AppModel) throws -> RecipeDraft {
    var draft = RecipeDraft()
    draft.name = "Rice batch"
    let rice = try #require(
      FoodRepository(context: model.context).all().first { $0.basis == .per100g })
    let egg = try #require(
      FoodRepository(context: model.context).all().first { $0.basis == .perUnit })
    draft.ingredients.append(LibraryComponentDraft(food: rice, quantity: "300"))
    draft.ingredients.append(LibraryComponentDraft(food: egg, quantity: "2"))
    return draft
  }

  @Test func previewPerHundredGramsUsesRecipeMath() throws {
    let model = try makeModel()
    var draft = try chilli(in: model)
    #expect(draft.preview(locale: us) == nil)  // no yield yet
    draft.cookedGrams = "800"
    let preview = try #require(draft.preview(locale: us))
    let parts = draft.ingredients.compactMap { $0.macros(locale: us) }
    let total = RecipeMath.total(parts)
    #expect(preview.basis == .per100g)
    #expect(preview.total == total)
    #expect(preview.perBasis == RecipeMath.perHundredGrams(total: total, cookedGrams: 800))
  }

  @Test func previewPerServing() throws {
    let model = try makeModel()
    var draft = try chilli(in: model)
    draft.yieldMode = .servings
    draft.servings = "4"
    let preview = try #require(draft.preview(locale: us))
    #expect(preview.basis == .perUnit)
    #expect(abs(preview.perBasis.kcal * 4 - preview.total.kcal) < 1e-9)
  }

  @Test func validationNamesWhatIsMissing() throws {
    let model = try makeModel()
    var draft = try chilli(in: model)
    #expect(throws: LibraryDraftProblem.invalidYield) { try draft.validated(locale: us) }
    draft.cookedGrams = "0"
    #expect(throws: LibraryDraftProblem.invalidYield) { try draft.validated(locale: us) }
    draft.cookedGrams = "800"
    let values = try draft.validated(locale: us)
    #expect(values.cookedGrams == 800 && values.servings == nil)
    draft.ingredients.removeAll()
    #expect(throws: LibraryDraftProblem.noComponents) { try draft.validated(locale: us) }
    draft.name = ""
    #expect(throws: LibraryDraftProblem.emptyName) { try draft.validated(locale: us) }
  }

  @Test func savingMakesAFoodWithThePreviewValues() throws {
    let model = try makeModel()
    var draft = try chilli(in: model)
    draft.cookedGrams = "800"
    let preview = try #require(draft.preview(locale: us))
    let values = try draft.validated(locale: us)
    let recipe = try RecipeRepository(context: model.context).save(
      name: values.name, ingredients: values.ingredients, cookedGrams: values.cookedGrams,
      servings: values.servings)
    let result = try #require(recipe.resultFood)
    #expect(result.name == "Rice batch")
    #expect(result.basis == .per100g)
    #expect(abs(result.kcal - preview.perBasis.kcal) < 1e-9)
    #expect(FoodRepository(context: model.context).all().contains { $0.uuid == result.uuid })

    // Reopening the recipe shows what was saved.
    let reopened = RecipeDraft(recipe: recipe, locale: us)
    #expect(reopened.name == "Rice batch")
    #expect(reopened.yieldMode == .cookedWeight)
    #expect(reopened.cookedGrams == "800")
    #expect(reopened.ingredients.map(\.quantity) == ["300", "2"])
  }

  @Test func aDuplicateNameIsExplainedKindly() throws {
    let model = try makeModel()
    var draft = try chilli(in: model)
    draft.name = try food("Banana", in: model).name
    draft.cookedGrams = "800"
    let values = try draft.validated(locale: us)
    #expect(throws: LibraryError.duplicateName) {
      try RecipeRepository(context: model.context).save(
        name: values.name, ingredients: values.ingredients, cookedGrams: values.cookedGrams,
        servings: values.servings)
    }
    #expect(FoodLibraryCopy.message(for: LibraryError.duplicateName).contains("different"))
  }
}

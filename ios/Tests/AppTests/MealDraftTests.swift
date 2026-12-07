import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

@MainActor
struct MealDraftTests {
  let us = Locale(identifier: "en_US")

  private func makeModel() throws -> AppModel {
    try AppModel(launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
  }

  @Test func draftTotalMatchesTheRepository() throws {
    let model = try makeModel()
    let repository = MealRepository(context: model.context)
    for meal in repository.all() {
      let draft = MealDraft(meal: meal, locale: us)
      let expected = repository.macros(of: meal)
      let total = draft.components.total(locale: us)
      #expect(abs(total.kcal - expected.kcal) < 0.01, "\(meal.name)")
      #expect(abs(total.protein - expected.protein) < 0.01, "\(meal.name)")
    }
  }

  @Test func seedBreakfastMatchesThePrototype() throws {
    let model = try makeModel()
    let breakfast = try #require(
      MealRepository(context: model.context).all().first { $0.name == "Breakfast" })
    let total = MealDraft(meal: breakfast, locale: us).components.total(locale: us)
    // 02 §1 parity table.
    #expect(abs(total.kcal - 819.10) < 0.01)
    #expect(abs(total.protein - 32.20) < 0.01)
  }

  @Test func addedFoodsStartWithASensibleAmount() throws {
    let model = try makeModel()
    let foods = FoodRepository(context: model.context)
    let grams = try #require(foods.all().first { $0.basis == .per100g })
    let unit = try #require(foods.all().first { $0.basis == .perUnit })
    var items: [LibraryComponentDraft] = []
    items.appendFood(grams, locale: us)
    items.appendFood(unit, locale: us)
    #expect(items.map(\.quantity) == ["100", "1"])
    #expect(items[0].unitLabel == "g")
    #expect(items[1].unitLabel == unit.unitName)

    grams.lastQuantity = 250
    items.appendFood(grams, locale: us)
    #expect(items.last?.quantity == "250")
  }

  @Test func reorderAndValidate() throws {
    let model = try makeModel()
    let foods = FoodRepository(context: model.context).all()
    var draft = MealDraft()
    draft.name = "  Second breakfast "
    draft.components.appendFood(foods[0], locale: us)
    draft.components.appendFood(foods[1], locale: us)
    draft.components.appendFood(foods[2], locale: us)
    let ids = draft.components.map(\.id)

    draft.components.moveItem(ids[2], by: -1)
    #expect(draft.components.map(\.id) == [ids[0], ids[2], ids[1]])
    draft.components.moveItem(ids[0], by: -1)  // already first: nothing moves
    #expect(draft.components.map(\.id) == [ids[0], ids[2], ids[1]])

    let values = try draft.validated(locale: us)
    #expect(values.name == "Second breakfast")
    #expect(values.components.map(\.0.uuid) == [foods[0].uuid, foods[2].uuid, foods[1].uuid])

    draft.components[1].quantity = "0"
    #expect(throws: LibraryDraftProblem.invalidAmount(foodName: foods[2].name)) {
      try draft.validated(locale: us)
    }
    #expect(throws: LibraryDraftProblem.noComponents) { try MealDraft().validatedNamed(us) }
  }

  @Test func editingAMealRenamesAndReorders() throws {
    let model = try makeModel()
    let repository = MealRepository(context: model.context)
    let meal = try #require(repository.all().first { $0.name == "Breakfast" })
    var draft = MealDraft(meal: meal, locale: us)
    draft.name = "Morning oats"
    let first = try #require(draft.components.first?.id)
    draft.components.moveItem(first, by: 1)
    draft.components[0].quantity = "120"

    // The editor's save path: name on the model, then one repository write.
    let values = try draft.validated(locale: us)
    meal.name = values.name
    try repository.setComponents(meal, values.components)

    let reloaded = try #require(repository.meal(uuid: meal.uuid))
    #expect(reloaded.name == "Morning oats")
    #expect(reloaded.orderedComponents.first?.quantity == 120)
    #expect(
      reloaded.orderedComponents.map { $0.food?.uuid } == draft.components.map { $0.food.uuid })
  }

  @Test func problemCopyFollowsTheRules() {
    let problems: [LibraryDraftProblem] = [
      .emptyName, .noComponents, .invalidAmount(foodName: "Oats"), .invalidYield,
    ]
    for problem in problems {
      #expect(!problem.message.isEmpty)
      #expect(FoodCopyRules.violations(problem.message).isEmpty, "\(problem.message)")
    }
  }
}

extension MealDraft {
  /// A named draft with no components, for the "no foods" case.
  fileprivate func validatedNamed(_ locale: Locale) throws(LibraryDraftProblem) {
    var copy = self
    copy.name = "Empty"
    _ = try copy.validated(locale: locale)
  }
}

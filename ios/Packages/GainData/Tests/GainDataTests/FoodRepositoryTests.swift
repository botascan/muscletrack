import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("FoodRepository")
@MainActor
struct FoodRepositoryTests {
  let macros = Macros(kcal: 100, protein: 10, carbs: 10, fat: 2)

  @Test func createTrimsAndStores() throws {
    let env = try CoreEnv(seed: false)
    let repo = FoodRepository(context: env.context)
    let food = try repo.create(
      name: "  Skyr  ", macros: macros, basis: .per100g, unitName: " g ", origin: .barcode)
    #expect(food.name == "Skyr" && food.unitName == "g" && food.origin == .barcode)
    #expect(repo.food(uuid: food.uuid)?.persistentModelID == food.persistentModelID)
    #expect(!env.context.hasChanges)
  }

  @Test func createDefaultsPer100gUnitToGrams() throws {
    let env = try CoreEnv(seed: false)
    let food = try FoodRepository(context: env.context).create(
      name: "Yoghurt", macros: macros, basis: .per100g, unitName: "")
    #expect(food.unitName == "g")
  }

  @Test func createRejectsInvalidInput() throws {
    let env = try CoreEnv(seed: false)
    let repo = FoodRepository(context: env.context)
    #expect(throws: LibraryError.emptyName) {
      try repo.create(name: "   ", macros: macros, basis: .per100g, unitName: "g")
    }
    for bad in [
      Macros(kcal: -1, protein: 0, carbs: 0, fat: 0),
      Macros(kcal: 1, protein: .nan, carbs: 0, fat: 0),
      Macros(kcal: 1, protein: 0, carbs: .infinity, fat: 0),
      Macros(kcal: 1, protein: 0, carbs: 0, fat: -0.1),
    ] {
      #expect(throws: LibraryError.invalidMacros) {
        try repo.create(name: "Bad", macros: bad, basis: .per100g, unitName: "g")
      }
    }
    #expect(throws: LibraryError.missingUnitName) {
      try repo.create(name: "Bar", macros: macros, basis: .perUnit, unitName: "  ")
    }
    #expect(throws: LibraryError.invalidGramsPerUnit) {
      try repo.create(
        name: "Bar", macros: macros, basis: .perUnit, unitName: "bar", gramsPerUnit: 0)
    }
    #expect(try env.count(Food.self) == 0)
  }

  @Test func zeroMacrosAreAllowed() throws {
    let env = try CoreEnv(seed: false)
    let water = try FoodRepository(context: env.context).create(
      name: "Water", macros: .zero, basis: .per100g, unitName: "g")
    #expect(water.kcal == 0)
  }

  @Test func namesAreUniqueCaseInsensitively() throws {
    let env = try CoreEnv(seed: false)
    let repo = FoodRepository(context: env.context)
    let first = try repo.create(name: "Oat Milk", macros: macros, basis: .per100g, unitName: "g")
    #expect(throws: LibraryError.duplicateName) {
      try repo.create(name: " oat milk ", macros: macros, basis: .per100g, unitName: "g")
    }
    // An archived food's name can be used again.
    let meal = try MealRepository(context: env.context).create(
      name: "Shake", components: [(first, 200)])
    try repo.remove(first)
    #expect(first.archived)
    let second = try repo.create(name: "Oat milk", macros: macros, basis: .per100g, unitName: "g")
    #expect(!second.archived)
    #expect(meal.orderedComponents.first?.food?.persistentModelID == first.persistentModelID)
  }

  @Test func saveValidatesEditsAndKeepsThemPending() throws {
    let env = try CoreEnv(seed: false)
    let repo = FoodRepository(context: env.context)
    try repo.create(name: "Rice", macros: macros, basis: .per100g, unitName: "g")
    let pasta = try repo.create(name: "Pasta", macros: macros, basis: .per100g, unitName: "g")
    pasta.name = "RICE"
    #expect(throws: LibraryError.duplicateName) { try repo.save() }
    pasta.name = " Pasta (dry) "
    pasta.kcal = 360
    try repo.save()
    #expect(pasta.name == "Pasta (dry)")
    #expect(!env.context.hasChanges)
    pasta.protein = -1
    #expect(throws: LibraryError.invalidMacros) { try repo.save() }
  }

  @Test func listsSortByNameAndHideArchived() throws {
    let env = try CoreEnv(seed: false)
    let repo = FoodRepository(context: env.context)
    let zucchini = try repo.create(name: "zucchini", macros: macros, basis: .per100g, unitName: "g")
    try repo.create(name: "Apple", macros: macros, basis: .per100g, unitName: "g")
    try repo.create(name: "banana", macros: macros, basis: .per100g, unitName: "g")
    #expect(repo.all().map(\.name) == ["Apple", "banana", "zucchini"])
    zucchini.archived = true
    try repo.save()
    #expect(repo.all().map(\.name) == ["Apple", "banana"])
    #expect(repo.all(includeArchived: true).count == 3)
  }

  @Test func searchIgnoresCaseAndDiacritics() throws {
    let env = try CoreEnv()
    let repo = FoodRepository(context: env.context)
    try repo.create(name: "Crème fraîche", macros: macros, basis: .per100g, unitName: "g")
    #expect(repo.search("creme").map(\.name) == ["Crème fraîche"])
    #expect(repo.search("GOUDA").map(\.name) == ["Cheese (Gouda)"])
    #expect(
      repo.search("  ground ").map(\.name) == [
        "Ground beef (10% fat, cooked)", "Ground turkey (cooked)",
      ])
    #expect(repo.search("").count == 17)
    env.food("Honey").archived = true
    try repo.save()
    #expect(repo.search("honey").isEmpty)
  }

  @Test func recentsAreFoodsLoggedOnTheirOwnNewestFirst() throws {
    let env = try CoreEnv()
    let repo = FoodRepository(context: env.context)
    for (minute, name) in ["Banana", "Egg", "Honey", "Banana"].enumerated() {
      let service = LogService(
        context: env.context, clock: FixedClock(CoreEnv.date(CoreEnv.today, 9, minute)),
        calendar: CoreEnv.calendar)
      try service.logFood(env.food(name), quantity: 1, on: CoreEnv.today)
    }
    #expect(repo.recents().map(\.name) == ["Banana", "Honey", "Egg"])
    #expect(repo.recents(limit: 2).map(\.name) == ["Banana", "Honey"])
    #expect(repo.recents(limit: 0).isEmpty)
  }

  @Test func favouritesByName() throws {
    let env = try CoreEnv()
    let repo = FoodRepository(context: env.context)
    env.food("Oats (dry)").favourite = true
    env.food("Honey").favourite = true
    try repo.save()
    #expect(repo.favourites().map(\.name) == ["Honey", "Oats (dry)"])
  }

  /// C6/D6: a meal or recipe stores quantities in the food's basis (grams or units), so the
  /// basis of a food in use cannot change. A food used by nothing but the log can.
  @Test func basisOfAFoodInUseCannotChange() throws {
    let env = try CoreEnv()
    let repo = FoodRepository(context: env.context)
    let oats = env.food("Oats (dry)")  // in a starter meal
    #expect(repo.isInUse(oats))
    oats.basis = .perUnit
    oats.unitName = "bowl"
    #expect(throws: LibraryError.basisInUse) { try repo.save() }
    oats.basis = .per100g
    oats.unitName = "g"
    oats.kcal = 380
    try repo.save()
    #expect(oats.kcal == 380)

    let veg = env.food("Frozen mixed vegetables")
    try RecipeRepository(context: env.context).save(
      name: "Veg mix", ingredients: [(veg, 500)], cookedGrams: 450, servings: nil)
    veg.basis = .perUnit
    veg.unitName = "bag"
    #expect(throws: LibraryError.basisInUse) { try repo.save() }
    env.context.rollback()

    let rice = try repo.create(name: "Rice cake", macros: macros, basis: .per100g, unitName: "g")
    #expect(!repo.isInUse(rice))
    rice.basis = .perUnit
    rice.unitName = "cake"
    try repo.save()
    #expect(rice.basis == .perUnit)
  }

  @Test func removeArchivesFoodsInUseAndDeletesTheRest() throws {
    let env = try CoreEnv()
    let repo = FoodRepository(context: env.context)
    // Used by a starter meal.
    let oats = env.food("Oats (dry)")
    try repo.remove(oats)
    #expect(oats.archived && repo.food(uuid: oats.uuid) != nil)
    // Used only as a recipe ingredient.
    let veg = env.food("Frozen mixed vegetables")
    try RecipeRepository(context: env.context).save(
      name: "Veg mix", ingredients: [(veg, 500)], cookedGrams: 450, servings: nil)
    try repo.remove(veg)
    #expect(veg.archived)
    // Used by nothing but the log.
    let turkey = env.food("Ground turkey (cooked)")
    let turkeyID = turkey.uuid
    let entry = try env.service.logFood(turkey, quantity: 150, on: CoreEnv.today)
    try repo.remove(turkey)
    #expect(repo.food(uuid: turkeyID) == nil)
    #expect(entry.food == nil && entry.foodName == "Ground turkey (cooked)" && entry.kcal == 304.5)
    #expect(try env.count(LogEntry.self) == 1)
  }
}

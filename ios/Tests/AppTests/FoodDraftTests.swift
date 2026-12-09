import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// Copy rules every feature string must follow (02 §10, 06).
enum FoodCopyRules {
  static let bannedWords: Set<String> = [
    "fail", "failed", "missed", "bad", "cheat", "earn", "earned", "skinny", "huge",
  ]
  static let bannedPhrases = ["behind schedule", "you broke", "burn it off"]

  static func violations(_ text: String) -> [String] {
    let lower = text.lowercased()
    let words = Set(lower.split { !$0.isLetter }.map(String.init))
    var found = Array(bannedWords.intersection(words))
    found += bannedPhrases.filter { lower.contains($0) }
    if text.filter({ $0 == "!" }).count > 1 { found.append("!") }
    return found
  }
}

@MainActor
struct FoodDecimalTests {
  let us = Locale(identifier: "en_US")
  let de = Locale(identifier: "de_DE")

  @Test func readsBothDecimalSeparators() {
    #expect(FoodDecimal.parse("70.5", locale: us) == 70.5)
    #expect(FoodDecimal.parse("70,5", locale: us) == 70.5)
    #expect(FoodDecimal.parse("70,5", locale: de) == 70.5)
    #expect(FoodDecimal.parse("70.5", locale: de) == 70.5)
    #expect(FoodDecimal.parse(" 12 ", locale: us) == 12)
  }

  @Test func threeDigitTailsFollowTheLocale() {
    #expect(FoodDecimal.parse("1,200", locale: us) == 1200)
    #expect(FoodDecimal.parse("1.200", locale: de) == 1200)
    #expect(FoodDecimal.parse("1.200", locale: us) == 1.2)
    #expect(FoodDecimal.parse("1,234.5", locale: us) == 1234.5)
    #expect(FoodDecimal.parse("1.234,5", locale: de) == 1234.5)
    #expect(FoodDecimal.parse("1,000,000", locale: us) == 1_000_000)
  }

  @Test func rejectsWhatIsNotANumber() {
    #expect(FoodDecimal.parse("", locale: us) == nil)
    #expect(FoodDecimal.parse("abc", locale: us) == nil)
    #expect(FoodDecimal.parse("-3", locale: us) == nil)
    #expect(FoodDecimal.parse("12g", locale: us) == nil)
    #expect(FoodDecimal.parse(".", locale: us) == nil)
  }

  @Test func formatsForEditing() {
    #expect(FoodDecimal.text(389, locale: us) == "389")
    #expect(FoodDecimal.text(16.9, locale: us) == "16.9")
    #expect(FoodDecimal.text(1.234, locale: us) == "1.23")
    #expect(FoodDecimal.text(16.9, locale: de) == "16,9")
    #expect(FoodDecimal.text(nil, locale: us) == "")
  }
}

@MainActor
struct FoodDraftTests {
  let us = Locale(identifier: "en_US")

  private func draft(
    name: String = "Test shake", kcal: String = "120", protein: String = "20",
    carbs: String = "5", fat: String = "2"
  ) -> FoodDraft {
    var draft = FoodDraft()
    draft.name = name
    draft.kcal = kcal
    draft.protein = protein
    draft.carbs = carbs
    draft.fat = fat
    return draft
  }

  @Test func validDraftGivesTrimmedValues() throws {
    var d = draft(name: "  Test shake  ")
    d.isLiquid = true
    d.maxPortion = "500"
    d.categories = ["Dairy", "dairy", " "]
    let values = try d.validated(locale: us)
    #expect(values.name == "Test shake")
    #expect(values.basis == .per100g)
    #expect(values.unitName == "g")
    #expect(values.gramsPerUnit == nil)
    #expect(values.macros == Macros(kcal: 120, protein: 20, carbs: 5, fat: 2))
    #expect(values.isLiquid)
    #expect(values.maxPortion == 500)
    #expect(values.categories == ["dairy"])
  }

  @Test func emptyMacrosCountAsZeroButEnergyIsNeeded() throws {
    let values = try draft(protein: "", carbs: "", fat: "").validated(locale: us)
    #expect(values.macros == Macros(kcal: 120, protein: 0, carbs: 0, fat: 0))
    #expect(throws: FoodDraft.Problem.missingEnergy) { try draft(kcal: " ").validated(locale: us) }
  }

  @Test func problemsAreFoundBeforeTheRepository() {
    #expect(throws: FoodDraft.Problem.emptyName) { try draft(name: "  ").validated(locale: us) }
    #expect(throws: FoodDraft.Problem.unreadableNumber(.protein)) {
      try draft(protein: "lots").validated(locale: us)
    }
    var unit = draft()
    unit.basis = .perUnit
    #expect(throws: FoodDraft.Problem.missingUnitName) { try unit.validated(locale: us) }
    unit.unitName = "egg"
    unit.gramsPerUnit = "0"
    #expect(throws: FoodDraft.Problem.invalidGramsPerUnit) { try unit.validated(locale: us) }
    unit.gramsPerUnit = "50"
    unit.maxPortion = "-1"
    #expect(throws: FoodDraft.Problem.invalidMaxPortion) { try unit.validated(locale: us) }
  }

  @Test func perUnitFoodsKeepTheirUnit() throws {
    var d = draft()
    d.basis = .perUnit
    d.unitName = " egg "
    d.gramsPerUnit = "50"
    let values = try d.validated(locale: us)
    #expect(values.unitName == "egg")
    #expect(values.gramsPerUnit == 50)
  }

  @Test func atwaterNoteOnlyWhenTheLabelDisagrees() throws {
    // Oats: 389 kcal, 16.9 P, 66.3 C, 6.9 F gives 394.9 kcal: within 15 %.
    #expect(
      draft(kcal: "389", protein: "16.9", carbs: "66.3", fat: "6.9").atwaterMismatch(locale: us)
        == nil)
    // 100 kcal against 80 kcal from macros: 25 % apart.
    let mismatch = try #require(
      draft(kcal: "100", protein: "10", carbs: "10", fat: "0").atwaterMismatch(locale: us))
    #expect(mismatch.entered == 100)
    #expect(mismatch.computed == 80)
    // Only once all four numbers are there.
    #expect(
      draft(kcal: "100", protein: "10", carbs: "", fat: "").atwaterMismatch(locale: us) == nil)
    // Energy without any macros.
    #expect(
      draft(kcal: "50", protein: "0", carbs: "0", fat: "0").atwaterMismatch(locale: us) != nil)
    #expect(draft(kcal: "0", protein: "0", carbs: "0", fat: "0").atwaterMismatch(locale: us) == nil)
  }

  @Test func categoriesAreNormalisedOnce() {
    var d = FoodDraft()
    d.addCategory("  Dairy ")
    d.addCategory("dairy")
    d.addCategory("gluten")
    #expect(d.categories == ["dairy", "gluten"])
    d.setCategory("dairy", enabled: false)
    #expect(d.categories == ["gluten"])
  }

  @Test func draftRoundTripsAStoredFood() throws {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing"]))
    let food = try #require(FoodRepository(context: model.context).all().first)
    let values = try FoodDraft(food: food, locale: us).validated(locale: us)
    #expect(values.name == food.name)
    #expect(values.basis == food.basis)
    #expect(abs(values.macros.kcal - food.kcal) < 0.01)
    #expect(values.isLiquid == food.isLiquid)
    #expect(values.categories == food.categories.sorted())
  }

  @Test func createAndEditThroughTheRepository() throws {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing"]))
    let repository = FoodRepository(context: model.context)
    var d = draft()
    d.isTopper = true
    d.favourite = true
    d.neverSuggest = true
    let values = try d.validated(locale: us)
    let food = try repository.create(
      name: values.name, macros: values.macros, basis: values.basis, unitName: values.unitName,
      gramsPerUnit: values.gramsPerUnit)
    values.applyDetails(to: food)
    try repository.save()
    #expect(repository.favourites().contains { $0.uuid == food.uuid })
    #expect(food.isTopper && food.neverSuggest)

    // A duplicate name is refused, and the shared context is rolled back.
    let other = try #require(repository.all().first { $0.uuid != food.uuid })
    let oldName = other.name
    var edit = FoodDraft(food: other, locale: us)
    edit.name = "test SHAKE"
    try edit.validated(locale: us).apply(to: other)
    #expect(throws: LibraryError.duplicateName) { try repository.save() }
    model.context.rollback()
    #expect(other.name == oldName)
    #expect(FoodLibraryCopy.message(for: LibraryError.duplicateName).contains("already"))
  }

  @Test func removingAFoodKeepsPastEntries() throws {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing"]))
    let repository = FoodRepository(context: model.context)
    let food = try repository.create(
      name: "Short-lived", macros: Macros(kcal: 200, protein: 10, carbs: 20, fat: 5),
      basis: .per100g, unitName: "g")
    let entry = try model.logService.logFood(food, quantity: 150, on: model.today())
    try repository.remove(food)
    #expect(!repository.all().contains { $0.name == "Short-lived" })
    let entries = JournalRepository(context: model.context).entries(on: model.today())
    #expect(
      entries.contains { $0.uuid == entry.uuid && $0.foodName == "Short-lived" && $0.kcal == 300 })
  }

  /// A food that a meal or recipe uses keeps its basis: the editor locks the picker, says why,
  /// and the draft refuses a changed basis before the repository does (C6).
  @Test func aFoodInUseKeepsItsBasis() throws {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
    let repository = FoodRepository(context: model.context)
    let used = try #require(
      MealRepository(context: model.context).all().lazy.flatMap(\.orderedComponents)
        .compactMap(\.food).first)
    #expect(repository.isInUse(used))
    var locked = FoodDraft(food: used, inUse: repository.isInUse(used), locale: us)
    #expect(locked.isBasisLocked)
    locked.name = used.name + " (edited)"
    #expect(try locked.validated(locale: us).basis == used.basis)
    locked.basis = used.basis == .per100g ? .perUnit : .per100g
    locked.unitName = "piece"
    #expect(throws: FoodDraft.Problem.basisInUse) { try locked.validated(locale: us) }
    #expect(
      FoodDraft.Problem.basisInUse.message == FoodLibraryCopy.message(for: LibraryError.basisInUse))

    let free = try repository.create(
      name: "Unused food", macros: Macros(kcal: 100, protein: 5, carbs: 10, fat: 2),
      basis: .per100g, unitName: "g")
    var open = FoodDraft(food: free, inUse: repository.isInUse(free), locale: us)
    #expect(!open.isBasisLocked)
    open.basis = .perUnit
    open.unitName = "bar"
    #expect(try open.validated(locale: us).basis == .perUnit)

    let note = FoodDraft.basisLockedNote
    #expect(!note.isEmpty)
    #expect(FoodCopyRules.violations(note).isEmpty)
  }

  /// Unit symbols come from Foundation's measurement formatting (S12).
  @Test func unitSymbolsAreLocalised() {
    #expect(FoodUnitText.grams(us) == "g")
    #expect(FoodUnitText.kcal(us) == "kcal")
    #expect(FoodUnitText.weight(.metric, locale: us) == "kg")
    #expect(FoodUnitText.weight(.imperial, locale: us) == "lb")
    #expect(!FoodUnitText.grams(Locale(identifier: "ru_RU")).isEmpty)
    #expect(FoodUnitText.grams(Locale(identifier: "ru_RU")) != "g")
  }

  @Test func libraryCopyFollowsTheRules() {
    let errors: [LibraryError] = [
      .emptyName, .duplicateName, .invalidMacros, .missingUnitName, .invalidGramsPerUnit,
      .invalidQuantity, .noIngredients, .invalidYield, .invalidTargets, .basisInUse,
    ]
    let problems: [FoodDraft.Problem] = [
      .emptyName, .missingEnergy, .unreadableNumber(.kcal), .unreadableNumber(.fat),
      .missingUnitName, .invalidGramsPerUnit, .invalidMaxPortion, .basisInUse,
    ]
    let texts =
      errors.map { FoodLibraryCopy.message(for: $0) } + problems.map(\.message)
      + [FoodLibraryCopy.message(for: CocoaError(.fileNoSuchFile))]
    for text in texts {
      #expect(!text.isEmpty)
      #expect(FoodCopyRules.violations(text).isEmpty, "\(text)")
    }
  }
}

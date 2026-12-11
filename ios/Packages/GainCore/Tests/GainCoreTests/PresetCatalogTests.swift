import Foundation
import Testing

@testable import GainCore

/// The preset library is data, so these tests are its proofreading: every row must be internally
/// consistent, every reference must resolve, and the diet traits must agree with the food names.
@Suite("Preset catalog")
struct PresetCatalogTests {
  // MARK: Structure

  @Test func namesAndIdsAreUnique() {
    let foodNames = PresetCatalog.allFoods.map(\.name)
    #expect(Set(foodNames).count == foodNames.count)
    let mealIDs = PresetCatalog.allMeals.map(\.id)
    #expect(Set(mealIDs).count == mealIDs.count)
    let mealNames = PresetCatalog.allMeals.map { $0.name.lowercased() }
    #expect(Set(mealNames).count == mealNames.count)
    let batchIDs = PresetCatalog.allBatches.map(\.id)
    #expect(Set(batchIDs).count == batchIDs.count)
    // A batch makes a food named after it, so its name must not clash with a food.
    let batchNames = PresetCatalog.allBatches.map { $0.name.lowercased() }
    #expect(Set(batchNames).count == batchNames.count)
    #expect(Set(batchNames).isDisjoint(with: Set(foodNames.map { $0.lowercased() })))
  }

  @Test func libraryIsMuchBiggerThanTheStarterSet() {
    #expect(PresetCatalog.allFoods.count >= 100)
    #expect(PresetCatalog.allMeals.count >= 60)
    #expect(PresetCatalog.allBatches.count >= 18)
    for slot in MealSlot.allCases {
      #expect(PresetCatalog.allMeals.filter { $0.slot == slot }.count >= 8, "\(slot)")
    }
  }

  @Test func everyComponentResolvesToAFoodWithAValidQuantity() {
    let lists =
      PresetCatalog.allMeals.map { ($0.id, $0.components) }
      + PresetCatalog.allBatches.map { ($0.id, $0.components) }
    for (id, components) in lists {
      #expect(!components.isEmpty, "\(id)")
      for part in components {
        let food = PresetCatalog.food(named: part.food)
        #expect(food != nil, "\(id): unknown food \(part.food)")
        #expect(part.quantity > 0 && part.quantity.isFinite, "\(id): \(part.food)")
        if food?.basis == .perUnit {
          #expect(part.quantity == part.quantity.rounded(), "\(id): \(part.food) count")
        }
      }
    }
  }

  @Test func mealPortionsAreSensible() {
    for meal in PresetCatalog.allMeals {
      for part in meal.components {
        guard let food = PresetCatalog.food(named: part.food) else { continue }
        #expect(
          part.quantity <= food.maxPortion * 1.5,
          "\(meal.id): \(part.quantity) of \(food.name) is far above its usual portion")
      }
    }
  }

  // MARK: Food values

  @Test func foodEnergyMatchesItsMacros() {
    for food in PresetCatalog.allFoods {
      let m = food.macros
      let atwater = 4 * m.protein + 4 * m.carbs + 9 * m.fat
      let tolerance = max(10, 0.15 * atwater)
      #expect(
        abs(m.kcal - atwater) <= tolerance,
        "\(food.name): \(m.kcal) kcal but macros give \(atwater)")
    }
  }

  @Test func foodValuesAreWithinPhysicalLimits() {
    for food in PresetCatalog.allFoods {
      let m = food.macros
      #expect([m.kcal, m.protein, m.carbs, m.fat].allSatisfy { $0 >= 0 && $0.isFinite })
      let basisGrams = food.basis == .per100g ? 100 : (food.gramsPerUnit ?? 0)
      #expect(basisGrams > 0, "\(food.name) has no weight")
      let macroGrams = m.protein + m.carbs + m.fat
      #expect(macroGrams <= basisGrams + 0.001, "\(food.name) macros exceed weight")
      #expect(food.maxPortion > 0)
      if food.basis == .perUnit {
        #expect(food.gramsPerUnit != nil && !food.unitName.isEmpty && food.unitName != "g")
      } else {
        #expect(food.gramsPerUnit == nil && food.unitName == "g")
      }
    }
  }

  // MARK: Meal values

  @Test func mealEnergyFitsItsSlot() {
    let ranges: [MealSlot: ClosedRange<Double>] = [
      .breakfast: 400...950, .lunch: 500...1050, .snack: 200...650, .dinner: 600...1150,
      .eveningSnack: 150...550,
    ]
    for meal in PresetCatalog.allMeals {
      let kcal = meal.macros.kcal
      #expect(ranges[meal.slot]?.contains(kcal) == true, "\(meal.id): \(Int(kcal)) kcal")
    }
  }

  @Test func mealsHaveUsefulProtein() {
    for meal in PresetCatalog.allMeals where meal.slot != .snack && meal.slot != .eveningSnack {
      #expect(meal.macros.protein >= 15, "\(meal.id): \(Int(meal.macros.protein)) g protein")
    }
  }

  @Test func batchResultsAreSensible() {
    for batch in PresetCatalog.allBatches {
      let result = PresetCatalog.resultMacros(of: batch)
      switch batch.yield {
      case .cookedFraction(let fraction):
        #expect((0.7...1.05).contains(fraction), "\(batch.id)")
        let grams = PresetCatalog.cookedGrams(of: batch)
        #expect((grams ?? 0) >= 800, "\(batch.id): too small to be a batch")
        // Per 100 g of a cooked dish.
        #expect((60...320).contains(result.kcal), "\(batch.id): \(Int(result.kcal)) kcal/100 g")
        #expect(result.protein >= 4, "\(batch.id)")
      case .servings(let servings):
        #expect(servings >= 4, "\(batch.id)")
        // Per serving.
        #expect((150...800).contains(result.kcal), "\(batch.id): \(Int(result.kcal)) kcal/serving")
      }
    }
  }

  // MARK: Traits

  /// A trait is never written by hand for a meal; this checks the foods' own traits against
  /// their names, so a food can't silently lose a trait.
  @Test func traitsAgreeWithFoodNames() {
    let keywords: [(FoodTrait, [String])] = [
      (.meat, ["beef", "steak", "lamb"]),
      (.poultry, ["chicken", "turkey"]),
      (.pork, ["pork", "ham ", "bacon"]),
      (.fish, ["salmon", "tuna", "cod", "sardine"]),
      (.shellfish, ["shrimp"]),
      (.egg, ["egg"]),
      (
        .dairy,
        [
          "yogurt", "cheese", "cheddar", "mozzarella", "parmesan", "feta", "quark", "gouda",
          "cottage", "ricotta", "chocolate",
        ]
      ),
      (.honey, ["honey"]),
      (
        .gluten,
        [
          "bread", "pasta", "couscous", "tortilla wrap", "pita", "bagel", "granola", "oat",
          "soy sauce", "bulgur",
        ]
      ),
      (.peanut, ["peanut"]),
      (.treenut, ["almond", "walnut", "cashew"]),
      (.soy, ["tofu", "tempeh", "edamame", "soy"]),
      (.sesame, ["hummus", "tahini"]),
    ]
    for food in PresetCatalog.allFoods {
      let name = food.name.lowercased() + " "
      for (trait, words) in keywords where words.contains(where: { name.contains($0) }) {
        #expect(food.traits.contains(trait), "\(food.name) should carry \(trait.rawValue)")
      }
    }
    for food in PresetCatalog.allFoods where food.name.lowercased().hasPrefix("milk (") {
      #expect(food.traits.contains(.dairy), "\(food.name)")
    }
    #expect(PresetCatalog.food(named: "Butter")?.traits == [.dairy])
    #expect(PresetCatalog.food(named: "Egg")?.traits == [.egg])
  }

  @Test func plantBasedMealsContainNoAnimalFoods() {
    let animal = DietaryRestriction.vegan.excludedTraits
    let vegan = PresetCatalog.allMeals.filter { $0.isAllowed(excluding: animal) }
    #expect(vegan.count >= 12)
    for meal in vegan {
      for part in meal.components {
        let name = part.food.lowercased()
        let animalWords = [
          "chicken", "beef", "pork", "ham", "turkey", "salmon", "tuna", "cod", "shrimp", "egg",
          "cheese", "cheddar", "yogurt", "quark", "honey", "cottage", "bacon", "lamb", "ricotta",
        ]
        for word in animalWords {
          #expect(!name.contains(word), "\(meal.id): \(part.food)")
        }
        #expect(name != "butter" && !name.hasPrefix("milk ("), "\(meal.id): \(part.food)")
      }
    }
  }

  // MARK: Coverage under restrictions

  /// Every single restriction, and every pair of them, still leaves at least one meal in each
  /// slot, so nobody gets an empty offer.
  @Test func everyRestrictionStillLeavesMealsInEverySlot() {
    let all = DietaryRestriction.allCases
    var combinations: [Set<DietaryRestriction>] = all.map { [$0] }
    for (i, a) in all.enumerated() {
      for b in all[(i + 1)...] { combinations.append([a, b]) }
    }
    for combo in combinations {
      let excluded = combo.reduce(into: Set<FoodTrait>()) { $0.formUnion($1.excludedTraits) }
      let allowed = PresetPlanner.allowedMeals(excluding: excluded)
      for slot in MealSlot.allCases {
        #expect(
          allowed.contains { $0.slot == slot }, "\(combo.map(\.rawValue).sorted()) has no \(slot)")
      }
    }
  }

  @Test func singleRestrictionsLeaveAGoodChoice() {
    for restriction in DietaryRestriction.allCases {
      let allowed = PresetPlanner.allowedMeals(excluding: restriction.excludedTraits)
      for slot in MealSlot.allCases {
        #expect(
          allowed.filter { $0.slot == slot }.count >= 3, "\(restriction.rawValue) \(slot)")
      }
    }
  }
}

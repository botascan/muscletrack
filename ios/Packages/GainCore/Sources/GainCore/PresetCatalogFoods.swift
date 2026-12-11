import Foundation

// The preset food library: typical reference values for plain ingredients, per 100 g (cooked,
// where the name says so) or per unit. Rounded generic values, not brands; the app says so
// and the user can edit any food. Rows were compared with USDA FoodData Central (docs/ios/
// 08-method.md lists the entry for each and what differs). Carbs follow USDA and include fibre.
// `PresetCatalogTests` checks every row for energy that is consistent with its macros (Atwater
// factors) and for sensible portions.
//
// The first 16 rows repeat `Seeder.foods` exactly (parity is tested in GainData), with traits.

extension PresetCatalog {
  private static func per100(
    _ name: String, _ kcal: Double, _ protein: Double, _ carbs: Double, _ fat: Double,
    max: Double, liquid: Bool = false, topper: Bool = false,
    traits: Set<FoodTrait> = [], ingredient: FavouriteIngredient? = nil
  ) -> PresetFood {
    PresetFood(
      name: name, macros: Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat),
      basis: .per100g, unitName: "g", isLiquid: liquid, isTopper: topper, maxPortion: max,
      traits: traits, ingredient: ingredient)
  }

  private static func unit(
    _ name: String, _ kcal: Double, _ protein: Double, _ carbs: Double, _ fat: Double,
    unit: String, grams: Double, max: Double, topper: Bool = false,
    traits: Set<FoodTrait> = [], ingredient: FavouriteIngredient? = nil
  ) -> PresetFood {
    PresetFood(
      name: name, macros: Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat),
      basis: .perUnit, unitName: unit, gramsPerUnit: grams, isTopper: topper, maxPortion: max,
      traits: traits, ingredient: ingredient)
  }

  static let foods: [PresetFood] =
    starterFoods + proteinFoods + dairyFoods + grainFoods + produceFoods + fatFoods

  /// The prototype's 16 starter foods.
  private static let starterFoods: [PresetFood] = [
    per100("Oats (dry)", 375, 13, 60, 7, max: 100, traits: [.gluten], ingredient: .oats),
    per100(
      "Milk (full fat)", 64, 3.3, 4.8, 3.6, max: 500, liquid: true, traits: [.dairy]),
    per100("Banana", 89, 1.1, 23, 0.3, max: 240, ingredient: .banana),
    per100(
      "Peanut butter", 588, 25, 20, 50, max: 32, topper: true, traits: [.peanut],
      ingredient: .nuts),
    per100("Rice (cooked)", 130, 2.7, 28, 0.3, max: 250, ingredient: .rice),
    per100(
      "Ground beef (10% fat, cooked)", 217, 26, 0, 12, max: 200, traits: [.meat],
      ingredient: .beef),
    per100(
      "Ground turkey (cooked)", 203, 27.4, 0, 10.4, max: 200, traits: [.poultry],
      ingredient: .turkey),
    per100(
      "Quark (low fat)", 67, 12, 4, 0.3, max: 250, traits: [.dairy], ingredient: .yogurt),
    unit(
      "Egg", 78, 6.5, 0.5, 5.5, unit: "egg", grams: 50, max: 3, traits: [.egg], ingredient: .eggs),
    per100("Potatoes (boiled)", 87, 1.9, 20, 0.1, max: 300, ingredient: .potatoes),
    per100(
      "Canned tuna (in water, drained)", 116, 26, 0, 1, max: 150, traits: [.fish],
      ingredient: .tuna),
    unit(
      "Bread slice", 80, 3, 14, 1, unit: "slice", grams: 35, max: 3, traits: [.gluten],
      ingredient: .bread),
    per100(
      "Cheese (Gouda)", 356, 25, 2, 28, max: 40, topper: true, traits: [.dairy],
      ingredient: .cheese),
    per100("Honey", 304, 0.3, 82, 0, max: 30, topper: true, traits: [.honey]),
    per100("Frozen mixed vegetables", 65, 2.6, 11, 0.5, max: 200),
    unit("Rapeseed oil", 124, 0, 0, 14, unit: "tbsp", grams: 14, max: 2, topper: true),
  ]

  private static let proteinFoods: [PresetFood] = [
    per100(
      "Chicken breast (cooked)", 165, 31, 0, 3.6, max: 250, traits: [.poultry],
      ingredient: .chicken),
    per100(
      "Chicken thigh (cooked, skinless)", 179, 24.8, 0, 8.2, max: 250, traits: [.poultry],
      ingredient: .chicken),
    per100(
      "Turkey breast (cooked)", 147, 30, 0, 2.1, max: 200, traits: [.poultry],
      ingredient: .turkey),
    per100(
      "Beef steak (lean, cooked)", 190, 30, 0, 7.5, max: 250, traits: [.meat], ingredient: .beef),
    per100(
      "Pork loin (cooked)", 200, 28, 0, 9, max: 250, traits: [.pork], ingredient: .pork),
    per100(
      "Ham (lean, sliced)", 107, 17, 0.7, 4, max: 100, traits: [.pork], ingredient: .pork),
    per100("Bacon (cooked)", 468, 34, 1.7, 35, max: 60, traits: [.pork], ingredient: .pork),
    per100("Lamb leg (cooked, lean)", 191, 28, 0, 7.7, max: 250, traits: [.meat]),
    per100(
      "Salmon (cooked)", 206, 22, 0, 12, max: 220, traits: [.fish], ingredient: .salmon),
    per100(
      "Smoked salmon", 117, 18, 0, 4.3, max: 100, traits: [.fish], ingredient: .salmon),
    per100(
      "White fish, cod (cooked)", 105, 23, 0, 0.9, max: 250, traits: [.fish],
      ingredient: .whiteFish),
    per100("Sardines (canned, drained)", 208, 25, 0, 11, max: 120, traits: [.fish]),
    per100(
      "Shrimp (cooked)", 99, 24, 0.2, 0.3, max: 200, traits: [.shellfish], ingredient: .shrimp),
    per100("Tofu (firm)", 144, 17, 3, 9, max: 250, traits: [.soy], ingredient: .tofu),
    per100("Tempeh", 192, 20, 7.6, 11, max: 200, traits: [.soy], ingredient: .tofu),
    per100("Edamame (cooked)", 121, 12, 9, 5, max: 150, traits: [.soy], ingredient: .beans),
    per100("Lentils (cooked)", 116, 9, 20, 0.4, max: 300, ingredient: .beans),
    per100("Chickpeas (cooked)", 164, 8.9, 27, 2.6, max: 250, ingredient: .beans),
    per100("Black beans (cooked)", 132, 8.9, 24, 0.5, max: 250, ingredient: .beans),
    per100("Kidney beans (cooked)", 127, 8.7, 23, 0.5, max: 250, ingredient: .beans),
    per100("Hummus", 237, 7.8, 15, 18, max: 120, traits: [.sesame], ingredient: .beans),
  ]

  private static let dairyFoods: [PresetFood] = [
    per100(
      "Greek yogurt (plain, low fat)", 73, 10, 4, 2, max: 300, traits: [.dairy],
      ingredient: .yogurt),
    per100(
      "Cottage cheese (low fat)", 72, 12.4, 2.7, 1, max: 300, traits: [.dairy],
      ingredient: .yogurt),
    per100(
      "Milk (semi-skimmed)", 46, 3.4, 4.8, 1.5, max: 500, liquid: true, traits: [.dairy]),
    per100(
      "Soy milk (unsweetened)", 33, 3.3, 1.6, 1.8, max: 500, liquid: true, traits: [.soy]),
    per100(
      "Oat drink", 45, 0.7, 5.4, 2.3, max: 500, liquid: true, traits: [.gluten]),
    per100(
      "Cheddar cheese", 403, 23, 3.4, 33, max: 50, topper: true, traits: [.dairy],
      ingredient: .cheese),
    per100(
      "Mozzarella (part-skim)", 254, 24, 2.8, 16, max: 100, traits: [.dairy], ingredient: .cheese),
    per100(
      "Feta cheese", 264, 14, 4, 21, max: 60, topper: true, traits: [.dairy], ingredient: .cheese),
    per100(
      "Parmesan", 392, 36, 3.2, 25, max: 20, topper: true, traits: [.dairy], ingredient: .cheese),
    per100("Ricotta", 150, 7.5, 7.3, 10, max: 150, traits: [.dairy], ingredient: .cheese),
  ]

  private static let grainFoods: [PresetFood] = [
    per100("Brown rice (cooked)", 123, 2.7, 25.6, 1, max: 250, ingredient: .rice),
    per100(
      "Pasta (cooked)", 158, 5.8, 31, 0.9, max: 350, traits: [.gluten], ingredient: .pasta),
    per100("Rice noodles (cooked)", 108, 1.8, 24, 0.2, max: 300, ingredient: .rice),
    per100("Quinoa (cooked)", 120, 4.4, 21, 1.9, max: 250),
    per100("Couscous (cooked)", 112, 3.8, 23, 0.2, max: 250, traits: [.gluten]),
    per100("Bulgur (cooked)", 83, 3.1, 18.6, 0.2, max: 300, traits: [.gluten]),
    per100("Polenta (cooked)", 58, 1.1, 12.5, 0.3, max: 350),
    per100("Sweet potato (baked)", 90, 2, 21, 0.2, max: 350, ingredient: .potatoes),
    unit(
      "Tortilla wrap (flour)", 160, 4.5, 27, 3.5, unit: "wrap", grams: 50, max: 4,
      traits: [.gluten], ingredient: .bread),
    unit(
      "Corn tortilla", 58, 1.4, 12, 0.7, unit: "tortilla", grams: 26, max: 6, ingredient: .bread),
    unit(
      "Pita bread", 165, 5.5, 33, 0.7, unit: "pita", grams: 60, max: 3, traits: [.gluten],
      ingredient: .bread),
    unit(
      "Bagel", 260, 10, 51, 1.5, unit: "bagel", grams: 95, max: 2, traits: [.gluten],
      ingredient: .bread),
    unit("Rice cake", 35, 0.7, 7.3, 0.3, unit: "cake", grams: 9, max: 6),
    per100(
      "Granola", 489, 14, 54, 24, max: 80, topper: true, traits: [.gluten], ingredient: .oats),
  ]

  private static let produceFoods: [PresetFood] = [
    per100("Apple", 52, 0.3, 14, 0.2, max: 300),
    per100("Blueberries", 57, 0.7, 14.5, 0.3, max: 200, ingredient: .berries),
    per100("Strawberries", 32, 0.7, 7.7, 0.3, max: 250, ingredient: .berries),
    per100("Orange", 47, 0.9, 12, 0.1, max: 300),
    per100("Mango", 60, 0.8, 15, 0.4, max: 250),
    per100("Pineapple", 50, 0.5, 13, 0.1, max: 250),
    per100("Kiwi", 61, 1.1, 15, 0.5, max: 200),
    per100("Pear", 57, 0.4, 15, 0.1, max: 250),
    per100("Grapes", 69, 0.7, 18, 0.2, max: 200),
    per100("Dates (dried)", 282, 2.5, 75, 0.4, max: 80),
    per100("Raisins", 299, 3.1, 79, 0.5, max: 50),
    per100("Avocado", 160, 2, 8.5, 15, max: 150, ingredient: .avocado),
    per100("Broccoli (cooked)", 35, 2.4, 7.2, 0.4, max: 250),
    per100("Spinach", 23, 2.9, 3.6, 0.4, max: 150),
    per100("Carrot", 41, 0.9, 10, 0.2, max: 200),
    per100("Tomato", 18, 0.9, 3.9, 0.2, max: 200),
    per100("Canned chopped tomatoes", 16, 0.8, 3.5, 0.3, max: 400),
    per100("Cucumber", 15, 0.7, 3.6, 0.1, max: 200),
    per100("Bell pepper", 26, 1, 6, 0.3, max: 200),
    per100("Onion", 40, 1.1, 9.3, 0.1, max: 150),
    per100("Mushrooms", 22, 3.1, 3.3, 0.3, max: 200),
    per100("Zucchini", 17, 1.2, 3.1, 0.3, max: 250),
    per100("Cauliflower (cooked)", 23, 1.8, 4.1, 0.5, max: 250),
    per100("Green beans (cooked)", 35, 1.9, 7.9, 0.3, max: 250),
    per100("Mixed salad leaves", 17, 1.5, 2.5, 0.2, max: 100),
    per100("Sweetcorn", 96, 3.4, 21, 1.5, max: 150),
    per100("Peas (frozen, cooked)", 77, 5.2, 14, 0.4, max: 200),
  ]

  private static let fatFoods: [PresetFood] = [
    per100(
      "Almond butter", 614, 21, 19, 56, max: 32, topper: true, traits: [.treenut],
      ingredient: .nuts),
    per100(
      "Almonds", 579, 21, 22, 50, max: 50, topper: true, traits: [.treenut], ingredient: .nuts),
    per100(
      "Walnuts", 654, 15, 14, 65, max: 40, topper: true, traits: [.treenut], ingredient: .nuts),
    per100(
      "Cashews", 553, 18, 30, 44, max: 50, topper: true, traits: [.treenut], ingredient: .nuts),
    per100(
      "Hazelnuts", 628, 15, 17, 61, max: 40, topper: true, traits: [.treenut], ingredient: .nuts),
    per100(
      "Pistachios", 560, 20, 28, 45, max: 40, topper: true, traits: [.treenut], ingredient: .nuts),
    per100("Sunflower seeds", 584, 21, 20, 51, max: 30, topper: true),
    per100(
      "Peanuts", 567, 26, 16, 49, max: 50, topper: true, traits: [.peanut], ingredient: .nuts),
    per100("Chia seeds", 486, 17, 42, 31, max: 30, topper: true),
    per100("Pumpkin seeds", 559, 30, 11, 49, max: 30, topper: true),
    unit("Olive oil", 120, 0, 0, 13.5, unit: "tbsp", grams: 14, max: 2, topper: true),
    per100("Butter", 717, 0.9, 0.1, 81, max: 20, topper: true, traits: [.dairy]),
    per100("Tahini", 595, 17, 21, 54, max: 30, topper: true, traits: [.sesame]),
    per100("Dark chocolate (70%)", 598, 7.8, 46, 43, max: 40, topper: true, traits: [.dairy]),
    per100("Jam", 278, 0.4, 69, 0.1, max: 40, topper: true),
    per100("Maple syrup", 260, 0, 67, 0.1, max: 40, topper: true),
    per100("Coconut milk (canned)", 197, 2, 2.8, 21, max: 200, liquid: true),
    unit(
      "Soy sauce", 9, 1.3, 0.8, 0, unit: "tbsp", grams: 16, max: 2, traits: [.soy, .gluten]),
  ]
}

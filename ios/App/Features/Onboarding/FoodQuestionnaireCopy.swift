import Foundation
import GainCore

/// Words for the food questionnaire (onboarding steps "diet" and "tastes") and for the diet
/// categories stored on foods. Copy follows 02 §10: offer, never order.
enum FoodQuestionnaireCopy {
  static func restriction(_ restriction: DietaryRestriction) -> String {
    switch restriction {
    case .vegetarian: String(localized: "Vegetarian", comment: "Diet option.")
    case .vegan: String(localized: "Vegan", comment: "Diet option.")
    case .pescatarian: String(localized: "Pescatarian", comment: "Diet option.")
    case .glutenFree: String(localized: "Gluten-free", comment: "Diet option.")
    case .dairyFree: String(localized: "Dairy-free", comment: "Diet option.")
    case .eggFree: String(localized: "Egg-free", comment: "Diet option.")
    case .peanutFree: String(localized: "Peanut-free", comment: "Diet option.")
    case .treeNutFree: String(localized: "Tree-nut-free", comment: "Diet option.")
    case .soyFree: String(localized: "Soy-free", comment: "Diet option.")
    case .sesameFree: String(localized: "Sesame-free", comment: "Diet option.")
    case .fishFree: String(localized: "Fish-free", comment: "Diet option.")
    case .shellfishFree: String(localized: "Shellfish-free", comment: "Diet option.")
    case .noPork: String(localized: "No pork", comment: "Diet option.")
    }
  }

  /// One line saying exactly what is left out, so nobody has to guess.
  static func restrictionDetail(_ restriction: DietaryRestriction) -> String {
    switch restriction {
    case .vegetarian:
      String(
        localized: "Leaves out meat, poultry, fish and shellfish.",
        comment: "Diet option detail.")
    case .vegan:
      String(
        localized: "Leaves out meat, fish, eggs, dairy and honey.",
        comment: "Diet option detail.")
    case .pescatarian:
      String(
        localized: "Keeps fish and shellfish, leaves out meat and poultry.",
        comment: "Diet option detail.")
    case .glutenFree:
      String(
        localized: "Leaves out wheat, bread, pasta and oats. Oats are often not certified.",
        comment: "Diet option detail.")
    case .dairyFree:
      String(
        localized: "Leaves out milk, cheese, yogurt and butter.", comment: "Diet option detail.")
    case .eggFree:
      String(localized: "Leaves out eggs.", comment: "Diet option detail.")
    case .peanutFree:
      String(localized: "Leaves out peanuts and peanut butter.", comment: "Diet option detail.")
    case .treeNutFree:
      String(
        localized: "Leaves out almonds, walnuts, cashews, hazelnuts and pistachios.",
        comment: "Diet option detail.")
    case .soyFree:
      String(
        localized: "Leaves out tofu, tempeh, edamame, soy milk and soy sauce.",
        comment: "Diet option detail.")
    case .sesameFree:
      String(localized: "Leaves out tahini and hummus.", comment: "Diet option detail.")
    case .fishFree:
      String(localized: "Leaves out fish.", comment: "Diet option detail.")
    case .shellfishFree:
      String(localized: "Leaves out shrimp.", comment: "Diet option detail.")
    case .noPork:
      String(localized: "Leaves out pork, ham and bacon.", comment: "Diet option detail.")
    }
  }

  static func ingredient(_ ingredient: FavouriteIngredient) -> String {
    switch ingredient {
    case .chicken: String(localized: "Chicken", comment: "Favourite ingredient.")
    case .turkey: String(localized: "Turkey", comment: "Favourite ingredient.")
    case .beef: String(localized: "Beef", comment: "Favourite ingredient.")
    case .pork: String(localized: "Pork", comment: "Favourite ingredient.")
    case .salmon: String(localized: "Salmon", comment: "Favourite ingredient.")
    case .whiteFish: String(localized: "White fish", comment: "Favourite ingredient.")
    case .tuna: String(localized: "Tuna", comment: "Favourite ingredient.")
    case .shrimp: String(localized: "Shrimp", comment: "Favourite ingredient.")
    case .eggs: String(localized: "Eggs", comment: "Favourite ingredient.")
    case .tofu: String(localized: "Tofu and tempeh", comment: "Favourite ingredient.")
    case .beans: String(localized: "Beans and lentils", comment: "Favourite ingredient.")
    case .rice: String(localized: "Rice", comment: "Favourite ingredient.")
    case .pasta: String(localized: "Pasta", comment: "Favourite ingredient.")
    case .potatoes: String(localized: "Potatoes", comment: "Favourite ingredient.")
    case .oats: String(localized: "Oats", comment: "Favourite ingredient.")
    case .bread: String(localized: "Bread and wraps", comment: "Favourite ingredient.")
    case .yogurt: String(localized: "Yogurt and quark", comment: "Favourite ingredient.")
    case .cheese: String(localized: "Cheese", comment: "Favourite ingredient.")
    case .banana: String(localized: "Banana", comment: "Favourite ingredient.")
    case .berries: String(localized: "Berries", comment: "Favourite ingredient.")
    case .avocado: String(localized: "Avocado", comment: "Favourite ingredient.")
    case .nuts: String(localized: "Nuts and nut butters", comment: "Favourite ingredient.")
    }
  }

  static func slot(_ slot: MealSlot) -> String {
    switch slot {
    case .breakfast: String(localized: "Breakfast", comment: "Meal slot.")
    case .lunch: String(localized: "Lunch", comment: "Meal slot.")
    case .snack: String(localized: "Snack", comment: "Meal slot.")
    case .dinner: String(localized: "Dinner", comment: "Meal slot.")
    case .eveningSnack: String(localized: "Evening snack", comment: "Meal slot.")
    }
  }
}

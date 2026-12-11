import GainCore
import GainData
import GainUI
import SwiftUI

// The food questionnaire (03 Onboarding, steps "diet" and "tastes"): what to leave out, then
// what the person likes. The answers choose which preset meals the meals step offers. Both
// steps are optional and nothing is written until onboarding finishes.

/// What to leave out: an eating pattern and allergies, as plain toggles.
struct OnboardingDietStep: View {
  @Bindable var onboarding: OnboardingModel

  var body: some View {
    Form {
      Section {
        SettingsNote(
          text: String(
            localized:
              "Choose anything that applies. The meals we add and the foods the coach suggests will leave these out. If nothing applies, just continue.",
            comment: "Onboarding diet step intro."),
          systemImage: "leaf")
      }

      Section {
        ForEach(patterns, id: \.self) { restriction in row(restriction) }
      } header: {
        Text("Eating pattern")
          .foregroundStyle(Color.primary)
      }

      Section {
        ForEach(allergies, id: \.self) { restriction in row(restriction) }
      } header: {
        Text("Allergies and intolerances")
          .foregroundStyle(Color.primary)
      } footer: {
        Text(
          "Meals are matched by their ingredients. Packaged food can hide others, so please keep checking labels if you have an allergy. This is not medical advice."
        )
        .foregroundStyle(Color.primary)
      }

      Section {
        row(.noPork)
      } header: {
        Text("Other")
          .foregroundStyle(Color.primary)
      }
    }
    .navigationTitle("Your food")
    .onboardingActions {
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-diet"
      ) {
        onboarding.advance(from: .diet)
      }
    }
  }

  private var patterns: [DietaryRestriction] { [.vegetarian, .vegan, .pescatarian] }

  private var allergies: [DietaryRestriction] {
    [
      .glutenFree, .dairyFree, .eggFree, .peanutFree, .treeNutFree, .soyFree, .sesameFree,
      .fishFree, .shellfishFree,
    ]
  }

  private func row(_ restriction: DietaryRestriction) -> some View {
    Toggle(
      isOn: Binding(
        get: { onboarding.restrictions.contains(restriction) },
        set: { _ in onboarding.toggle(restriction) })
    ) {
      VStack(alignment: .leading, spacing: 2) {
        Text(FoodQuestionnaireCopy.restriction(restriction))
        Text(FoodQuestionnaireCopy.restrictionDetail(restriction))
          .font(.subheadline)
      }
    }
    .tint(GainColor.accentFuel)
    .accessibilityIdentifier("onboarding-diet-\(restriction.rawValue)")
  }
}

/// What the person likes: favourite ingredients as chips, favourite meals as a short list per
/// part of the day. Everything shown already respects the restrictions.
struct OnboardingTastesStep: View {
  @Bindable var onboarding: OnboardingModel
  @State private var expanded: Set<MealSlot> = []

  var body: some View {
    Form {
      Section {
        SettingsNote(
          text: String(
            localized:
              "Pick a few favourites and we'll choose meals around them. All optional, and you can change everything later.",
            comment: "Onboarding tastes step intro."),
          systemImage: "heart")
      }

      Section {
        FlowLayout(spacing: 8) {
          ForEach(onboarding.availableIngredients, id: \.self) { ingredient in
            IngredientChip(
              title: FoodQuestionnaireCopy.ingredient(ingredient),
              isSelected: onboarding.favouriteIngredients.contains(ingredient)
            ) {
              onboarding.toggle(ingredient)
            }
            .accessibilityIdentifier("onboarding-ingredient-\(ingredient.rawValue)")
          }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
      } header: {
        Text("Favourite ingredients")
          .foregroundStyle(Color.primary)
      }

      Section {
        ForEach(MealSlot.allCases, id: \.self) { slot in
          let meals = onboarding.selectableMeals(in: slot)
          if !meals.isEmpty {
            DisclosureGroup(isExpanded: binding(for: slot)) {
              ForEach(meals) { meal in mealRow(meal) }
            } label: {
              slotLabel(slot, meals: meals)
            }
            .accessibilityIdentifier("onboarding-slot-\(slot.rawValue)")
          }
        }
      } header: {
        Text("Favourite meals")
          .foregroundStyle(Color.primary)
      } footer: {
        Text("Meals you pick are always included.")
          .foregroundStyle(Color.primary)
      }
    }
    .navigationTitle("What you like")
    .onboardingActions {
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-tastes"
      ) {
        onboarding.advance(from: .tastes)
      }
    }
  }

  private func binding(for slot: MealSlot) -> Binding<Bool> {
    Binding(
      get: { expanded.contains(slot) },
      set: { isOn in
        if isOn { expanded.insert(slot) } else { expanded.remove(slot) }
      })
  }

  private func slotLabel(_ slot: MealSlot, meals: [PresetMeal]) -> some View {
    let picked = meals.filter { onboarding.favouriteMealIDs.contains($0.id) }.count
    return VStack(alignment: .leading, spacing: 2) {
      Text(FoodQuestionnaireCopy.slot(slot))
      if picked > 0 {
        Text("\(picked) picked")
          .font(.subheadline)
      }
    }
    .foregroundStyle(Color.primary)
  }

  private func mealRow(_ meal: PresetMeal) -> some View {
    Toggle(
      isOn: Binding(
        get: { onboarding.favouriteMealIDs.contains(meal.id) },
        set: { _ in onboarding.toggleFavouriteMeal(meal.id) })
    ) {
      VStack(alignment: .leading, spacing: 2) {
        Text(meal.name)
        if !onboarding.numbersLight {
          Text(Self.detail(meal))
            .font(.subheadline)
        }
      }
    }
    .tint(GainColor.accentFuel)
    .accessibilityIdentifier("onboarding-meal-\(meal.id)")
  }

  /// "620 kcal · 41 g protein", rounded to 50 kcal like every "about" figure.
  static func detail(_ meal: PresetMeal) -> String {
    let kcal = GainFormat.kcal(GainFormat.roundedToFifty(meal.macros.kcal))
    let protein = GainFormat.grams(meal.macros.protein)
    return String(
      localized: "\(kcal) · \(protein) protein",
      comment: "Energy and protein of a meal or food, like 812 kcal · 40 g protein.")
  }
}

/// A selectable ingredient: filled when chosen, with a check mark so colour is not the only cue.
struct IngredientChip: View {
  let title: String
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if isSelected {
          Image(systemName: "checkmark")
            .font(.footnote.weight(.bold))
            .accessibilityHidden(true)
        }
        Text(title)
          .font(.subheadline.weight(.medium))
      }
      .foregroundStyle(isSelected ? GainColor.onAccentFuel : Color.primary)
      .padding(.horizontal, 14)
      .frame(minHeight: 44)
      .background(
        Capsule().fill(
          isSelected ? GainColor.accentFuel : Color(uiColor: .secondarySystemGroupedBackground))
      )
      .overlay(Capsule().strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.25), lineWidth: 1))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

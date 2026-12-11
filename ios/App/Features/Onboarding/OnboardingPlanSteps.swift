import GainCore
import GainData
import GainUI
import SwiftUI

// Steps 5 to 8: optional questions, targets, meals, done (03 Onboarding, 06).

/// Step 5: the optional screening question and the medical-condition question (06).
struct OnboardingQuestionsStep: View {
  @Bindable var onboarding: OnboardingModel

  var body: some View {
    Form {
      Section {
        SettingsNote(
          text: String(
            localized:
              "Both questions are optional. Your answers stay on this iPhone, and in exports or backups you make.",
            comment: "Onboarding questions intro."))
      }

      Section {
        Text(SettingsCopy.screeningQuestion)
          .font(.headline)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        ForEach([ScreeningAnswer.yes, .no, .skipped], id: \.self) { answer in
          SettingsChoiceRow(
            title: SettingsCopy.answer(answer),
            isSelected: onboarding.screening == answer,
            identifier: "onboarding-screening-\(answer.rawValue)"
          ) {
            onboarding.setScreening(answer)
          }
        }
      }

      if onboarding.screening == .yes || onboarding.numbersLight {
        Section {
          if onboarding.screening == .yes {
            SettingsNote(text: SettingsCopy.screeningYesMessage, systemImage: "heart")
              .accessibilityIdentifier("onboarding-screening-message")
          }
          Toggle(isOn: $onboarding.numbersLight) {
            VStack(alignment: .leading, spacing: 2) {
              Text("Numbers-light mode")
              Text("Shows meals and gauges without calorie figures.")
                .font(.subheadline)
            }
          }
          .tint(GainColor.accentFuel)
          .accessibilityIdentifier("onboarding-numbers-light")
        }
      }

      Section {
        Text(SettingsCopy.medicalQuestion)
          .font(.headline)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        ForEach([ScreeningAnswer.yes, .no, .skipped], id: \.self) { answer in
          SettingsChoiceRow(
            title: SettingsCopy.answer(answer),
            isSelected: onboarding.medicalCondition == answer,
            identifier: "onboarding-medical-\(answer.rawValue)"
          ) {
            onboarding.medicalCondition = answer
          }
        }
        if onboarding.medicalCondition == .yes {
          SettingsNote(text: SettingsCopy.medicalYesMessage, systemImage: "stethoscope")
        }
      }
    }
    .navigationTitle("Two questions")
    .onboardingActions {
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-questions"
      ) {
        onboarding.advance(from: .questions)
      }
    }
  }
}

/// Step 6: starting targets with a one-line reason each, all editable (02 §2). Adults only.
struct OnboardingTargetsStep: View {
  @Bindable var onboarding: OnboardingModel

  var body: some View {
    Form {
      if let imported = onboarding.importedTarget {
        Section {
          SettingsNote(
            text: String(
              localized: "Imported targets kept. You can change them in Settings at any time.",
              comment: "Onboarding targets step after a CLI import."),
            systemImage: "checkmark.circle"
          )
          .accessibilityIdentifier("onboarding-imported-targets")
        }
        if showsNumbers {
          Section {
            SettingsTargetSummaryRows(
              values: imported.values, bandMode: imported.bandMode, bandMin: imported.bandMin,
              bandMax: imported.bandMax, unitSystem: onboarding.unitSystem)
          }
        }
      } else if !showsNumbers {
        Section {
          SettingsNote(
            text: String(
              localized: """
                Your starting targets are ready. Numbers-light mode is on, so the figures are \
                hidden. You can see and change them in Settings at any time.
                """,
              comment: "Onboarding targets step in numbers-light mode."))
        }
      } else if onboarding.draft != nil {
        SettingsTargetEditorSections(
          draft: draftBinding, unitSystem: onboarding.unitSystem, reasons: reasons,
          identifierPrefix: "onboarding")
      }

      if onboarding.numbersLight, !onboarding.revealNumbers {
        Section {
          Button("Show the numbers") {
            onboarding.revealNumbers = true
          }
          .frame(minHeight: 44)
          .accessibilityIdentifier("onboarding-show-numbers")
        }
      }

      Section {
        NavigationLink {
          MethodScreen(numbersLightOverride: onboarding.numbersLight && !onboarding.revealNumbers)
        } label: {
          IconText(systemImage: "function") { Text("How these are worked out") }
        }
        .accessibilityIdentifier("onboarding-method-targets")
      }
    }
    .navigationTitle("Your targets")
    .onAppear {
      onboarding.prepareProposal()
    }
    .onboardingActions {
      OnboardingMissingHint(onboarding: onboarding, step: .targets)
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-targets"
      ) {
        onboarding.advance(from: .targets)
      }
    }
  }

  private var showsNumbers: Bool {
    !onboarding.numbersLight || onboarding.revealNumbers
  }

  private var draftBinding: Binding<SettingsTargetDraft> {
    Binding(
      get: {
        onboarding.draft
          ?? SettingsTargetDraft(
            values: .prototypeDefaults, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5,
            bmr: nil)
      },
      set: { onboarding.draft = $0 })
  }

  /// One line each (03 Onboarding step 6), from the proposal's inputs.
  private var reasons: SettingsTargetReasons? {
    guard let proposal = onboarding.proposal, let inputs = onboarding.bodyInputs else {
      return nil
    }
    let config = CoachConfig.default
    let maintenance = GainFormat.aboutKcal(proposal.maintenance)
    let surplus = GainFormat.percent(
      (inputs.experience == .advanced
        ? config.surplusAdvanced : config.surplusNoviceIntermediate) - 1)
    let proteinPerKg = config.proteinPerKg.formatted(.number.precision(.fractionLength(1)))
    let proteinMin = config.proteinMinPerKg.formatted(.number.precision(.fractionLength(1)))
    let proteinMax = config.proteinMaxPerKg.formatted(.number.precision(.fractionLength(1)))
    let fatPerKg = config.fatPerKg.formatted(.number.precision(.fractionLength(1)))
    return SettingsTargetReasons(
      calories: String(
        localized:
          "You likely use \(maintenance) a day. This adds \(surplus) to give you room to grow.",
        comment:
          "Reason for the calorie target. Arguments: an energy like about 2,300 kcal, a percent."
      ),
      protein: String(
        localized:
          "\(proteinPerKg) g per kg of body weight (range \(proteinMin) to \(proteinMax)). A range to reach, not a number to push higher.",
        comment: "Reason for the protein target. Arguments are grams per kilogram."),
      fat: String(
        localized: "\(fatPerKg) g per kg. Fat adds energy without much volume.",
        comment: "Reason for the fat target. The argument is grams per kilogram."),
      carbs: String(
        localized: "The rest of your calories. Carbs follow when you change the others.",
        comment: "Reason for the carbs target."),
      band: String(
        localized:
          "A steady weekly gain. Once your trend is settled, it is checked against this band.",
        comment: "Reason for the weekly gain band."),
      percentBandHint: proposal.suggestPercentBand
        ? String(
          localized:
            "Experienced lifters often gain more slowly. A band in percent of body weight may suit you better; you can choose it here or later in Settings.",
          comment: "One-line hint for advanced lifters (02 §2).")
        : nil)
  }
}

/// Step 7: starter meals, build my own, or later. Shows what the starter meals add up to.
struct OnboardingMealsStep: View {
  @Bindable var onboarding: OnboardingModel
  @Environment(AppModel.self) private var model

  var body: some View {
    Form {
      if onboarding.existingMealCount > 0 {
        Section {
          SettingsNote(
            text: String(
              localized: "Your imported meals are kept.",
              comment: "Onboarding meals step after a CLI import."),
            systemImage: "checkmark.circle"
          )
          .accessibilityIdentifier("onboarding-imported-meals")
          summary(
            kcal: OnboardingMealsSummary.existingMeals(in: model.context).kcal,
            starter: false)
        }
      } else {
        Section {
          SettingsChoiceRow(
            title: String(localized: "Add meals picked for you", comment: "Meals choice."),
            detail: pickedDetail,
            isSelected: onboarding.mealChoice == .picked,
            identifier: "onboarding-meals-picked"
          ) {
            onboarding.mealChoice = .picked
          }
          if onboarding.starterMealsConflict {
            SettingsNote(
              text: String(
                localized:
                  "The five starter meals include foods you leave out, so they aren't offered.",
                comment: "Onboarding meals step when the starter meals conflict with the diet."),
              systemImage: "info.circle"
            )
            .accessibilityIdentifier("onboarding-meals-starter-conflict")
          } else {
            SettingsChoiceRow(
              title: String(localized: "Add the starter meals", comment: "Meals choice."),
              detail: String(
                localized:
                  "Breakfast, lunch, a snack, dinner and an evening snack, each logged with one tap. Change them any time in the Food tab.",
                comment: "Starter meals detail."),
              isSelected: onboarding.mealChoice == .starter,
              identifier: "onboarding-meals-starter"
            ) {
              onboarding.mealChoice = .starter
            }
          }
          SettingsChoiceRow(
            title: String(localized: "Build my own", comment: "Meals choice."),
            detail: String(
              localized: "Create your meals in the Food tab after setup.",
              comment: "Build my own detail."),
            isSelected: onboarding.mealChoice == .buildOwn,
            identifier: "onboarding-meals-own"
          ) {
            onboarding.mealChoice = .buildOwn
          }
          SettingsChoiceRow(
            title: String(localized: "Later", comment: "Meals choice."),
            isSelected: onboarding.mealChoice == .later,
            identifier: "onboarding-meals-later"
          ) {
            onboarding.mealChoice = .later
          }
        } header: {
          Text("Saved meals")
            .foregroundStyle(Color.primary)
        }

        if onboarding.mealChoice == .picked {
          pickedPreview
        } else if onboarding.mealChoice == .starter, !onboarding.starterMealsConflict {
          Section {
            summary(
              kcal: OnboardingMealsSummary.starterMeals(in: model.context).kcal, starter: true)
          }
        }
      }
    }
    .navigationTitle("Meals")
    .onboardingActions {
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-meals"
      ) {
        onboarding.advance(from: .meals)
      }
    }
  }

  /// "12 meals and 4 batch recipes that fit your answers."
  private var pickedDetail: String {
    let suggestion = onboarding.suggestion
    let meals = suggestion.meals.count
    let batches = suggestion.batches.count
    return String(
      localized:
        "\(meals) meals and \(batches) batch recipes that fit your answers. Change them any time in the Food tab.",
      comment: "Picked meals detail. Arguments: number of meals and number of batch recipes.")
  }

  /// What "picked for you" includes, grouped by part of the day. The figures are rounded and
  /// left out in numbers-light mode (06).
  @ViewBuilder
  private var pickedPreview: some View {
    let suggestion = onboarding.suggestion
    Section {
      ForEach(MealSlot.allCases, id: \.self) { slot in
        let meals = suggestion.meals.filter { $0.slot == slot }
        if !meals.isEmpty {
          DisclosureGroup {
            ForEach(meals) { meal in
              VStack(alignment: .leading, spacing: 2) {
                Text(meal.name)
                if !onboarding.numbersLight {
                  Text(OnboardingTastesStep.detail(meal))
                    .font(.subheadline)
                }
              }
              .accessibilityElement(children: .combine)
            }
          } label: {
            Text(FoodQuestionnaireCopy.slot(slot))
              .foregroundStyle(Color.primary)
          }
          .accessibilityIdentifier("onboarding-picked-\(slot.rawValue)")
        }
      }
      if !suggestion.batches.isEmpty {
        DisclosureGroup {
          ForEach(suggestion.batches) { batch in Text(batch.name) }
        } label: {
          Text("Batch recipes")
            .foregroundStyle(Color.primary)
        }
        .accessibilityIdentifier("onboarding-picked-batches")
      }
    } header: {
      Text("What's included")
        .foregroundStyle(Color.primary)
    } footer: {
      Text("These are alternatives to choose from, not a plan for one day.")
        .foregroundStyle(Color.primary)
    }
  }

  /// "The starter meals add up to about 2,550 of 3,200 kcal." Words only in numbers-light
  /// mode; no target comparison without targets (06).
  @ViewBuilder
  private func summary(kcal: Double, starter: Bool) -> some View {
    if let target = onboarding.comparisonCalories {
      if onboarding.numbersLight {
        VStack(alignment: .leading, spacing: 8) {
          SettingsNote(text: OnboardingMealsSummary.shareDescription(kcal, of: target))
          ProgressView(value: min(1, max(0, kcal / target)))
            .tint(GainColor.accentFuel)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("onboarding-meals-summary")
      } else {
        let total = GainFormat.number(GainFormat.roundedToFifty(kcal))
        let goal = GainFormat.number(target)
        SettingsNote(
          text: starter
            ? String(
              localized: "The starter meals add up to about \(total) of \(goal) kcal.",
              comment: "Onboarding meals summary. Arguments: about-figure and the calorie target.")
            : String(
              localized: "Your meals add up to about \(total) of \(goal) kcal.",
              comment: "Onboarding meals summary for imported meals."),
          systemImage: "fork.knife"
        )
        .accessibilityIdentifier("onboarding-meals-summary")
      }
    } else if starter {
      SettingsNote(
        text: String(
          localized: "Five simple meals you can log with one tap.",
          comment: "Onboarding meals summary without targets."),
        systemImage: "fork.knife")
    }
  }
}

/// Step 8: calm doctor prompts first when 06 says so, then "Log your first meal."
struct OnboardingDoneStep: View {
  @Bindable var onboarding: OnboardingModel
  let onFinish: () -> Void
  @Environment(AppModel.self) private var model
  @State private var failed = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if let prompt = onboarding.pendingPrompts.first {
          promptContent(prompt)
        } else {
          doneContent
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(20)
    }
    .navigationTitle(onboarding.pendingPrompts.isEmpty ? Text("All set") : Text("Before you start"))
    .onboardingActions(background: Color(uiColor: .systemBackground)) {
      if let prompt = onboarding.pendingPrompts.first {
        OnboardingPrimaryButton(
          title: String(localized: "Got it", comment: "Dismisses a doctor prompt."),
          identifier: "onboarding-prompt-dismiss"
        ) {
          onboarding.dismiss(prompt)
        }
      } else {
        OnboardingPrimaryButton(
          title: String(
            localized: "Log your first meal",
            comment: "Finishes onboarding and opens the Log sheet."),
          identifier: "onboarding-finish",
          action: finish)
      }
    }
    .alert("Your answers could not be saved", isPresented: $failed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Please try again.")
    }
  }

  private func promptContent(_ prompt: DoctorPrompt) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Image(systemName: "stethoscope")
        .font(.largeTitle)
        .foregroundStyle(GainColor.accentFuel)
        .accessibilityHidden(true)
      Text(OnboardingPromptCopy.title(prompt))
        .font(.title2.bold())
        .accessibilityAddTraits(.isHeader)
      Text(OnboardingPromptCopy.body(prompt, hasTargets: onboarding.isAdult))
        .font(.body)
        .fixedSize(horizontal: false, vertical: true)
      Text(SettingsCopy.notMedicalAdviceTitle)
        .font(.subheadline.weight(.semibold))
    }
    .accessibilityIdentifier("onboarding-prompt-\(prompt.rawValue)")
  }

  private var doneContent: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Log your first meal.")
        .font(.title.bold())
        .accessibilityAddTraits(.isHeader)
      Text(
        "Tap Log food at the bottom of Today whenever you eat. Saved meals log in one tap, and every entry can be undone."
      )
      .font(.body)
      .fixedSize(horizontal: false, vertical: true)
      if !onboarding.isAdult {
        SettingsNote(text: SettingsCopy.targetsWaitForAdult, systemImage: "info.circle")
      } else if onboarding.mealChoice == .buildOwn, onboarding.existingMealCount == 0 {
        SettingsNote(
          text: String(
            localized: "Build your meals in the Food tab whenever you're ready.",
            comment: "Onboarding done, after choosing to build meals."),
          systemImage: "fork.knife")
      }
    }
  }

  private func finish() {
    do {
      try onboarding.finish(
        context: model.context, logService: model.logService, now: model.clock.now())
      onFinish()
    } catch {
      failed = true
    }
  }
}

/// Doctor prompt copy (06): calm, describes the situation, dismissible.
enum OnboardingPromptCopy {
  static func title(_ prompt: DoctorPrompt) -> String {
    switch prompt {
    case .lowBMI:
      String(localized: "A quick check first", comment: "Doctor prompt title: low BMI.")
    case .medicalCondition:
      String(localized: "Check with your doctor", comment: "Doctor prompt title: condition.")
    case .unplannedLoss, .fastGain:
      String(localized: "Worth a chat with a doctor", comment: "Doctor prompt title.")
    }
  }

  static func body(_ prompt: DoctorPrompt, hasTargets: Bool) -> String {
    switch prompt {
    case .lowBMI:
      String(
        localized:
          "For your height and weight, it's a good idea to talk with a doctor before changing how you eat.",
        comment: "Doctor prompt (06): BMI under 18.5.")
    case .medicalCondition:
      hasTargets
        ? String(
          localized:
            "You mentioned a medical condition that affects eating or weight. Please check with your doctor before following the targets in this app.",
          comment: "Doctor prompt (06): reported medical condition.")
        : String(
          localized:
            "You mentioned a medical condition that affects eating or weight. Please check with your doctor before changing how you eat.",
          comment: "Doctor prompt (06): reported medical condition, no targets.")
    case .unplannedLoss, .fastGain:
      String(
        localized:
          "Your weight is changing faster than expected. It's worth talking with a doctor.",
        comment: "Doctor prompt (06) for weight changes. Not shown in onboarding.")
    }
  }
}

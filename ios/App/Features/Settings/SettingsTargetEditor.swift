import GainCore
import GainData
import GainUI
import SwiftUI

/// One-line reasons shown under each target in onboarding (03 Onboarding step 6).
struct SettingsTargetReasons: Hashable {
  var calories: String
  var protein: String
  var fat: String
  var carbs: String
  var band: String
  /// Advanced lifters: one line about the percent band (02 §2). Never switches it.
  var percentBandHint: String?
}

/// Band values for display. Stored in kg (or percent); shown in the person's units.
enum SettingsBandFormat {
  static func number(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(2)))
  }

  private static func display(_ kg: Double, _ unitSystem: UnitSystem) -> String {
    number(GainFormat.displayWeight(kg: kg, unitSystem: unitSystem))
  }

  static func range(min: Double, max: Double, mode: BandMode, unitSystem: UnitSystem) -> String {
    switch (mode, unitSystem) {
    case (.percentPerWeek, _):
      let low = number(min)
      let high = number(max)
      return String(
        localized: "\(low) to \(high) % of body weight a week",
        comment: "Weekly gain band in percent of body weight, like 0.25 to 0.50 %.")
    case (.kgPerWeek, .metric):
      let low = display(min, .metric)
      let high = display(max, .metric)
      return String(
        localized: "\(low) to \(high) kg a week", comment: "Weekly gain band in kilograms.")
    case (.kgPerWeek, .imperial):
      let low = display(min, .imperial)
      let high = display(max, .imperial)
      return String(
        localized: "\(low) to \(high) lb a week", comment: "Weekly gain band in pounds.")
    }
  }

  static func bound(_ value: Double, mode: BandMode, unitSystem: UnitSystem) -> String {
    switch (mode, unitSystem) {
    case (.percentPerWeek, _):
      let amount = number(value)
      return String(
        localized: "\(amount) % a week", comment: "One end of the weekly gain band, in percent.")
    case (.kgPerWeek, .metric):
      let amount = display(value, .metric)
      return String(
        localized: "\(amount) kg a week", comment: "One end of the weekly gain band, in kg.")
    case (.kgPerWeek, .imperial):
      let amount = display(value, .imperial)
      return String(
        localized: "\(amount) lb a week", comment: "One end of the weekly gain band, in pounds.")
    }
  }

  static func modeTitle(_ mode: BandMode, unitSystem: UnitSystem) -> String {
    switch (mode, unitSystem) {
    case (.kgPerWeek, .metric):
      String(localized: "Kilograms a week", comment: "Band mode option.")
    case (.kgPerWeek, .imperial):
      String(localized: "Pounds a week", comment: "Band mode option.")
    case (.percentPerWeek, _):
      String(localized: "Percent of body weight a week", comment: "Band mode option.")
    }
  }
}

/// The target editor: calories, protein and fat with their ranges, derived carbs, and the
/// weekly gain band. Shared by onboarding and Settings. Steppers rather than text fields, so
/// every value is adjustable with VoiceOver and never half-typed.
struct SettingsTargetEditorSections: View {
  @Binding var draft: SettingsTargetDraft
  let unitSystem: UnitSystem
  var reasons: SettingsTargetReasons?
  /// Prefix for accessibility identifiers, such as "onboarding" or "settings".
  let identifierPrefix: String

  var body: some View {
    Section {
      stepperRow(
        title: String(localized: "Calories", comment: "Target name."),
        amount: draft.values.calories, unit: .kcal, reason: reasons?.calories,
        value: binding(\.values.calories) { $0.setCalories($1) },
        range: draft.caloriesRange, step: SettingsTargetDraft.calorieStep, id: "calories")
      stepperRow(
        title: String(localized: "Protein", comment: "Target name."),
        amount: draft.values.protein, unit: .grams, reason: reasons?.protein,
        value: binding(\.values.protein) { $0.setProtein($1) },
        range: draft.gramsRange, step: SettingsTargetDraft.gramStep, id: "protein")
      stepperRow(
        title: String(localized: "Fat", comment: "Target name."),
        amount: draft.values.fat, unit: .grams, reason: reasons?.fat,
        value: binding(\.values.fat) { $0.setFat($1) },
        range: draft.gramsRange, step: SettingsTargetDraft.gramStep, id: "fat")
      carbsRow
    } header: {
      Text("Daily targets")
        .foregroundStyle(Color.primary)
    }

    Section {
      DisclosureGroup {
        rangeSteppers
      } label: {
        Text("Ranges")
      }
      .accessibilityIdentifier("\(identifierPrefix)-ranges")
    } footer: {
      Text("Days inside a range count as on target.")
        .foregroundStyle(Color.primary)
    }

    Section {
      ForEach(BandMode.allCases, id: \.self) { mode in
        SettingsChoiceRow(
          title: SettingsBandFormat.modeTitle(mode, unitSystem: unitSystem),
          isSelected: draft.bandMode == mode,
          identifier: "\(identifierPrefix)-band-\(mode.rawValue)"
        ) {
          draft.setBandMode(mode)
        }
      }
      bandStepper(
        title: String(localized: "Slowest", comment: "Lower end of the weekly gain band."),
        amount: draft.bandMin, value: binding(\.bandMin) { $0.setBandMin($1) },
        range: draft.bandMinRange, id: "band-min")
      bandStepper(
        title: String(localized: "Fastest", comment: "Upper end of the weekly gain band."),
        amount: draft.bandMax, value: binding(\.bandMax) { $0.setBandMax($1) },
        range: draft.bandMaxRange, id: "band-max")
      if let reason = reasons?.band {
        SettingsNote(text: reason)
      }
      if let hint = reasons?.percentBandHint {
        SettingsNote(text: hint, systemImage: "lightbulb")
          .accessibilityIdentifier("\(identifierPrefix)-percent-hint")
      }
    } header: {
      Text("Weekly gain band")
        .foregroundStyle(Color.primary)
    }
  }

  // MARK: Rows

  private var carbsRow: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text("Carbs")
      Text(GainFormat.grams(draft.values.carbs))
        .gainNumberFont(.title3)
        .accessibilityHidden(true)
      if draft.values.carbs <= 0 {
        Text("Protein and fat use all the calories, so there is no room for carbs.")
          .font(.subheadline)
      } else if let reason = reasons?.carbs {
        Text(reason)
          .font(.subheadline)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(minHeight: 44, alignment: .leading)
    .accessibilityElement(children: .combine)
    .accessibilityValue(GainFormat.gramsSpoken(draft.values.carbs))
    .accessibilityIdentifier("\(identifierPrefix)-carbs")
  }

  @ViewBuilder
  private var rangeSteppers: some View {
    rangeStepper(
      title: String(localized: "Calories, lowest", comment: "Bottom of the calorie range."),
      amount: draft.values.caloriesMin, unit: .kcal,
      value: binding(\.values.caloriesMin) { $0.setCaloriesMin($1) },
      range: draft.caloriesMinRange, step: SettingsTargetDraft.calorieStep, id: "calories-min")
    rangeStepper(
      title: String(localized: "Calories, highest", comment: "Top of the calorie range."),
      amount: draft.values.caloriesMax, unit: .kcal,
      value: binding(\.values.caloriesMax) { $0.setCaloriesMax($1) },
      range: draft.caloriesMaxRange, step: SettingsTargetDraft.calorieStep, id: "calories-max")
    rangeStepper(
      title: String(localized: "Protein, lowest", comment: "Bottom of the protein range."),
      amount: draft.values.proteinMin, unit: .grams,
      value: binding(\.values.proteinMin) { $0.setProteinMin($1) },
      range: draft.proteinMinRange, step: SettingsTargetDraft.gramStep, id: "protein-min")
    rangeStepper(
      title: String(localized: "Protein, highest", comment: "Top of the protein range."),
      amount: draft.values.proteinMax, unit: .grams,
      value: binding(\.values.proteinMax) { $0.setProteinMax($1) },
      range: draft.proteinMaxRange, step: SettingsTargetDraft.gramStep, id: "protein-max")
    rangeStepper(
      title: String(localized: "Fat, lowest", comment: "Bottom of the fat range."),
      amount: draft.values.fatMin, unit: .grams,
      value: binding(\.values.fatMin) { $0.setFatMin($1) },
      range: draft.fatMinRange, step: SettingsTargetDraft.gramStep, id: "fat-min")
    rangeStepper(
      title: String(localized: "Fat, highest", comment: "Top of the fat range."),
      amount: draft.values.fatMax, unit: .grams,
      value: binding(\.values.fatMax) { $0.setFatMax($1) },
      range: draft.fatMaxRange, step: SettingsTargetDraft.gramStep, id: "fat-max")
  }

  private func stepperRow(
    title: String, amount: Double, unit: NutrientUnit, reason: String?, value: Binding<Double>,
    range: ClosedRange<Double>, step: Double, id: String
  ) -> some View {
    Stepper(value: value, in: range, step: step) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
        Text(GainFormat.format(amount, unit: unit))
          .gainNumberFont(.title3)
          .accessibilityHidden(true)
        if let reason {
          Text(reason)
            .font(.subheadline)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityValue(GainFormat.format(amount, unit: unit, spoken: true))
    .accessibilityIdentifier("\(identifierPrefix)-\(id)")
  }

  private func rangeStepper(
    title: String, amount: Double, unit: NutrientUnit, value: Binding<Double>,
    range: ClosedRange<Double>, step: Double, id: String
  ) -> some View {
    Stepper(value: value, in: range, step: step) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
        Text(GainFormat.format(amount, unit: unit))
          .gainNumberFont(.body)
          .accessibilityHidden(true)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityValue(GainFormat.format(amount, unit: unit, spoken: true))
    .accessibilityIdentifier("\(identifierPrefix)-\(id)")
  }

  private func bandStepper(
    title: String, amount: Double, value: Binding<Double>, range: ClosedRange<Double>, id: String
  ) -> some View {
    let text = SettingsBandFormat.bound(amount, mode: draft.bandMode, unitSystem: unitSystem)
    return Stepper(value: value, in: range, step: SettingsTargetDraft.bandStep) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
        Text(text)
          .gainNumberFont(.body)
          .accessibilityHidden(true)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityValue(text)
    .accessibilityIdentifier("\(identifierPrefix)-\(id)")
  }

  /// A binding that reads one value and writes through the draft's rules.
  private func binding(
    _ keyPath: KeyPath<SettingsTargetDraft, Double>,
    set: @escaping (inout SettingsTargetDraft, Double) -> Void
  ) -> Binding<Double> {
    Binding(
      get: { draft[keyPath: keyPath] },
      set: { newValue in
        var copy = draft
        set(&copy, newValue)
        draft = copy
      })
  }
}

/// Current targets as read-only rows: Settings and the imported-targets step.
struct SettingsTargetSummaryRows: View {
  let values: TargetValues
  let bandMode: BandMode
  let bandMin: Double
  let bandMax: Double
  let unitSystem: UnitSystem

  var body: some View {
    row(
      String(localized: "Calories", comment: "Target name."), GainFormat.kcal(values.calories),
      spoken: GainFormat.kcalSpoken(values.calories),
      range: rangeText(values.caloriesMin, values.caloriesMax, .kcal))
    row(
      String(localized: "Protein", comment: "Target name."), GainFormat.grams(values.protein),
      spoken: GainFormat.gramsSpoken(values.protein),
      range: rangeText(values.proteinMin, values.proteinMax, .grams))
    row(
      String(localized: "Fat", comment: "Target name."), GainFormat.grams(values.fat),
      spoken: GainFormat.gramsSpoken(values.fat),
      range: rangeText(values.fatMin, values.fatMax, .grams))
    row(
      String(localized: "Carbs", comment: "Target name."), GainFormat.grams(values.carbs),
      spoken: GainFormat.gramsSpoken(values.carbs), range: nil)
    row(
      String(localized: "Weekly gain band", comment: "Target name."),
      SettingsBandFormat.range(
        min: bandMin, max: bandMax, mode: bandMode, unitSystem: unitSystem),
      spoken: nil, range: nil)
  }

  private func rangeText(_ low: Double, _ high: Double, _ unit: NutrientUnit) -> String {
    let lowText = GainFormat.number(low)
    let highText = GainFormat.format(high, unit: unit)
    return String(
      localized: "Range \(lowText) to \(highText)",
      comment: "A target's range, like Range 3,100 to 3,400 kcal.")
  }

  private func row(_ title: String, _ value: String, spoken: String?, range: String?) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
      Text(value)
        .gainNumberFont(.title3)
      if let range {
        Text(range)
          .font(.subheadline)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(minHeight: 44, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue([spoken ?? value, range].compactMap { $0 }.joined(separator: ", "))
  }
}

import GainCore
import GainData
import GainUI
import SwiftUI

// Steps 1 to 4: welcome, age, body, daily life (03 Onboarding).

/// Step 1: the promise, the not-medical-advice statement, and "Import from the CLI".
struct OnboardingWelcomeStep: View {
  let onboarding: OnboardingModel
  @Environment(AppModel.self) private var model
  @State private var showsDisclaimer = false
  @State private var showsImport = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        Image(systemName: "leaf.fill")
          .font(.system(.largeTitle))
          .foregroundStyle(GainColor.accentFuel)
          .accessibilityHidden(true)
        Text("MuscleTrack")
          .font(.largeTitle.bold())
          .accessibilityAddTraits(.isHeader)
        Text("Eat enough to grow, one small change at a time.")
          .font(.title2)
        Text(
          "Setup takes about two minutes. Everything stays on this iPhone, and in exports or backups you make."
        )
        .font(.body)
        Button {
          showsDisclaimer = true
        } label: {
          Label("Not medical advice", systemImage: "info.circle")
            .frame(minHeight: 44)
        }
        .tint(GainColor.accentFuel)
        .accessibilityIdentifier("onboarding-disclaimer")
        NavigationLink {
          MethodScreen(numbersLightOverride: onboarding.numbersLight)
        } label: {
          Label("How the numbers work", systemImage: "function")
            .frame(minHeight: 44)
        }
        .tint(GainColor.accentFuel)
        .accessibilityIdentifier("onboarding-method")
        if onboarding.hasImportedTargets || onboarding.existingMealCount > 0 {
          SettingsNote(
            text: String(
              localized: "Your imported targets and meals are kept.",
              comment: "Onboarding welcome, after a CLI import."),
            systemImage: "checkmark.circle")
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(20)
    }
    .toolbarVisibility(.hidden, for: .navigationBar)
    .onboardingActions(background: Color(uiColor: .systemBackground)) {
      OnboardingPrimaryButton(
        title: String(localized: "Get started", comment: "Onboarding welcome button."),
        identifier: "onboarding-get-started"
      ) {
        onboarding.advance(from: .welcome)
      }
      Button {
        showsImport = true
      } label: {
        // Primary text on the light accent fill (the accent-coloured label measured under
        // 4.5 : 1 there). Not glass: the action area is not a floating control.
        Text("Import from the CLI")
          .font(.headline)
          .foregroundStyle(Color.primary)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.bordered)
      .tint(GainColor.accentFuel)
      .controlSize(.large)
      .accessibilityIdentifier("onboarding-import")
    }
    .sheet(isPresented: $showsDisclaimer) {
      NavigationStack {
        SettingsDisclaimerView()
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button(role: .close) { showsDisclaimer = false }
                .accessibilityIdentifier("close-disclaimer")
            }
          }
      }
    }
    .sheet(isPresented: $showsImport, onDismiss: refresh) {
      CLIImportSheet(onFinished: {
        showsImport = false
        refresh()
      })
    }
  }

  private func refresh() {
    onboarding.refresh(from: model.context, today: model.today())
  }
}

/// Step 2: year of birth (06 age gate).
struct OnboardingAgeStep: View {
  @Bindable var onboarding: OnboardingModel
  @FocusState private var fieldFocused: Bool

  var body: some View {
    Form {
      Section {
        // Vertical axis: the field grows with Dynamic Type instead of clipping its text.
        TextField(
          text: $onboarding.birthYearText,
          prompt: Text("For example, 1995"),
          axis: .vertical
        ) {
          Text("Year of birth")
        }
        .keyboardType(.numberPad)
        .textContentType(nil)
        .focused($fieldFocused)
        .frame(minHeight: 44)
        .accessibilityIdentifier("onboarding-birth-year")
      } header: {
        Text("Year of birth")
          .foregroundStyle(Color.primary)
      } footer: {
        Text("Only the year. MuscleTrack is made for adults.")
          .foregroundStyle(Color.primary)
      }

      if onboarding.birthYear != nil, !onboarding.isAdult, let year = onboarding.adultFromYear {
        Section {
          SettingsNote(
            text: SettingsCopy.notAdultYetMessage(adultFromYear: year), systemImage: "info.circle"
          )
          .accessibilityIdentifier("onboarding-not-adult-note")
        }
      }
    }
    .navigationTitle("Your age")
    .onboardingKeyboardDone { fieldFocused = false }
    .onboardingActions {
      OnboardingMissingHint(onboarding: onboarding, step: .age)
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-age"
      ) {
        onboarding.advance(from: .age)
      }
    }
  }
}

/// Step 3: height, weight, sex option and units. Stored metric (01).
struct OnboardingBodyStep: View {
  @Bindable var onboarding: OnboardingModel
  @FocusState private var focusedField: String?

  var body: some View {
    Form {
      Section {
        ForEach(UnitSystem.allCases, id: \.self) { system in
          SettingsChoiceRow(
            title: SettingsCopy.units(system),
            isSelected: onboarding.unitSystem == system,
            identifier: "onboarding-units-\(system.rawValue)"
          ) {
            onboarding.setUnitSystem(system)
          }
        }
      } header: {
        Text("Units")
          .foregroundStyle(Color.primary)
      }

      Section {
        heightFields
        weightField
        if let older = onboarding.olderWeighIn {
          SettingsNote(
            text: Self.lastWeighInHint(
              kg: older.kg, day: older.day, unitSystem: onboarding.unitSystem),
            systemImage: "scalemass"
          )
          .accessibilityIdentifier("onboarding-last-weigh-in")
        }
      } header: {
        Text("Height and weight")
          .foregroundStyle(Color.primary)
      } footer: {
        Text("Today's weight is saved as your first weigh-in.")
          .foregroundStyle(Color.primary)
      }

      Section {
        ForEach(SexOption.allCases, id: \.self) { option in
          SettingsChoiceRow(
            title: SettingsCopy.sex(option),
            isSelected: onboarding.sex == option,
            identifier: "onboarding-sex-\(option.rawValue)"
          ) {
            onboarding.sex = option
          }
        }
      } header: {
        Text("Sex")
          .foregroundStyle(Color.primary)
      } footer: {
        Text("Used only to estimate your energy needs.")
          .foregroundStyle(Color.primary)
      }
    }
    .navigationTitle("About you")
    .onboardingKeyboardDone { focusedField = nil }
    .onboardingActions {
      OnboardingMissingHint(onboarding: onboarding, step: .body)
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-body"
      ) {
        onboarding.advance(from: .body)
      }
    }
  }

  @ViewBuilder
  private var heightFields: some View {
    switch onboarding.unitSystem {
    case .metric:
      numberField(
        title: String(localized: "Height", comment: "Onboarding field."),
        unit: String(localized: "cm", comment: "Unit after the height field."),
        spoken: String(localized: "Height in centimetres", comment: "VoiceOver label."),
        text: $onboarding.heightCmText, id: "onboarding-height-cm", decimals: false)
    case .imperial:
      numberField(
        title: String(localized: "Height, feet", comment: "Onboarding field."),
        unit: String(localized: "ft", comment: "Unit after the feet field."),
        spoken: String(localized: "Height, feet", comment: "VoiceOver label."),
        text: $onboarding.heightFeetText, id: "onboarding-height-ft", decimals: false)
      numberField(
        title: String(localized: "Height, inches", comment: "Onboarding field."),
        unit: String(localized: "in", comment: "Unit after the inches field."),
        spoken: String(localized: "Height, inches", comment: "VoiceOver label."),
        text: $onboarding.heightInchesText, id: "onboarding-height-in", decimals: false)
    }
  }

  /// "Last weigh-in: 72.4 kg on 3 Oct.": an older weigh-in, shown instead of pre-filling it.
  static func lastWeighInHint(
    kg: Double, day: DayKey, unitSystem: UnitSystem, calendar: Calendar = .autoupdatingCurrent,
    locale: Locale = .autoupdatingCurrent
  ) -> String {
    let weight = GainFormat.weight(kg: kg, unitSystem: unitSystem, locale: locale)
    let date = day.noon(calendar: calendar).formatted(
      Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        .day().month(.abbreviated))
    return String(
      localized: "Last weigh-in: \(weight) on \(date).",
      comment: "Onboarding: an older weigh-in, not pre-filled. Arguments: weight and a date.")
  }

  private var weightField: some View {
    let metric = onboarding.unitSystem == .metric
    return numberField(
      title: String(localized: "Weight", comment: "Onboarding field."),
      unit: metric
        ? String(localized: "kg", comment: "Unit after the weight field.")
        : String(localized: "lb", comment: "Unit after the weight field."),
      spoken: metric
        ? String(localized: "Weight in kilograms", comment: "VoiceOver label.")
        : String(localized: "Weight in pounds", comment: "VoiceOver label."),
      text: $onboarding.weightText, id: "onboarding-weight", decimals: true)
  }

  private func numberField(
    title: String, unit: String, spoken: String, text: Binding<String>, id: String,
    decimals: Bool
  ) -> some View {
    LabeledContent {
      HStack(spacing: 6) {
        TextField(text: text, prompt: Text(verbatim: "0")) {
          Text(spoken)
        }
        .keyboardType(decimals ? .decimalPad : .numberPad)
        .multilineTextAlignment(.trailing)
        .foregroundStyle(Color.primary)
        .focused($focusedField, equals: id)
        .accessibilityIdentifier(id)
        Text(unit)
          .foregroundStyle(Color.primary)
          .accessibilityHidden(true)
      }
    } label: {
      Text(title)
        .accessibilityHidden(true)
    }
    .frame(minHeight: 44)
  }
}

/// Step 4: activity as plain situations (02 §2) and training experience.
struct OnboardingDailyLifeStep: View {
  @Bindable var onboarding: OnboardingModel

  var body: some View {
    Form {
      Section {
        ForEach(ActivityLevel.allCases, id: \.self) { level in
          SettingsChoiceRow(
            title: SettingsCopy.activity(level),
            isSelected: onboarding.activity == level,
            identifier: "onboarding-activity-\(level.rawValue)"
          ) {
            onboarding.activity = level
          }
        }
      } header: {
        Text("A typical week")
          .foregroundStyle(Color.primary)
      }

      Section {
        ForEach(TrainingExperience.allCases, id: \.self) { level in
          SettingsChoiceRow(
            title: SettingsCopy.experience(level),
            detail: SettingsCopy.experienceDetail(level),
            isSelected: onboarding.experience == level,
            identifier: "onboarding-experience-\(level.rawValue)"
          ) {
            onboarding.experience = level
          }
        }
      } header: {
        Text("Training experience")
          .foregroundStyle(Color.primary)
      }
    }
    .navigationTitle("Daily life")
    .onboardingActions {
      OnboardingMissingHint(onboarding: onboarding, step: .dailyLife)
      OnboardingPrimaryButton(
        title: String(localized: "Continue", comment: "Onboarding button."),
        identifier: "onboarding-continue-dailyLife"
      ) {
        onboarding.advance(from: .dailyLife)
      }
    }
  }
}

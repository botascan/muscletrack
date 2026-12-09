import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Profile and units: year of birth, sex option, height, activity, experience and units.
/// Storage stays metric (01). Changing these never changes targets on its own. A height change
/// runs the low-BMI doctor prompt with the latest weigh-in, as onboarding does (06).
struct SettingsProfileView: View {
  @Environment(AppModel.self) private var model
  @Query(sort: \Profile.createdAt) private var profiles: [Profile]
  @State private var birthYearText = ""
  @State private var heightCmText = ""
  @State private var heightFeetText = ""
  @State private var heightInchesText = ""
  @State private var loaded = false
  @State private var failed = false
  /// The doctor prompt raised by a height change in this visit, until dismissed.
  @State private var prompt: DoctorPrompt?

  var body: some View {
    Form {
      if let profile = profiles.first {
        Section {
          LabeledContent {
            TextField(text: $birthYearText, prompt: Text(verbatim: "1995")) {
              Text("Year of birth")
            }
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(Color.primary)
            .accessibilityIdentifier("settings-birth-year")
            .onChange(of: birthYearText) { _, text in saveBirthYear(text) }
          } label: {
            Text("Year of birth")
              .accessibilityHidden(true)
          }
          .frame(minHeight: 44)
        } footer: {
          Text("Only the year. Targets and coaching are for adults.")
            .foregroundStyle(Color.primary)
        }

        Section {
          ForEach(UnitSystem.allCases, id: \.self) { system in
            SettingsChoiceRow(
              title: SettingsCopy.units(system), isSelected: profile.unitSystem == system,
              identifier: "settings-units-\(system.rawValue)"
            ) {
              write { $0.unitSystem = system }
              fillHeight(profile.heightCm, system)
            }
          }
        } header: {
          Text("Units")
            .foregroundStyle(Color.primary)
        }

        Section {
          heightFields(profile)
          if let prompt {
            promptRows(prompt)
          }
        } header: {
          Text("Height")
            .foregroundStyle(Color.primary)
        }

        Section {
          ForEach(SexOption.allCases, id: \.self) { option in
            SettingsChoiceRow(
              title: SettingsCopy.sex(option), isSelected: profile.sex == option,
              identifier: "settings-sex-\(option.rawValue)"
            ) {
              write { $0.sex = option }
            }
          }
        } header: {
          Text("Sex")
            .foregroundStyle(Color.primary)
        } footer: {
          Text("Used only to estimate your energy needs.")
            .foregroundStyle(Color.primary)
        }

        Section {
          ForEach(ActivityLevel.allCases, id: \.self) { level in
            SettingsChoiceRow(
              title: SettingsCopy.activity(level), isSelected: profile.activity == level,
              identifier: "settings-activity-\(level.rawValue)"
            ) {
              write { $0.activity = level }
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
              isSelected: profile.experience == level,
              identifier: "settings-experience-\(level.rawValue)"
            ) {
              write { $0.experience = level }
            }
          }
        } header: {
          Text("Training experience")
            .foregroundStyle(Color.primary)
        } footer: {
          Text("Changing these does not change your targets. Change them in Targets and band.")
            .foregroundStyle(Color.primary)
        }
      }
    }
    .navigationTitle("Profile and units")
    .onAppear(perform: load)
    .alert("The change could not be saved", isPresented: $failed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Please try again.")
    }
  }

  @ViewBuilder
  private func heightFields(_ profile: Profile) -> some View {
    switch profile.unitSystem {
    case .metric:
      field(
        title: String(localized: "Height, cm", comment: "Settings field."),
        spoken: String(localized: "Height in centimetres", comment: "VoiceOver label."),
        text: $heightCmText, id: "settings-height-cm")
    case .imperial:
      field(
        title: String(localized: "Height, feet", comment: "Settings field."),
        spoken: String(localized: "Height, feet", comment: "VoiceOver label."),
        text: $heightFeetText, id: "settings-height-ft")
      field(
        title: String(localized: "Height, inches", comment: "Settings field."),
        spoken: String(localized: "Height, inches", comment: "VoiceOver label."),
        text: $heightInchesText, id: "settings-height-in")
    }
  }

  private func field(title: String, spoken: String, text: Binding<String>, id: String)
    -> some View
  {
    LabeledContent {
      TextField(text: text, prompt: Text(verbatim: "0")) {
        Text(spoken)
      }
      .keyboardType(.numberPad)
      .multilineTextAlignment(.trailing)
      .foregroundStyle(Color.primary)
      .accessibilityIdentifier(id)
      .onChange(of: text.wrappedValue) { _, _ in saveHeight() }
    } label: {
      Text(title)
        .accessibilityHidden(true)
    }
    .frame(minHeight: 44)
  }

  /// The doctor prompt, calm and dismissible, with the same copy as onboarding.
  @ViewBuilder
  private func promptRows(_ prompt: DoctorPrompt) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(OnboardingPromptCopy.title(prompt))
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
      SettingsNote(
        text: OnboardingPromptCopy.body(prompt, hasTargets: true), systemImage: "stethoscope")
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("settings-prompt-\(prompt.rawValue)")
    Button {
      dismissPrompt(prompt)
    } label: {
      Text(String(localized: "Got it", comment: "Dismisses a doctor prompt."))
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
    .accessibilityIdentifier("settings-prompt-dismiss")
  }

  private func dismissPrompt(_ shown: DoctorPrompt) {
    write { SettingsDoctorPrompts.recordDismissal(shown, in: $0) }
    prompt = nil
  }

  // MARK: Writing

  private func load() {
    guard !loaded, let profile = profiles.first else { return }
    loaded = true
    if profile.birthYear > 0 {
      birthYearText = String(profile.birthYear)
    }
    fillHeight(profile.heightCm, profile.unitSystem)
  }

  private func fillHeight(_ cm: Double, _ system: UnitSystem) {
    guard cm > 0 else { return }
    let texts = Self.heightTexts(cm, system)
    switch system {
    case .metric:
      heightCmText = texts.first
    case .imperial:
      heightFeetText = texts.first
      heightInchesText = texts.second
    }
  }

  /// The field texts for a stored height: centimetres, or feet and whole inches.
  static func heightTexts(_ cm: Double, _ system: UnitSystem) -> (first: String, second: String) {
    switch system {
    case .metric:
      return (String(Int(cm.rounded())), "")
    case .imperial:
      let parts = Units.feetInches(fromCm: cm)
      let inches = Int(parts.inches.rounded())
      return inches == 12 ? (String(parts.feet + 1), "0") : (String(parts.feet), String(inches))
    }
  }

  /// Saves a complete, plausible year only, so typing never stores a half-typed year.
  private func saveBirthYear(_ text: String) {
    let today = model.today()
    guard let year = SettingsNumberParser.int(text),
      (today.year - OnboardingModel.oldestAge...today.year).contains(year),
      year != profiles.first?.birthYear
    else { return }
    write { $0.birthYear = year }
  }

  private func saveHeight() {
    guard let profile = profiles.first else { return }
    // Texts that only show the stored height (rounded for display) must not overwrite it.
    let shown = Self.heightTexts(profile.heightCm, profile.unitSystem)
    switch profile.unitSystem {
    case .metric:
      if heightCmText == shown.first { return }
    case .imperial:
      if heightFeetText == shown.first, heightInchesText == shown.second { return }
    }
    let cm: Double?
    switch profile.unitSystem {
    case .metric:
      cm = SettingsNumberParser.double(heightCmText)
    case .imperial:
      cm = SettingsNumberParser.int(heightFeetText).map { feet in
        Units.cm(feet: feet, inches: SettingsNumberParser.double(heightInchesText) ?? 0)
      }
    }
    guard let cm, OnboardingModel.heightRangeCm.contains(cm) else { return }
    write { $0.heightCm = cm }
    checkLowBMI(heightCm: cm)
  }

  /// 06: after a height change, the low-BMI doctor prompt with the latest weigh-in.
  private func checkLowBMI(heightCm: Double) {
    prompt = SettingsDoctorPrompts.lowBMI(
      profile: profiles.first, weightKg: WeighInRepository(context: model.context).latest()?.kg,
      heightCm: heightCm, today: model.today())
  }

  private func write(_ change: (Profile) -> Void) {
    do {
      try SettingsProfileWriter(context: model.context).update(change)
    } catch {
      failed = true
    }
  }
}

/// "Never suggest": exclusion categories the coach respects (02 §6), stored in
/// `Profile.exclusions`.
struct SettingsExclusionsView: View {
  @Environment(AppModel.self) private var model
  @Query(sort: \Profile.createdAt) private var profiles: [Profile]
  @Query(filter: #Predicate<Food> { !$0.archived }) private var foods: [Food]
  @State private var failed = false

  var body: some View {
    let profile = profiles.first
    let excluded = Set(profile?.exclusions ?? [])
    Form {
      Section {
        ForEach(categories(excluded), id: \.self) { category in
          Toggle(
            isOn: Binding(
              get: { excluded.contains(category) },
              set: { set(category, excluded: $0) })
          ) {
            Text(SettingsCopy.category(category))
          }
          .tint(GainColor.accentFuel)
          .accessibilityIdentifier("settings-exclusion-\(category)")
        }
      } footer: {
        Text("The coach won't suggest foods in these groups.")
          .foregroundStyle(Color.primary)
      }
    }
    .navigationTitle("Never suggest")
    .alert("The change could not be saved", isPresented: $failed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Please try again.")
    }
  }

  /// Categories from the food library, plus any already excluded, sorted by display name.
  private func categories(_ excluded: Set<String>) -> [String] {
    var all = Set(foods.flatMap(\.categories)).union(excluded)
    all.insert("dairy")
    return all.sorted {
      SettingsCopy.category($0).localizedStandardCompare(SettingsCopy.category($1))
        == .orderedAscending
    }
  }

  private func set(_ category: String, excluded isExcluded: Bool) {
    do {
      try SettingsProfileWriter(context: model.context).update { profile in
        var list = profile.exclusions.filter { $0 != category }
        if isExcluded { list.append(category) }
        profile.exclusions = list
      }
    } catch {
      failed = true
    }
  }
}

/// The screening and medical-condition answers, changeable with the same consequences as in
/// onboarding (06): "yes" turns numbers-light on, and the coach's target changes stay off.
struct SettingsWellbeingView: View {
  @Environment(AppModel.self) private var model
  @Query(sort: \Profile.createdAt) private var profiles: [Profile]
  @State private var failed = false

  var body: some View {
    let screening = profiles.first?.screening ?? .unanswered
    let medical = profiles.first?.medicalConditionReported ?? false
    Form {
      Section {
        Text(SettingsCopy.screeningQuestion)
          .font(.headline)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        ForEach([ScreeningAnswer.yes, .no, .skipped], id: \.self) { answer in
          SettingsChoiceRow(
            title: SettingsCopy.answer(answer),
            isSelected: screening == answer || (answer == .skipped && screening == .unanswered),
            identifier: "settings-screening-\(answer.rawValue)"
          ) {
            write { SettingsSafety.applyScreening(answer, to: $0) }
          }
        }
        if screening == .yes {
          SettingsNote(text: SettingsCopy.screeningYesMessage, systemImage: "heart")
            .accessibilityIdentifier("settings-screening-message")
        }
      } footer: {
        Text("Your answers stay on this iPhone, and in exports or backups you make.")
          .foregroundStyle(Color.primary)
      }

      Section {
        Text(SettingsCopy.medicalQuestion)
          .font(.headline)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        SettingsChoiceRow(
          title: SettingsCopy.answer(.yes), isSelected: medical,
          identifier: "settings-medical-yes"
        ) {
          write { $0.medicalConditionReported = true }
        }
        SettingsChoiceRow(
          title: SettingsCopy.answer(.no), isSelected: !medical,
          identifier: "settings-medical-no"
        ) {
          write { $0.medicalConditionReported = false }
        }
        if medical {
          SettingsNote(text: SettingsCopy.medicalYesMessage, systemImage: "stethoscope")
        }
      }
    }
    .navigationTitle("Eating and health")
    .alert("The change could not be saved", isPresented: $failed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Please try again.")
    }
  }

  private func write(_ change: (Profile) -> Void) {
    do {
      try SettingsProfileWriter(context: model.context).update(change)
    } catch {
      failed = true
    }
  }
}

import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Targets and band (03 Settings): the current targets, a way to change them, and the history
/// of every change with its source and reason, newest first. Adults only (06). In
/// numbers-light mode the figures stay hidden until the person asks to see them.
struct SettingsTargetsView: View {
  @Environment(AppModel.self) private var model
  @Query(sort: \Profile.createdAt) private var profiles: [Profile]
  @State private var revealed = false

  var body: some View {
    let _ = model.storeRevision
    let profile = profiles.first
    let today = model.today()
    let repository = TargetRepository(context: model.context)
    let history = repository.history()
    let current = repository.active(on: today) ?? history.first
    let unitSystem = profile?.unitSystem ?? .metric
    let hidesNumbers = (profile?.numbersLight ?? false) && !revealed

    List {
      if hidesNumbers {
        Section {
          SettingsNote(
            text: String(
              localized: "Numbers-light mode is on, so the figures are hidden here.",
              comment: "Targets screen in numbers-light mode."))
          Button("Show targets") {
            revealed = true
          }
          .frame(minHeight: 44)
          .accessibilityIdentifier("settings-targets-reveal")
        }
      } else if let current {
        Section {
          SettingsTargetSummaryRows(
            values: current.values, bandMode: current.bandMode, bandMin: current.bandMin,
            bandMax: current.bandMax, unitSystem: unitSystem)
        } header: {
          Text("Current targets")
            .foregroundStyle(Color.primary)
        }
        Section {
          NavigationLink {
            SettingsTargetEditView(mode: .change)
          } label: {
            Text("Change targets")
          }
          .accessibilityIdentifier("settings-targets-edit")
        } footer: {
          Text("When a backup folder is chosen, a backup is saved before the change.")
            .foregroundStyle(Color.primary)
        }
        historySection(history, unitSystem: unitSystem)
      } else {
        Section {
          SettingsNote(
            text: String(
              localized:
                "There are no targets yet. Starting targets come from your profile and your latest weight.",
              comment: "Targets screen when there are none (for example after turning 18)."))
          NavigationLink {
            SettingsTargetEditView(mode: .starting)
          } label: {
            Text("Set starting targets")
          }
          .accessibilityIdentifier("settings-targets-start")
        }
      }
    }
    .navigationTitle("Targets and band")
  }

  private func historySection(_ history: [TargetSet], unitSystem: UnitSystem) -> some View {
    Section {
      ForEach(history, id: \.persistentModelID) { set in
        SettingsTargetHistoryRow(target: set)
      }
    } header: {
      Text("History")
        .foregroundStyle(Color.primary)
    }
  }
}

/// One target change: when, who and why, and the main numbers.
private struct SettingsTargetHistoryRow: View {
  let target: TargetSet
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(dateText)
        .font(.headline)
      Text(SettingsTargetReason.display(target.reason))
        .fixedSize(horizontal: false, vertical: true)
      Text(numbers)
        .font(.subheadline)
        .gainNumberFont(.subheadline)
      Text(SettingsTargetReason.source(target.source))
        .font(.subheadline)
    }
    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("settings-history-row")
  }

  private var dateText: String {
    guard let day = DayKey(target.effectiveDayKey) else { return target.effectiveDayKey }
    let date = day.startDate(calendar: model.calendar, dayStartHour: 0)
    return String(
      localized: "From \(date.formatted(date: .abbreviated, time: .omitted))",
      comment: "Target history: the day a set of targets took effect.")
  }

  private var numbers: String {
    let kcal = GainFormat.kcal(target.calories)
    let protein = GainFormat.grams(target.protein)
    let fat = GainFormat.grams(target.fat)
    return String(
      localized: "\(kcal) · protein \(protein) · fat \(fat)",
      comment: "Target history numbers: calories, protein and fat.")
  }
}

/// Changes targets (manual) or sets starting targets for someone who has none yet. Saves a
/// backup first (04 Backup: before any target change), then writes a new target set effective
/// today, so history keeps every change. Carbs re-derive. Starting targets run the low-BMI
/// doctor prompt first, as onboarding does (06).
struct SettingsTargetEditView: View {
  enum Mode {
    case change, starting
  }

  let mode: Mode
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Query(sort: \Profile.createdAt) private var profiles: [Profile]
  @State private var draft: SettingsTargetDraft?
  @State private var note = ""
  @State private var weightText = ""
  @State private var failed = false
  /// The doctor prompt shown before starting targets are saved.
  @State private var prompt: DoctorPrompt?
  /// The person dismissed `prompt`; the save records it.
  @State private var promptDismissed = false

  var body: some View {
    let unitSystem = profiles.first?.unitSystem ?? .metric
    Form {
      if mode == .starting {
        Section {
          LabeledContent {
            TextField(text: $weightText, prompt: Text(verbatim: "0")) {
              if unitSystem == .metric {
                Text("Weight in kilograms")
              } else {
                Text("Weight in pounds")
              }
            }
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(Color.primary)
            .accessibilityIdentifier("settings-starting-weight")
            .onChange(of: weightText) { _, _ in propose() }
          } label: {
            if unitSystem == .metric {
              Text("Weight, kg")
            } else {
              Text("Weight, lb")
            }
          }
          .frame(minHeight: 44)
        } header: {
          Text("Your weight")
            .foregroundStyle(Color.primary)
        } footer: {
          Text("Uses your height, age, sex and daily life from Profile and units.")
            .foregroundStyle(Color.primary)
        }
      }

      if draft != nil {
        SettingsTargetEditorSections(
          draft: Binding(get: { draft ?? Self.placeholder }, set: { draft = $0 }),
          unitSystem: unitSystem, identifierPrefix: "settings")
        if mode == .change {
          Section {
            TextField(text: $note, prompt: Text("Optional")) {
              Text("Note")
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("settings-target-note")
          } header: {
            Text("Why the change")
              .foregroundStyle(Color.primary)
          } footer: {
            Text("Shown in your target history.")
              .foregroundStyle(Color.primary)
          }
        }
      }
    }
    .navigationTitle(mode == .change ? Text("Change targets") : Text("Starting targets"))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      // A plain glass bar button with primary text: the tinted prominent confirmation button
      // put white text on translucent orange, which failed the contrast audit.
      ToolbarItem(placement: .topBarTrailing) {
        Button(action: save) {
          Text("Save")
            .fontWeight(.semibold)
            .foregroundStyle(Color.primary)
        }
        .tint(Color.primary)
        .disabled(draft == nil)
        .accessibilityIdentifier("settings-target-save")
      }
    }
    .onAppear(perform: load)
    .alert("The targets could not be saved", isPresented: $failed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Please try again.")
    }
    .alert(
      prompt.map(OnboardingPromptCopy.title) ?? "",
      isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }),
      presenting: prompt
    ) { _ in
      Button(String(localized: "Got it", comment: "Dismisses a doctor prompt.")) {
        promptDismissed = true
        prompt = nil
        save()
      }
      .accessibilityIdentifier("settings-prompt-dismiss")
    } message: { shown in
      Text(OnboardingPromptCopy.body(shown, hasTargets: true))
    }
  }

  private static let placeholder = SettingsTargetDraft(
    values: .prototypeDefaults, bandMode: .kgPerWeek, bandMin: 0.25, bandMax: 0.5, bmr: nil)

  private var latestWeightKg: Double? {
    WeighInRepository(context: model.context).latest()?.kg
  }

  /// The typed starting weight in kg, when it is plausible.
  private var typedWeightKg: Double? {
    guard let profile = profiles.first, let value = SettingsNumberParser.double(weightText) else {
      return nil
    }
    let kg = profile.unitSystem == .metric ? value : Units.kg(fromPounds: value)
    return LogService.weightRangeKg.contains(kg) ? kg : nil
  }

  private func load() {
    guard draft == nil else { return }
    let profile = profiles.first
    let today = model.today()
    switch mode {
    case .change:
      let repository = TargetRepository(context: model.context)
      guard let current = repository.active(on: today) ?? repository.history().first else {
        return
      }
      let kg = latestWeightKg
      let bmr = SettingsTargetDraft.bmr(profile: profile, weightKg: kg, today: today)
      let maintenance = SettingsTargetDraft.maintenance(
        profile: profile, weightKg: kg, today: today)
      draft = SettingsTargetDraft(
        targetSet: current, bmr: bmr, maintenance: maintenance, weightKg: kg)
    case .starting:
      if weightText.isEmpty, let kg = latestWeightKg {
        let value = GainFormat.displayWeight(kg: kg, unitSystem: profile?.unitSystem ?? .metric)
        weightText = SettingsNumberParser.text(value)
      }
      propose()
    }
  }

  /// Starting targets from the profile and the typed weight (02 §2).
  private func propose() {
    guard mode == .starting else { return }
    guard let profile = profiles.first, let kg = typedWeightKg, profile.heightCm > 0,
      profile.birthYear > 0
    else {
      draft = nil
      return
    }
    let inputs = BodyInputs(
      weightKg: kg, heightCm: profile.heightCm,
      age: Safety.minimumAge(birthYear: profile.birthYear, today: model.today()), sex: profile.sex,
      activity: profile.activity, experience: profile.experience)
    draft = SettingsTargetDraft(proposal: StartingTargets.propose(inputs), weightKg: kg)
  }

  private func save() {
    guard let draft else { return }
    let today = model.today()
    // 06: the low-BMI doctor prompt before starting targets are first set, as in onboarding.
    if mode == .starting, !promptDismissed,
      let pending = SettingsDoctorPrompts.lowBMI(
        profile: profiles.first, weightKg: typedWeightKg, heightCm: profiles.first?.heightCm,
        today: today)
    {
      prompt = pending
      return
    }
    // 04 Backup: before any target change. A missing or unavailable folder does not block the
    // change; the Backup section shows the problem.
    BackupService(context: model.context, clock: model.clock, calendar: model.calendar)
      .backup(reason: .beforeTargetChange)
    let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
    let reason =
      mode == .starting
      ? SettingsTargetReason.startingInSettings
      : (trimmed.isEmpty ? SettingsTargetReason.settings : trimmed)
    do {
      try TargetRepository(context: model.context).apply(
        draft.values, bandMode: draft.bandMode, bandMin: draft.bandMin, bandMax: draft.bandMax,
        effective: today, source: .manual, reason: reason)
      if mode == .starting {
        try SettingsProfileWriter(context: model.context).update { profile in
          if profile.coachingStartDayKey == nil {
            profile.coachingStartDayKey = today.rawValue
          }
          if promptDismissed {
            SettingsDoctorPrompts.recordDismissal(.lowBMI, in: profile)
          }
        }
      }
      model.storeMayHaveChanged()
      dismiss()
    } catch {
      failed = true
    }
  }
}

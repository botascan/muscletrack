import GainCore
import GainData
import GainUI
import SwiftUI

/// The weigh-in sheet (03 Weigh-in sheet, 02 §3.1, F08). It owns its navigation stack.
///
/// The field opens with the last weight selected, so typing replaces it. One weigh-in per day:
/// a second manual entry replaces the first, and the sheet says what it replaces before the
/// person saves. A weight far from the recent ones is queried once, never dropped.
struct WeighInSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts: ToastCenter?
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  @State private var text = ""
  @State private var selection: TextSelection?
  @State private var day: DayKey?
  @State private var loaded = false
  @State private var problem: String?
  @State private var outlier: OutlierQuestion?
  /// A value the person already chose to keep after the outlier question: asked once.
  @State private var confirmedKg: Double?
  @FocusState private var fieldFocused: Bool

  private struct OutlierQuestion: Identifiable {
    let id = UUID()
    let title: String
  }

  var body: some View {
    let _ = model.storeRevision
    let today = model.today()
    let selectedDay = day ?? today
    let unitSystem = self.unitSystem
    let existing = WeighInRepository(context: model.context).weighIn(on: selectedDay)

    NavigationStack {
      Form {
        Section {
          weightField(unitSystem: unitSystem)
          if let existing {
            Text(
              verbatim: WeighInForm.replacesText(
                kg: existing.kg, measuredAt: existing.measuredAt, unitSystem: unitSystem,
                calendar: model.calendar, locale: locale)
            )
            .font(.subheadline)
            .accessibilityIdentifier("weigh-in-replaces")
          }
          IconText(systemImage: "sunrise") {
            Text("Weigh after waking and the bathroom, before eating or drinking.")
          }
          .font(.subheadline)
          .accessibilityIdentifier("weigh-in-guidance")
        }
        Section {
          Picker("Date", selection: dayBinding(today: today)) {
            ForEach(WeighInForm.selectableDays(today: today), id: \.self) { option in
              Text(
                verbatim: WeighInForm.dayLabel(
                  option, today: today, calendar: model.calendar, locale: locale)
              )
              .tag(option)
            }
          }
          .accessibilityIdentifier("weigh-in-date")
        } footer: {
          Group {
            Text("One weigh-in per day. You can add one for any of the last 7 days.")
          }
          .foregroundStyle(SubtleText.color)
        }
      }
      .navigationTitle("Weigh in")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", role: .cancel) { dismiss() }
            .accessibilityIdentifier("weigh-in-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") { save(confirmed: false) }
            .accessibilityIdentifier("weigh-in-save")
        }
      }
      .alert(
        Text(outlier?.title ?? ""), isPresented: isAskingAboutOutlier, presenting: outlier
      ) { _ in
        Button("Save") { save(confirmed: true) }
        Button("Change", role: .cancel) { fieldFocused = true }
      } message: { _ in
        Text("Save it anyway?")
      }
      .alert(
        "Not saved yet", isPresented: isShowingProblem, presenting: problem,
        actions: { _ in Button("OK") { fieldFocused = true } },
        message: { Text($0) }
      )
      .onAppear(perform: load)
    }
  }

  private func weightField(unitSystem: UnitSystem) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      TextField(text: $text, selection: $selection, prompt: Text(verbatim: "0.0")) {
        Text("Weight")
      }
      .keyboardType(.decimalPad)
      .font(.gainNumber(.largeTitle))
      .focused($fieldFocused)
      .accessibilityLabel(
        unitSystem == .metric ? Text("Weight in kilograms") : Text("Weight in pounds")
      )
      .accessibilityIdentifier("weigh-in-field")
      Text(verbatim: FoodUnitText.weight(unitSystem, locale: locale))
        .font(.title2)
        .foregroundStyle(SubtleText.color)
        .accessibilityHidden(true)
    }
    .frame(minHeight: 44)
  }

  // MARK: State

  private var profile: Profile? {
    ProfileRepository(context: model.context).current()
  }

  private var unitSystem: UnitSystem {
    profile?.unitSystem ?? .metric
  }

  private func dayBinding(today: DayKey) -> Binding<DayKey> {
    Binding(get: { day ?? today }, set: { day = $0 })
  }

  private var isAskingAboutOutlier: Binding<Bool> {
    Binding(get: { outlier != nil }, set: { if !$0 { outlier = nil } })
  }

  private var isShowingProblem: Binding<Bool> {
    Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
  }

  private func load() {
    guard !loaded else { return }
    loaded = true
    if let latest = WeighInRepository(context: model.context).latest() {
      text = WeighInForm.fieldText(kg: latest.kg, unitSystem: unitSystem, locale: locale)
      selection = TextSelection(range: text.startIndex..<text.endIndex)
    }
    fieldFocused = true
  }

  // MARK: Saving

  private func save(confirmed: Bool) {
    let units = unitSystem
    let today = model.today()
    let selectedDay = day ?? today
    guard let kg = WeighInForm.kg(from: text, unitSystem: units, locale: locale),
      LogService.weightRangeKg.contains(kg)
    else {
      problem = WeighInForm.rangeMessage(unitSystem: units, locale: locale)
      return
    }

    if confirmed {
      confirmedKg = kg
    } else if confirmedKg != kg {
      let range = WeighInForm.neighbourRange(of: selectedDay)
      let recent = WeighInRepository(context: model.context)
        .points(from: range.lowerBound, through: range.upperBound)
      if let distance = WeighInForm.outlierDistanceKg(newKg: kg, on: selectedDay, recent: recent) {
        outlier = OutlierQuestion(
          title: WeighInForm.outlierTitle(distanceKg: distance, unitSystem: units, locale: locale))
        return
      }
    }

    let measuredAt = WeighInForm.measuredAt(
      day: selectedDay, today: today, now: model.clock.now(), calendar: model.calendar)
    let service = model.logService
    do {
      let outcome = try service.recordWeighIn(
        kg: kg, on: selectedDay, measuredAt: measuredAt, source: .manual)
      switch outcome {
      case .inserted:
        toasts?.showUndo(String(localized: "Weigh-in saved", comment: "Toast after a weigh-in.")) {
          try? service.deleteWeighIn(on: selectedDay)
        }
      case .replaced(_, let previousKg, let previousMeasuredAt):
        toasts?.showUndo(
          String(
            localized: "Weigh-in replaced",
            comment: "Toast after a weigh-in replaced the day's earlier one.")
        ) {
          _ = try? service.recordWeighIn(
            kg: previousKg, on: selectedDay, measuredAt: previousMeasuredAt, source: .manual)
        }
      case .keptExisting:
        // The same weigh-in again: nothing changed, nothing to undo.
        break
      }
      dismiss()
    } catch {
      problem =
        (error as? LogError) == .invalidWeight
        ? WeighInForm.rangeMessage(unitSystem: units, locale: locale)
        : String(
          localized: "The weigh-in couldn't be saved just now. Try again.",
          comment: "Weigh-in sheet: an unexpected error while saving.")
    }
  }
}

#Preview("Weigh in") {
  WeighInSheetPreview()
}

#Preview("Weigh in, dark") {
  WeighInSheetPreview()
    .preferredColorScheme(.dark)
}

private struct WeighInSheetPreview: View {
  @State private var model = try! AppModel(
    launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))

  var body: some View {
    WeighInSheet()
      .environment(model)
  }
}

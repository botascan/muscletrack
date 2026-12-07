#if DEBUG
  import GainCore
  import GainData
  import SwiftData
  import SwiftUI

  /// Clock moves offered by the developer menu.
  enum DebugClockStep: CaseIterable {
    case backOneDay, forwardOneDay, forwardOneWeek, reset

    static let day: TimeInterval = 86_400

    /// The new total offset from the base clock.
    func offset(from current: TimeInterval) -> TimeInterval {
      switch self {
      case .backOneDay: current - Self.day
      case .forwardOneDay: current + Self.day
      case .forwardOneWeek: current + 7 * Self.day
      case .reset: 0
      }
    }

    var title: String {
      switch self {
      case .backOneDay: "−1 day"
      case .forwardOneDay: "+1 day"
      case .forwardOneWeek: "+1 week"
      case .reset: "Reset clock"
      }
    }

    var identifier: String {
      switch self {
      case .backOneDay: "debug-clock-back-day"
      case .forwardOneDay: "debug-clock-forward-day"
      case .forwardOneWeek: "debug-clock-forward-week"
      case .reset: "debug-clock-reset"
      }
    }
  }

  /// Developer actions, kept apart from the view so they can be tested.
  @MainActor
  enum DebugActions {
    static func move(_ step: DebugClockStep, model: AppModel) {
      model.setClockOffset(step.offset(from: model.clockOffset))
    }

    /// Replaces the store with a synthetic history ending yesterday.
    static func load(_ persona: DebugPersona, model: AppModel) throws {
      try model.loadPersona(persona)
      model.viewedDay = nil
    }

    /// Runs the de-duplication pass. Returns how many records it removed.
    static func deduplicate(model: AppModel) throws -> Int {
      let removed = try Deduplicator.run(model.context)
      model.storeMayHaveChanged()
      return removed
    }

    /// Erases every record, then seeds the food library so onboarding starts with foods.
    static func eraseAll(model: AppModel) throws {
      try SyntheticHistory.eraseAll(model.context)
      try Seeder.seedIfEmpty(model.context)
      model.viewedDay = nil
      model.storeMayHaveChanged()
    }

    static func describe(_ persona: DebugPersona) -> String {
      switch persona {
      case .freshStart: "Onboarded today, no history"
      case .seedMealsFourWeeks: "Five seed meals daily for 4 weeks, about 2,546 kcal"
      case .steadyGainer: "8 weeks at about 3,250 kcal, +0.35 kg a week"
      case .sparseLogger: "6 weeks, 2 or 3 logged days a week"
      case .noisyScale: "6 weeks on target, ±1 kg scale noise"
      case .taggedWeeks: "4 weeks with sick and travelling days"
      }
    }
  }

  /// The hidden developer menu (04 Debug tools). Debug builds only, so its text is verbatim and
  /// stays out of the String Catalog.
  struct DebugMenu: View {
    @Environment(AppModel.self) private var model
    @State private var status: String?
    @State private var pendingPersona: DebugPersona?
    @State private var confirmsErase = false

    var body: some View {
      List {
        Section {
          LabeledContent {
            Text(verbatim: model.today().rawValue)
              .monospacedDigit()
              .foregroundStyle(Color.primary)
          } label: {
            Text(verbatim: "Today")
          }
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("debug-today")
          LabeledContent {
            Text(verbatim: offsetText)
              .monospacedDigit()
              .foregroundStyle(Color.primary)
          } label: {
            Text(verbatim: "Clock offset")
          }
          .accessibilityElement(children: .combine)
          ForEach(DebugClockStep.allCases, id: \.self) { step in
            Button {
              DebugActions.move(step, model: model)
              status = "Clock moved. Today is \(model.today().rawValue)."
            } label: {
              Text(verbatim: step.title)
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier(step.identifier)
          }
        } header: {
          Text(verbatim: "Clock")
            .foregroundStyle(Color.primary)
        }

        Section {
          ForEach(DebugPersona.allCases, id: \.self) { persona in
            Button {
              pendingPersona = persona
            } label: {
              VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: persona.rawValue)
                  .foregroundStyle(.primary)
                Text(verbatim: DebugActions.describe(persona))
                  .font(.subheadline)
                  .foregroundStyle(.primary)
              }
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("debug-persona-\(persona.rawValue)")
          }
        } header: {
          Text(verbatim: "Synthetic histories")
            .foregroundStyle(Color.primary)
        } footer: {
          Text(verbatim: "Loading a history replaces everything in the store.")
            .foregroundStyle(Color.primary)
        }

        Section {
          LabeledContent {
            Text(verbatim: "\(model.storeRevision)")
              .monospacedDigit()
              .foregroundStyle(Color.primary)
          } label: {
            Text(verbatim: "Store revision")
          }
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("debug-store-revision")
          Button {
            do {
              let removed = try DebugActions.deduplicate(model: model)
              status = "De-duplication removed \(removed) records."
            } catch {
              status = "De-duplication did not complete: \(error)"
            }
          } label: {
            Text(verbatim: "Run de-duplication")
              .frame(minHeight: 44)
          }
          .accessibilityIdentifier("debug-deduplicate")
          Button(role: .destructive) {
            confirmsErase = true
          } label: {
            Text(verbatim: "Erase all data")
              .frame(minHeight: 44)
          }
          .accessibilityIdentifier("debug-erase-all")
        } header: {
          Text(verbatim: "Store")
            .foregroundStyle(Color.primary)
        }

        Section {
          Button {
          } label: {
            Text(verbatim: "Coach check-in states (phase 3)")
              .frame(minHeight: 44)
          }
          .disabled(true)
          .accessibilityIdentifier("debug-check-in-states")
        } header: {
          Text(verbatim: "Coach")
            .foregroundStyle(Color.primary)
        }

        if let status {
          Section {
            Text(verbatim: status)
              .accessibilityIdentifier("debug-status")
          }
        }
      }
      .navigationTitle(Text(verbatim: "Developer"))
      .confirmationDialog(
        Text(verbatim: "Replace all data?"),
        isPresented: Binding(
          get: { pendingPersona != nil }, set: { if !$0 { pendingPersona = nil } }),
        titleVisibility: .visible, presenting: pendingPersona
      ) { persona in
        Button(role: .destructive) {
          load(persona)
        } label: {
          Text(verbatim: "Load \(persona.rawValue)")
        }
        .accessibilityIdentifier("debug-persona-confirm")
        Button(role: .cancel) {
        } label: {
          Text(verbatim: "Cancel")
        }
      } message: { persona in
        Text(verbatim: "Everything in the store is replaced by \(persona.rawValue).")
      }
      .confirmationDialog(
        Text(verbatim: "Erase all data?"), isPresented: $confirmsErase, titleVisibility: .visible
      ) {
        Button(role: .destructive) {
          erase()
        } label: {
          Text(verbatim: "Erase all data")
        }
        .accessibilityIdentifier("debug-erase-confirm")
        Button(role: .cancel) {
        } label: {
          Text(verbatim: "Cancel")
        }
      } message: {
        Text(verbatim: "Every record is deleted and onboarding starts again.")
      }
    }

    private var offsetText: String {
      let days = model.clockOffset / DebugClockStep.day
      return days == 0 ? "none" : String(format: "%+.0f days", days)
    }

    private func load(_ persona: DebugPersona) {
      do {
        try DebugActions.load(persona, model: model)
        status = "Loaded \(persona.rawValue)."
      } catch {
        status = "Loading \(persona.rawValue) did not complete: \(error)"
      }
    }

    private func erase() {
      do {
        try DebugActions.eraseAll(model: model)
        status = "Erased."
      } catch {
        status = "Erasing did not complete: \(error)"
      }
    }
  }
#endif

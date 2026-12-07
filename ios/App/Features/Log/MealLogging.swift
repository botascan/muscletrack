import Foundation
import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI
import os

/// A saved meal, as a value for display.
struct MealItem: Identifiable, Hashable {
  let id: UUID
  let name: String
  let macros: Macros
  let componentCount: Int
  /// Logged on the day being viewed (a checkmark on Today).
  let isLogged: Bool

  /// Saved meals in order, with their macros and whether each was logged on `day`.
  static func load(context: ModelContext, day: DayKey) -> [MealItem] {
    let meals = MealRepository(context: context)
    let logged = meals.loggedMealIDs(on: day)
    return meals.all().map { meal in
      MealItem(
        id: meal.uuid, name: meal.name, macros: meals.macros(of: meal),
        componentCount: meal.orderedComponents.count { $0.food != nil },
        isLogged: logged.contains(meal.uuid))
    }
  }
}

/// Every log from Today and the Log sheet goes through here: the write through
/// `model.logService` to `model.logDay()`, then the Undo toast (03 Log sheet).
@MainActor
struct LogActions {
  let model: AppModel
  let toasts: ToastCenter

  /// Logs a saved meal. Returns false when nothing was logged (for example every component was
  /// set to zero).
  @discardableResult
  func logMeal(_ id: UUID, multiplier: MealMultiplier? = nil, overrides: [UUID: Double] = [:])
    throws -> Bool
  {
    guard let meal = MealRepository(context: model.context).meal(uuid: id) else {
      throw LogError.notFound
    }
    let name = meal.name
    let day = model.logDay()
    let tap = Self.mealTaps.batch(
      for: MealTapGuard.Key(
        mealID: id, day: day, multiplier: multiplier?.rawValue ?? 1, overrides: overrides),
      now: ProcessInfo.processInfo.systemUptime)
    let batch = tap.id
    // A second tap on the same meal within the window reuses the batch: `LogService` returns
    // the entries already written and writes nothing (04: "a double tap cannot double-log").
    let alreadyLogged = tap.reused && Self.hasEntries(inBatch: batch, context: model.context)
    let entries = try model.logService.logMeal(
      meal, multiplier: multiplier?.rawValue ?? 1, quantityOverrides: overrides,
      on: day, batchID: batch)
    guard !entries.isEmpty else { return false }
    // The toast of the first tap is still up.
    guard !alreadyLogged else { return true }
    let message: String
    if let multiplier {
      message = String(
        localized: "\(name) logged, \(multiplier.label)",
        comment: "Undo toast after logging a saved meal with a multiplier, like: Lunch logged, 2×")
    } else if !overrides.isEmpty {
      message = String(
        localized: "\(name) logged, changed this time",
        comment: "Undo toast after logging a saved meal with edited quantities.")
    } else {
      message = String(
        localized: "\(name) logged", comment: "Undo toast after logging a saved meal.")
    }
    let model = model
    toasts.showUndo(message) {
      Self.attempt { try model.logService.undoBatch(batch) }
    }
    return true
  }

  /// Logs `quantity` of a food. `entryID` belongs to the screen, so a second tap on Log
  /// writes nothing new.
  func logFood(_ food: Food, quantity: Double, entryID: UUID = UUID()) throws {
    let entry = try model.logService.logFood(
      food, quantity: quantity, on: model.logDay(), entryID: entryID)
    let id = entry.uuid
    let model = model
    toasts.showUndo(
      String(
        localized: "\(food.name) logged",
        comment: "Undo toast after logging a food. Argument: name."
      )
    ) {
      Self.attempt { try model.logService.deleteEntries([id]) }
    }
  }

  /// Logs a quick add (F24), marked as an estimate.
  /// `entryID` belongs to the screen, so a second tap on Log writes nothing new.
  func quickAdd(_ draft: QuickAddDraft, macros: Macros, entryID: UUID = UUID()) throws {
    let entry = try model.logService.quickAdd(
      name: draft.trimmedName, macros: macros, on: model.logDay(), entryID: entryID)
    let id = entry.uuid
    let model = model
    toasts.showUndo(
      String(localized: "Quick add logged", comment: "Undo toast after a quick add.")
    ) {
      Self.attempt { try model.logService.deleteEntries([id]) }
    }
  }

  /// Deletes entries with an Undo that restores them.
  func delete(_ ids: [UUID], name: String) throws {
    let snapshots = try model.logService.deleteEntries(ids)
    guard !snapshots.isEmpty else { return }
    let model = model
    toasts.showUndo(
      String(
        localized: "\(name) removed",
        comment: "Undo toast after deleting a logged entry. Argument: the entry's name.")
    ) {
      Self.attempt { try model.logService.restore(snapshots) }
    }
  }

  /// Runs an undo. An undo that cannot be saved leaves the log as it is; it is logged, never
  /// shown as an error on top of the toast that just closed.
  static func attempt(_ body: () throws -> Void) {
    do {
      try body()
    } catch {
      logger.error("Undo did not save: \(String(describing: error), privacy: .private)")
    }
  }

  private static let logger = Logger(subsystem: "MuscleTrack", category: "LogActions")

  /// The last meal tap, shared by Today and the Log sheet.
  private static var mealTaps = MealTapGuard()

  private static func hasEntries(inBatch batch: UUID, context: ModelContext) -> Bool {
    let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate { $0.batchID == batch })
    return ((try? context.fetchCount(descriptor)) ?? 0) > 0
  }
}

/// Gives a meal tap its batch UUID. The same meal, portion and day tapped again within
/// `window` seconds gets the same batch, so a double tap logs the meal once. Times are
/// monotonic seconds (system uptime), not the app's clock, which UI tests fix.
struct MealTapGuard {
  struct Key: Hashable {
    let mealID: UUID
    let day: DayKey
    let multiplier: Double
    let overrides: [UUID: Double]
  }

  /// How long a second tap counts as the same tap.
  static let window: TimeInterval = 1

  private var last: (key: Key, batch: UUID, at: TimeInterval)?

  /// The batch for a tap at `now`, and whether it is the previous tap's batch.
  mutating func batch(for key: Key, now: TimeInterval, make: () -> UUID = UUID.init)
    -> (id: UUID, reused: Bool)
  {
    if let last, last.key == key, now >= last.at, now - last.at < Self.window {
      return (last.batch, true)
    }
    let batch = make()
    last = (key, batch, now)
    return (batch, false)
  }
}

// MARK: - Problems

extension View {
  /// A calm alert when a write could not be saved. Nothing in the log changed in that case,
  /// because a failed save rolls back (DECISIONS.md).
  func writeProblemAlert(_ problem: Binding<Bool>) -> some View {
    alert(
      Text("Not saved", comment: "Alert title when a log entry could not be saved."),
      isPresented: problem
    ) {
      Button(role: .cancel) {
      } label: {
        Text("OK", comment: "Dismisses the not-saved alert.")
      }
    } message: {
      Text(
        "Your log is unchanged. Please try again.",
        comment: "Alert message when a log entry could not be saved.")
    }
  }
}

// MARK: - Long-press menu

extension View {
  /// The long-press menu of a saved meal (F03): ½×, 1.5×, 2× and "Edit this time", also
  /// offered to VoiceOver as actions.
  func mealActions(
    onMultiplier: @escaping (MealMultiplier) -> Void, onEditThisTime: @escaping () -> Void
  ) -> some View {
    contextMenu {
      ForEach(MealMultiplier.allCases) { multiplier in
        Button {
          onMultiplier(multiplier)
        } label: {
          Label(multiplier.menuTitle, systemImage: "multiply.circle")
        }
        .accessibilityLabel(multiplier.spokenTitle)
        .accessibilityIdentifier(multiplier.identifier)
      }
      Button {
        onEditThisTime()
      } label: {
        Label {
          Text("Edit this time", comment: "Long-press menu item: change a meal for this log only.")
        } icon: {
          Image(systemName: "slider.horizontal.3")
        }
      }
      .accessibilityIdentifier("meal-edit-this-time")
    }
    .accessibilityActions {
      ForEach(MealMultiplier.allCases) { multiplier in
        Button(multiplier.spokenTitle) { onMultiplier(multiplier) }
      }
      Button {
        onEditThisTime()
      } label: {
        Text("Edit this time", comment: "Long-press menu item: change a meal for this log only.")
      }
    }
  }
}

/// Which meal "Edit this time" is open for.
struct MealEditRequest: Identifiable, Hashable {
  let mealID: UUID
  var id: UUID { mealID }
}

// MARK: - Edit this time

/// Changes a saved meal's quantities for one log only (F03 "edit this time"), using
/// `quantityOverrides`. The saved meal stays unchanged.
struct EditThisTimeSheet: View {
  let mealID: UUID

  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts
  @Environment(\.dismiss) private var dismiss
  @State private var components: [ComponentDraft] = []
  @State private var mealName = ""
  @State private var texts: [UUID: String] = [:]
  @State private var loaded = false
  @State private var problem = false

  struct ComponentDraft: Identifiable, Hashable {
    let id: UUID
    let foodName: String
    let basis: FoodBasis
    let unitLabel: String
    let perBasis: Macros
    let saved: Double
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          ForEach(components) { component in
            componentRow(component)
          }
        } footer: {
          Group {
            Text(
              "This changes the meal for this log only. The saved meal stays the same. Set an item to 0 to leave it out.",
              comment: "Footer of the Edit this time sheet.")
          }
          .foregroundStyle(TodayColor.secondaryText)
        }
        if let total {
          Section {
            totalRow(total)
          }
        }
      }
      .navigationTitle(mealName)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .cancel) {
            dismiss()
          } label: {
            Text("Cancel", comment: "Closes a sheet without saving.")
          }
          .accessibilityIdentifier("edit-time-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button {
            log()
          } label: {
            Text("Log", comment: "Logs the meal with the changed quantities.")
              .foregroundStyle(GainColor.onAccentFuel)
          }
          .buttonStyle(.glassProminent)
          .disabled(overrides == nil || !logsSomething)
          .accessibilityIdentifier("edit-time-log")
        }
      }
      .writeProblemAlert($problem)
    }
    .task {
      guard !loaded else { return }
      load()
    }
  }

  private func componentRow(_ component: ComponentDraft) -> some View {
    FieldRow(label: Text(component.foodName), unit: component.unitLabel) {
      TextField(
        text: binding(for: component.id),
        prompt: Text(QuantityText.editing(component.saved))
      ) {
        Text(component.foodName)
      }
      .keyboardType(.decimalPad)
      .multilineTextAlignment(.trailing)
      .accessibilityIdentifier("edit-time-field-\(component.foodName)")
      .accessibilityLabel(
        QuantityFieldLabel.text(unit: component.unitLabel, name: component.foodName))
    }
  }

  private func totalRow(_ total: Macros) -> some View {
    LabeledContent {
      Text(totalText(total))
        .font(.gainNumber(.body))
        .multilineTextAlignment(.trailing)
    } label: {
      Text("This time", comment: "Label of the total of an edited meal.")
    }
    .accessibilityElement(children: .combine)
  }

  private func totalText(_ total: Macros) -> String {
    let protein = GainFormat.grams(total.protein)
    if isNumbersLight {
      return String(
        localized: "\(protein) protein", comment: "Protein amount, like 40 g protein.")
    }
    let kcal = GainFormat.kcal(total.kcal)
    return String(
      localized: "\(kcal) · \(protein) protein",
      comment: "Energy and protein of a meal or food, like 812 kcal · 40 g protein.")
  }

  private var isNumbersLight: Bool {
    _ = model.storeRevision
    return ProfileRepository(context: model.context).current()?.numbersLight ?? false
  }

  private func binding(for id: UUID) -> Binding<String> {
    Binding(
      get: { texts[id] ?? "" },
      set: { texts[id] = $0 })
  }

  private var original: [UUID: Double] {
    Dictionary(uniqueKeysWithValues: components.map { ($0.id, $0.saved) })
  }

  private var overrides: [UUID: Double]? {
    MealOverrides.make(original: original, edited: texts)
  }

  private var logsSomething: Bool {
    guard let overrides else { return false }
    return MealOverrides.logsSomething(original: original, overrides: overrides)
  }

  private var total: Macros? {
    guard let overrides else { return nil }
    return components.compactMap { component in
      LivePreview.macros(
        perBasis: component.perBasis, basis: component.basis,
        quantity: overrides[component.id] ?? component.saved)
    }.sum()
  }

  private func load() {
    guard let meal = MealRepository(context: model.context).meal(uuid: mealID) else { return }
    mealName = meal.name
    components = meal.orderedComponents.compactMap { component in
      guard let food = component.food else { return nil }
      return ComponentDraft(
        id: component.uuid, foodName: food.name, basis: food.basis,
        unitLabel: QuantityDefaults.unitLabel(basis: food.basis, unitName: food.unitName),
        perBasis: food.macrosPerBasis, saved: component.quantity)
    }
    texts = Dictionary(
      uniqueKeysWithValues: components.map { ($0.id, QuantityText.editing($0.saved)) })
    loaded = true
  }

  private func log() {
    guard let overrides else { return }
    do {
      try LogActions(model: model, toasts: toasts).logMeal(mealID, overrides: overrides)
      dismiss()
    } catch {
      problem = true
    }
  }
}

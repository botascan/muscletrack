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
  /// Logged on the viewed day. The Log sheet shows a checkmark; Today shows `loggedCount`.
  let isLogged: Bool
  /// How many times this meal was logged on the viewed day (one per batch).
  let loggedCount: Int

  /// Saved meals in order, with their macros and how often each was logged on `day`.
  static func load(context: ModelContext, day: DayKey) -> [MealItem] {
    let meals = MealRepository(context: context)
    let counts = MealServings.counts(MealServingRecord.load(context: context, day: day))
    return meals.all().map { meal in
      let count = counts[meal.uuid, default: 0]
      return MealItem(
        id: meal.uuid, name: meal.name, macros: meals.macros(of: meal),
        componentCount: meal.orderedComponents.count { $0.food != nil },
        isLogged: count > 0, loggedCount: count)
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
  ///
  /// `allowsRepeat` is the Today stepper's plus: each press is another serving, so it must not
  /// be swallowed as a double tap. A plain tap still reuses its batch within a second.
  @discardableResult
  func logMeal(
    _ id: UUID, multiplier: MealMultiplier? = nil, overrides: [UUID: Double] = [:],
    allowsRepeat: Bool = false
  ) throws -> Bool {
    guard let meal = MealRepository(context: model.context).meal(uuid: id) else {
      throw LogError.notFound
    }
    let name = meal.name
    let day = model.logDay()
    let tap: (id: UUID, reused: Bool)
    if allowsRepeat {
      tap = (UUID(), false)
    } else {
      tap = Self.mealTaps.batch(
        for: MealTapGuard.Key(
          mealID: id, day: day, multiplier: multiplier?.rawValue ?? 1, overrides: overrides),
        now: ProcessInfo.processInfo.systemUptime)
    }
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

  /// Logs one more serving of a meal already on the day, repeating that serving's quantities.
  @discardableResult
  func logAnotherServing(_ id: UUID) throws -> Bool {
    guard let meal = MealRepository(context: model.context).meal(uuid: id) else {
      throw LogError.notFound
    }
    let components = Self.servingComponents(meal)
    let today = MealServingRecord.load(context: model.context, day: model.logDay(), mealID: id)
    let saved = Dictionary(uniqueKeysWithValues: components.map { ($0.id, $0.saved) })
    if let repeated = MealServings.repeatQuantities(components: components, today: today),
      repeated != saved
    {
      return try logMeal(id, overrides: repeated, allowsRepeat: true)
    }
    return try logMeal(id, allowsRepeat: true)
  }

  /// Removes the latest serving of a meal on the logging day. One serving at a time, so the
  /// count can return to zero after several adds. The toast can put that serving back.
  func removeLatestServing(_ id: UUID) throws {
    guard let meal = MealRepository(context: model.context).meal(uuid: id) else {
      throw LogError.notFound
    }
    let records = MealServingRecord.load(
      context: model.context, day: model.logDay(), mealID: id)
    let ids = MealServings.latestEntryIDs(records)
    guard !ids.isEmpty else { return }
    try delete(ids, name: meal.name)
  }

  private static func servingComponents(_ meal: Meal) -> [MealServingComponent] {
    meal.orderedComponents.compactMap { component in
      guard let food = component.food else { return nil }
      return MealServingComponent(
        id: component.uuid, foodID: food.uuid, foodName: food.name, saved: component.quantity)
    }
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

// MARK: - Servings

/// One logged line of a saved meal, detached from the store so the count and prefill rules
/// can be tested on their own.
struct MealServingRecord: Equatable, Sendable {
  var entryID: UUID
  var mealID: UUID
  var foodID: UUID?
  var foodName: String
  var quantity: Double
  var batchID: UUID?
  var loggedAt: Date
}

extension MealServingRecord {
  /// Meal lines on `day`. `mealID` limits the result to one saved meal.
  @MainActor
  static func load(context: ModelContext, day: DayKey, mealID: UUID? = nil) -> [MealServingRecord]
  {
    JournalRepository(context: context).entries(on: day).compactMap { entry in
      guard let id = entry.mealID else { return nil }
      if let mealID, id != mealID { return nil }
      return MealServingRecord(
        entryID: entry.uuid, mealID: id, foodID: entry.food?.uuid, foodName: entry.foodName,
        quantity: entry.quantity, batchID: entry.batchID, loggedAt: entry.loggedAt)
    }
  }
}

/// A saved meal component, for matching a past log back onto the meal.
struct MealServingComponent: Equatable, Sendable {
  var id: UUID
  var foodID: UUID?
  var foodName: String
  var saved: Double
}

/// How many times a meal is logged, and which quantities to offer next.
///
/// A serving is one batch. Entries with no batch each count as their own serving. The latest
/// serving is the one with the newest `loggedAt`.
enum MealServings {
  /// Distinct servings of each meal.
  static func counts(_ records: [MealServingRecord]) -> [UUID: Int] {
    var batches: [UUID: Set<UUID>] = [:]
    var loose: [UUID: Int] = [:]
    for record in records {
      if let batchID = record.batchID {
        batches[record.mealID, default: []].insert(batchID)
      } else {
        loose[record.mealID, default: 0] += 1
      }
    }
    var result = loose
    for (mealID, ids) in batches {
      result[mealID, default: 0] += ids.count
    }
    return result
  }

  /// Amounts for the "what should be logged?" prompt. Yesterday's latest serving wins, and a
  /// component that serving left out is 0. No log yesterday keeps the saved meal.
  static func promptQuantities(
    components: [MealServingComponent], yesterday: [MealServingRecord]
  ) -> [UUID: Double] {
    servingQuantities(components: components, records: yesterday, absent: 0)
      ?? savedQuantities(components)
  }

  /// Amounts that repeat the latest serving already logged today. Nil when nothing is logged.
  static func repeatQuantities(
    components: [MealServingComponent], today: [MealServingRecord]
  ) -> [UUID: Double]? {
    servingQuantities(components: components, records: today, absent: 0)
  }

  /// Entry ids of the latest serving in `records` (pass one meal). Empty when there is none.
  static func latestEntryIDs(_ records: [MealServingRecord]) -> [UUID] {
    guard let key = latestServing(records) else { return [] }
    return records.compactMap { record in
      belongs(record, to: key) ? record.entryID : nil
    }
  }

  private static func savedQuantities(_ components: [MealServingComponent]) -> [UUID: Double] {
    Dictionary(uniqueKeysWithValues: components.map { ($0.id, $0.saved) })
  }

  private static func servingQuantities(
    components: [MealServingComponent], records: [MealServingRecord], absent: Double
  ) -> [UUID: Double]? {
    guard let key = latestServing(records) else { return nil }
    let lines = records.filter { belongs($0, to: key) }
    return Dictionary(
      uniqueKeysWithValues: components.map { component in
        (component.id, quantity(for: component, in: lines) ?? absent)
      })
  }

  private enum ServingKey: Equatable {
    case batch(UUID)
    case entry(UUID)
  }

  private struct Candidate {
    var at: Date
    var tie: String
    var key: ServingKey
  }

  private static func latestServing(_ records: [MealServingRecord]) -> ServingKey? {
    var batchAt: [UUID: Date] = [:]
    var loose: [Candidate] = []
    for record in records {
      if let batchID = record.batchID {
        if let existing = batchAt[batchID] {
          if record.loggedAt > existing { batchAt[batchID] = record.loggedAt }
        } else {
          batchAt[batchID] = record.loggedAt
        }
      } else {
        loose.append(
          Candidate(
            at: record.loggedAt, tie: record.entryID.uuidString, key: .entry(record.entryID)
          ))
      }
    }
    var best: Candidate?
    for (batchID, at) in batchAt {
      consider(
        Candidate(at: at, tie: batchID.uuidString, key: .batch(batchID)), best: &best)
    }
    for candidate in loose {
      consider(candidate, best: &best)
    }
    return best?.key
  }

  private static func consider(_ candidate: Candidate, best: inout Candidate?) {
    guard let current = best else {
      best = candidate
      return
    }
    if candidate.at > current.at || (candidate.at == current.at && candidate.tie > current.tie) {
      best = candidate
    }
  }

  private static func belongs(_ record: MealServingRecord, to key: ServingKey) -> Bool {
    switch key {
    case .batch(let id): return record.batchID == id
    case .entry(let id): return record.batchID == nil && record.entryID == id
    }
  }

  /// The food's own id wins. A log whose food was deleted still matches on the snapshot name.
  private static func quantity(
    for component: MealServingComponent, in records: [MealServingRecord]
  ) -> Double? {
    let ordered = records.sorted { lhs, rhs in
      if lhs.loggedAt != rhs.loggedAt { return lhs.loggedAt < rhs.loggedAt }
      return lhs.entryID.uuidString < rhs.entryID.uuidString
    }
    if let foodID = component.foodID, let found = ordered.last(where: { $0.foodID == foodID }) {
      return found.quantity
    }
    guard !component.foodName.isEmpty else { return nil }
    return ordered.last(where: { $0.foodName == component.foodName })?.quantity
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
  /// Today's add button: ask what to log, starting from yesterday's serving of this meal.
  var usesYesterday = false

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
    let foodID: UUID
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
        } header: {
          if usesYesterday {
            Text(
              "What should be logged?",
              comment: "Header of the sheet that asks what to log for a saved meal."
            )
            .foregroundStyle(TodayColor.secondaryText)
          }
        } footer: {
          Group {
            Text(footerText)
          }
          .foregroundStyle(TodayColor.secondaryText)
        }
        if let total {
          Section {
            totalRow(total)
          }
        }
      }
      .navigationTitle(sheetTitle)
      .accessibilityIdentifier(usesYesterday ? "log-meal-prompt" : "edit-this-time-sheet")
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

  private var sheetTitle: String {
    guard usesYesterday, !mealName.isEmpty else { return mealName }
    return String(
      localized: "Log \(mealName)",
      comment: "Title of the sheet that asks what to log for a saved meal. Argument: the meal name."
    )
  }

  private var footerText: String {
    if usesYesterday {
      return String(
        localized:
          "Filled in from yesterday when this meal was logged then. This does not change the saved meal. Set an item to 0 to leave it out.",
        comment: "Footer of the sheet that asks what to log for a saved meal.")
    }
    return String(
      localized:
        "This changes the meal for this log only. The saved meal stays the same. Set an item to 0 to leave it out.",
      comment: "Footer of the Edit this time sheet.")
  }

  private func load() {
    guard let meal = MealRepository(context: model.context).meal(uuid: mealID) else { return }
    mealName = meal.name
    components = meal.orderedComponents.compactMap { component in
      guard let food = component.food else { return nil }
      return ComponentDraft(
        id: component.uuid, foodID: food.uuid, foodName: food.name, basis: food.basis,
        unitLabel: QuantityDefaults.unitLabel(basis: food.basis, unitName: food.unitName),
        perBasis: food.macrosPerBasis, saved: component.quantity)
    }
    let serving = components.map {
      MealServingComponent(id: $0.id, foodID: $0.foodID, foodName: $0.foodName, saved: $0.saved)
    }
    let quantities: [UUID: Double]
    if usesYesterday {
      let records = MealServingRecord.load(
        context: model.context, day: model.logDay().adding(days: -1), mealID: mealID)
      quantities = MealServings.promptQuantities(components: serving, yesterday: records)
    } else {
      quantities = Dictionary(uniqueKeysWithValues: components.map { ($0.id, $0.saved) })
    }
    texts = Dictionary(
      uniqueKeysWithValues: quantities.map { ($0.key, QuantityText.editing($0.value)) })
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

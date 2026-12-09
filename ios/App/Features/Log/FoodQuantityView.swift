import GainCore
import GainData
import GainUI
import SwiftUI

/// How much of a food to log (F04). Opens with the last used amount selected, so a repeat
/// food takes three taps: open Log, tap the food, Log.
struct FoodQuantityView: View {
  let foodID: UUID
  /// Called after the entry was written (the Log sheet pops back to its list).
  let onLogged: () -> Void

  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts
  @State private var text = ""
  @State private var selection: TextSelection?
  @State private var food: FoodInfo?
  @State private var problem = false
  /// One entry per screen: a second tap on Log finds it and writes nothing (04).
  @State private var entryID = UUID()
  @FocusState private var focused: Bool

  struct FoodInfo: Hashable {
    let name: String
    let basis: FoodBasis
    let unitLabel: String
    let perBasis: Macros
    let initial: Double
  }

  var body: some View {
    Form {
      if let food {
        Section {
          FieldRow(
            label: Text("Amount", comment: "Label of the quantity field when logging a food."),
            unit: food.unitLabel
          ) {
            TextField(text: $text, selection: $selection) {
              Text("Amount", comment: "Label of the quantity field when logging a food.")
            }
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .focused($focused)
            .font(.gainNumber(.title3))
            .accessibilityIdentifier("quantity-field")
            .accessibilityLabel(QuantityFieldLabel.text(unit: food.unitLabel))
          }
        } footer: {
          Group {
            previewText(food)
          }
          .foregroundStyle(TodayColor.secondaryText)
        }
      }
    }
    .navigationTitle(food?.name ?? "")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        Button {
          log()
        } label: {
          Text("Log", comment: "Logs the food with the typed quantity.")
            .foregroundStyle(GainColor.onAccentFuel)
        }
        .buttonStyle(.glassProminent)
        .disabled(quantity == nil)
        .accessibilityIdentifier("quantity-log")
      }
    }
    .writeProblemAlert($problem)
    .task {
      guard food == nil else { return }
      load()
    }
  }

  private var quantity: Double? {
    QuantityText.positive(text)
  }

  @ViewBuilder
  private func previewText(_ food: FoodInfo) -> some View {
    if let macros = LivePreview.macros(
      perBasis: food.perBasis, basis: food.basis, quantity: quantity)
    {
      Text(previewString(macros))
        .font(.gainNumber(.subheadline))
        .accessibilityIdentifier("quantity-preview")
    } else {
      Text(
        "Type an amount above zero.",
        comment: "Shown under the quantity field when the amount cannot be logged.")
    }
  }

  private func previewString(_ macros: Macros) -> String {
    let protein = GainFormat.grams(macros.protein)
    if numbersLight {
      return String(
        localized: "\(protein) protein", comment: "Protein amount, like 40 g protein.")
    }
    let kcal = GainFormat.kcal(macros.kcal)
    return String(
      localized: "\(kcal) · \(protein) protein",
      comment: "Energy and protein of a meal or food, like 812 kcal · 40 g protein.")
  }

  private var numbersLight: Bool {
    _ = model.storeRevision
    return ProfileRepository(context: model.context).current()?.numbersLight ?? false
  }

  private func load() {
    guard let stored = FoodRepository(context: model.context).food(uuid: foodID) else { return }
    let info = FoodInfo(
      name: stored.name, basis: stored.basis,
      unitLabel: QuantityDefaults.unitLabel(basis: stored.basis, unitName: stored.unitName),
      perBasis: stored.macrosPerBasis,
      initial: QuantityDefaults.initial(basis: stored.basis, lastQuantity: stored.lastQuantity))
    food = info
    text = QuantityText.editing(info.initial)
    selection = TextSelection(range: text.startIndex..<text.endIndex)
    focused = true
  }

  private func log() {
    guard let quantity,
      let stored = FoodRepository(context: model.context).food(uuid: foodID)
    else { return }
    do {
      try LogActions(model: model, toasts: toasts).logFood(
        stored, quantity: quantity, entryID: entryID)
      onLogged()
    } catch {
      problem = true
    }
  }
}

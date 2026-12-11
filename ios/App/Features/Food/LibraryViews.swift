import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// Short macro summaries for library rows. Numbers-light mode leaves out every calorie figure
/// (06) and keeps the grams.
enum LibraryMacroText {
  /// `389 kcal · 17 g protein`, or `17 g protein` in numbers-light mode.
  static func short(_ m: Macros, numbersLight: Bool) -> String {
    let protein = String(
      localized: "\(GainFormat.grams(m.protein)) protein",
      comment: "Library rows: protein amount. The argument has its unit, like 17 g.")
    guard !numbersLight else { return protein }
    return String(
      localized: "\(GainFormat.kcal(m.kcal)) · \(protein)",
      comment: "Library rows: energy and protein, like 389 kcal · 17 g protein.")
  }

  /// The VoiceOver reading of `short`.
  static func shortSpoken(_ m: Macros, numbersLight: Bool) -> String {
    let protein = String(
      localized: "\(GainFormat.gramsSpoken(m.protein)) of protein",
      comment: "VoiceOver, library rows: protein amount, like 17 grams of protein.")
    guard !numbersLight else { return protein }
    return String(
      localized: "\(GainFormat.kcalSpoken(m.kcal)), \(protein)",
      comment: "VoiceOver, library rows: energy and protein.")
  }

  /// The basis a food's values are given for: `Per 100 g` or `Per egg`.
  static func basis(of food: Food) -> String {
    basis(food.basis, unitName: food.unitName)
  }

  static func basis(_ basis: FoodBasis, unitName: String) -> String {
    switch basis {
    case .per100g:
      String(localized: "Per 100 g", comment: "A food's values are given per 100 grams.")
    case .perUnit:
      String(
        localized: "Per \(unitName)",
        comment: "A food's values are given per unit. The argument is the unit, like egg.")
    }
  }
}

/// A food in the library list or the food picker.
struct FoodLibraryRow: View {
  let food: Food
  let numbersLight: Bool

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: food.name)
          .foregroundStyle(.primary)
        Text(
          verbatim:
            "\(LibraryMacroText.basis(of: food)) · \(LibraryMacroText.short(food.macrosPerBasis, numbersLight: numbersLight))"
        )
        .font(.subheadline)
        .foregroundStyle(SubtleText.color)
      }
      Spacer(minLength: 8)
      if food.favourite {
        Image(systemName: "star.fill")
          .foregroundStyle(GainColor.accentFuel)
          .accessibilityHidden(true)
      }
    }
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: food.name))
    .accessibilityValue(Text(spokenValue))
  }

  private var spokenValue: String {
    let values = String(
      localized:
        "\(LibraryMacroText.basis(of: food)), \(LibraryMacroText.shortSpoken(food.macrosPerBasis, numbersLight: numbersLight))",
      comment: "VoiceOver, food rows: the basis and the values, like Per 100 g, 389 kilocalories.")
    guard food.favourite else { return values }
    return String(
      localized: "Favourite. \(values)",
      comment: "VoiceOver, food rows: a favourite food. The argument is the basis and values.")
  }
}

/// The foods of a meal or the ingredients of a recipe: amounts, reorder and delete.
///
/// Reordering and deleting work with Edit (drag handles and delete buttons), swipe to delete,
/// and VoiceOver actions (Move up, Move down, Remove).
struct LibraryComponentsSection: View {
  @Binding var items: [LibraryComponentDraft]
  let title: Text
  let addTitle: Text
  let numbersLight: Bool
  /// Foods that may not be added (a recipe's own result food).
  let excluding: Set<PersistentIdentifier>
  let identifier: String

  @Environment(\.locale) private var locale

  var body: some View {
    Section {
      ForEach($items) { $item in
        LibraryComponentRow(item: $item, numbersLight: numbersLight)
          .accessibilityActions {
            Button("Move up") { items.moveItem(item.id, by: -1) }
            Button("Move down") { items.moveItem(item.id, by: 1) }
            Button("Remove") { items.removeAll { $0.id == item.id } }
          }
      }
      .onMove { items.move(fromOffsets: $0, toOffset: $1) }
      .onDelete { items.remove(atOffsets: $0) }

      NavigationLink {
        FoodPickerView(excluding: excluding) { food in
          items.appendFood(food, locale: locale)
        }
      } label: {
        Label {
          addTitle
        } icon: {
          Image(systemName: "plus.circle")
        }
      }
      .accessibilityIdentifier("\(identifier)-add")
    } header: {
      HStack {
        title
          .foregroundStyle(SubtleText.color)
          .fixedSize(horizontal: false, vertical: true)
        Spacer()
        if items.count > 0 {
          EditButton()
            .accessibilityIdentifier("\(identifier)-edit")
        }
      }
    }
  }
}

/// One food and its amount, editable in place.
private struct LibraryComponentRow: View {
  @Binding var item: LibraryComponentDraft
  let numbersLight: Bool

  @Environment(\.locale) private var locale
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let stacked = dynamicTypeSize.isAccessibilitySize
    let layout =
      stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
    layout {
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: item.food.name)
        if let macros = item.macros(locale: locale) {
          Text(LibraryMacroText.short(macros, numbersLight: numbersLight))
            .font(.footnote)
            .foregroundStyle(SubtleText.color)
            .accessibilityLabel(
              Text(LibraryMacroText.shortSpoken(macros, numbersLight: numbersLight)))
        }
      }
      if !stacked {
        Spacer(minLength: 8)
      }
      HStack(spacing: 6) {
        TextField(text: $item.quantity, prompt: Text(verbatim: "0")) {
          Text("Amount of \(item.food.name)")
        }
        .keyboardType(.decimalPad)
        .multilineTextAlignment(stacked ? .leading : .trailing)
        .font(.gainNumber(.body))
        .frame(minWidth: 56, maxWidth: stacked ? .infinity : 96)
        .accessibilityLabel(Text("Amount of \(item.food.name), \(unitSpoken)"))
        .accessibilityIdentifier("library-amount")
        Text(verbatim: item.unitLabel)
          .foregroundStyle(SubtleText.color)
          .accessibilityHidden(true)
      }
    }
    .frame(minHeight: 44)
  }

  private var unitSpoken: String {
    item.food.basis == .per100g
      ? String(localized: "grams", comment: "VoiceOver: the unit of an amount in grams.")
      : item.food.unitName
  }
}

/// Pick a food from the library (active foods only), with search and favourites first.
/// Pushed inside the meal and recipe editors; picking pops back.
struct FoodPickerView: View {
  let excluding: Set<PersistentIdentifier>
  let onPick: (Food) -> Void

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var query = ""

  var body: some View {
    let _ = model.storeRevision
    let repository = FoodRepository(context: model.context)
    let numbersLight = ProfileRepository(context: model.context).current()?.numbersLight ?? false
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let foods = repository.search(trimmed).filter { !excluding.contains($0.persistentModelID) }
    let favourites =
      trimmed.isEmpty
      ? repository.favourites().filter { !excluding.contains($0.persistentModelID) } : []

    List {
      if !favourites.isEmpty {
        Section("Favourites") {
          ForEach(favourites) { food in
            row(food, numbersLight: numbersLight)
          }
        }
      }
      Section {
        ForEach(foods) { food in
          row(food, numbersLight: numbersLight)
        }
      } header: {
        Group {
          trimmed.isEmpty ? Text("All foods") : Text("Results")
        }
        .foregroundStyle(SubtleText.color)
      }
    }
    .overlay {
      if foods.isEmpty && !trimmed.isEmpty {
        ContentUnavailableView.search(text: trimmed)
      }
    }
    .searchable(text: $query, prompt: Text("Search foods"))
    .navigationTitle("Choose a food")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func row(_ food: Food, numbersLight: Bool) -> some View {
    Button {
      onPick(food)
      dismiss()
    } label: {
      FoodLibraryRow(food: food, numbersLight: numbersLight)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("food-picker-row")
  }
}

/// A plain list of totals: energy (unless numbers-light), protein, carbs and fat.
struct LibraryTotalsRows: View {
  let macros: Macros
  let numbersLight: Bool

  var body: some View {
    if !numbersLight {
      LabeledContent {
        Text(GainFormat.kcal(macros.kcal)).font(.gainNumber(.body)).foregroundStyle(.primary)
      } label: {
        Text("Energy")
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("Energy"))
      .accessibilityValue(Text(GainFormat.kcalSpoken(macros.kcal)))
    }
    row(Text("Protein"), macros.protein, color: GainColor.macroProtein)
    row(Text("Carbs"), macros.carbs, color: GainColor.macroCarbs)
    row(Text("Fat"), macros.fat, color: GainColor.macroFat)
  }

  private func row(_ label: Text, _ grams: Double, color: Color) -> some View {
    LabeledContent {
      Text(GainFormat.grams(grams)).font(.gainNumber(.body)).foregroundStyle(.primary)
    } label: {
      HStack(spacing: 8) {
        Capsule().fill(color).frame(width: 4, height: 16).accessibilityHidden(true)
        label
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(Text(GainFormat.gramsSpoken(grams)))
  }
}

/// An icon and text that wraps freely. Used instead of `Label` in list rows, whose title the
/// accessibility audit reports as clipped at the largest text sizes.
struct IconText<Title: View>: View {
  let systemImage: String
  let title: Title

  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28

  init(systemImage: String, @ViewBuilder title: () -> Title) {
    self.systemImage = systemImage
    self.title = title()
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: systemImage)
        .foregroundStyle(GainColor.accentFuel)
        .frame(width: iconWidth)
        .accessibilityHidden(true)
      title
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

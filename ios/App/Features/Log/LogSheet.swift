import GainCore
import GainData
import GainUI
import SwiftUI

/// Where the Log sheet's navigation stack can go.
enum LogRoute: Hashable {
  case food(UUID)
  case quickAdd
}

/// The Log sheet (03 Log sheet), opened from the tab bar's Log accessory. In order: saved
/// meals (tap logs, long-press for ½×, 1.5×, 2× and "Edit this time"), favourite foods (F04),
/// recent foods, search, quick add and new food. Every log goes to `model.logDay()` and shows an Undo toast.
/// Barcode scanning arrives in phase 7.
struct LogSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts
  @Environment(\.dismiss) private var dismiss
  @State private var path: [LogRoute] = []
  @State private var query = ""
  @State private var searching = false
  @State private var editRequest: MealEditRequest?
  @State private var showingNewFood = false
  @State private var problem = false

  var body: some View {
    NavigationStack(path: $path) {
      content
        .navigationTitle(Text("Log", comment: "Title of the Log sheet."))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
          text: $query, isPresented: $searching,
          prompt: Text("Search foods", comment: "Prompt of the food search in the Log sheet.")
        )
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { dismiss() }
              .accessibilityIdentifier("close-log")
          }
        }
        .navigationDestination(for: LogRoute.self) { route in
          switch route {
          case .food(let id):
            FoodQuantityView(foodID: id) { popToList() }
          case .quickAdd:
            QuickAddView { popToList() }
          }
        }
        .writeProblemAlert($problem)
    }
    .sheet(item: $editRequest) { request in
      EditThisTimeSheet(mealID: request.mealID)
    }
    .sheet(isPresented: $showingNewFood) {
      FoodEditorSheet(food: nil) { food in
        showingNewFood = false
        path.append(.food(food.uuid))
      }
    }
  }

  // MARK: Content

  private var content: some View {
    let data = LogSheetData.load(model: model, query: query)
    return List {
      if let banner = data.pastDayBanner {
        Section {
          Label(banner, systemImage: "calendar")
            .font(.subheadline)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("log-day-banner")
        }
      }
      if data.isSearching {
        searchSection(data)
      } else {
        mealsSection(data)
        favouritesSection(data)
        recentsSection(data)
      }
      moreSection
    }
  }

  @ViewBuilder
  private func mealsSection(_ data: LogSheetData) -> some View {
    Section {
      if data.meals.isEmpty {
        Text(
          "No saved meals yet. You can make them in the Food tab.",
          comment: "Log sheet when there are no saved meals."
        )
        .foregroundStyle(TodayColor.secondaryText)
      }
      ForEach(data.meals) { meal in
        mealRow(meal, numbersLight: data.numbersLight)
      }
    } header: {
      Group {
        Text("Saved meals", comment: "Log sheet section of saved meals.")
      }
      .foregroundStyle(TodayColor.secondaryText)
    }
  }

  private func mealRow(_ meal: MealItem, numbersLight: Bool) -> some View {
    Button {
      logMeal(meal.id)
    } label: {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(meal.name)
            .foregroundStyle(.primary)
          Text(LogSheetText.mealDetail(meal, numbersLight: numbersLight))
            .font(.subheadline)
            .foregroundStyle(TodayColor.secondaryText)
        }
        Spacer(minLength: 8)
        Image(systemName: meal.isLogged ? "checkmark.circle.fill" : "plus.circle")
          .foregroundStyle(GainColor.accentFuel)
          .imageScale(.large)
          .accessibilityHidden(true)
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(meal.name)
    .accessibilityValue(LogSheetText.mealValue(meal, numbersLight: numbersLight))
    .accessibilityHint(
      Text(
        "Logs this meal. Touch and hold for portions.",
        comment: "VoiceOver hint on a saved meal in the Log sheet.")
    )
    .accessibilityIdentifier("log-meal-\(meal.name)")
    .mealActions(
      onMultiplier: { logMeal(meal.id, multiplier: $0) },
      onEditThisTime: { editRequest = MealEditRequest(mealID: meal.id) })
  }

  @ViewBuilder
  private func favouritesSection(_ data: LogSheetData) -> some View {
    if !data.favourites.isEmpty {
      Section {
        ForEach(data.favourites) { food in
          foodRow(
            food, identifier: "log-favourite-\(food.name)", numbersLight: data.numbersLight)
        }
      } header: {
        Group {
          Text("Favourites", comment: "Log sheet section of foods marked as favourite.")
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
    }
  }

  @ViewBuilder
  private func recentsSection(_ data: LogSheetData) -> some View {
    if !data.recents.isEmpty {
      Section {
        ForEach(data.recents) { food in
          foodRow(food, identifier: "log-recent-\(food.name)", numbersLight: data.numbersLight)
        }
      } header: {
        Group {
          Text("Recent foods", comment: "Log sheet section of foods logged recently.")
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
    }
  }

  @ViewBuilder
  private func searchSection(_ data: LogSheetData) -> some View {
    Section {
      if data.results.isEmpty {
        Text(
          "No foods match “\(data.query)”. Quick add works without a food.",
          comment: "Log sheet search without results. The argument is the search text."
        )
        .foregroundStyle(TodayColor.secondaryText)
      }
      ForEach(data.results) { food in
        foodRow(food, identifier: "log-food-\(food.name)", numbersLight: data.numbersLight)
      }
    } header: {
      Group {
        Text("Foods", comment: "Log sheet section of search results.")
      }
      .foregroundStyle(TodayColor.secondaryText)
    }
  }

  private func foodRow(_ food: FoodRow, identifier: String, numbersLight: Bool) -> some View {
    NavigationLink(value: LogRoute.food(food.id)) {
      VStack(alignment: .leading, spacing: 2) {
        Text(food.name)
        if let detail = LogSheetText.foodDetail(food, numbersLight: numbersLight) {
          Text(detail)
            .font(.subheadline)
            .foregroundStyle(TodayColor.secondaryText)
        }
      }
      .frame(minHeight: 44, alignment: .leading)
    }
    .accessibilityIdentifier(identifier)
  }

  private var moreSection: some View {
    Section {
      NavigationLink(value: LogRoute.quickAdd) {
        moreRow(
          Text("Quick add", comment: "Log sheet row: log calories without a food."),
          symbol: "square.and.pencil")
      }
      .accessibilityIdentifier("log-quick-add")
      Button {
        showingNewFood = true
      } label: {
        moreRow(
          Text("New food", comment: "Log sheet row: create a food, then log it."),
          symbol: "plus.circle")
      }
      .accessibilityIdentifier("log-new-food")
    }
  }

  /// An icon and a title that wraps at large text sizes. List rows are at least 44 pt tall.
  private func moreRow(_ title: Text, symbol: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: symbol)
        .foregroundStyle(GainColor.accentFuel)
        .accessibilityHidden(true)
      title
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .contentShape(.rect)
  }

  // MARK: Actions

  private func logMeal(_ id: UUID, multiplier: MealMultiplier? = nil) {
    do {
      try LogActions(model: model, toasts: toasts).logMeal(id, multiplier: multiplier)
    } catch {
      problem = true
    }
  }

  /// After a log: back to the list with the search closed, so Close and the saved meals show.
  private func popToList() {
    path.removeAll()
    query = ""
    searching = false
  }
}

// MARK: - Data

/// A food in the Log sheet's lists.
struct FoodRow: Identifiable, Hashable {
  let id: UUID
  let name: String
  let basis: FoodBasis
  let unitLabel: String
  let kcalPerBasis: Double
  let lastQuantity: Double?

  init(_ food: Food) {
    self.id = food.uuid
    self.name = food.name
    self.basis = food.basis
    self.unitLabel = QuantityDefaults.unitLabel(basis: food.basis, unitName: food.unitName)
    self.kcalPerBasis = food.kcal
    self.lastQuantity = food.lastQuantity
  }
}

/// What the Log sheet shows, read from the store each time it changes.
struct LogSheetData {
  var day: DayKey
  var pastDayBanner: String?
  var numbersLight: Bool
  var meals: [MealItem]
  /// Favourite foods by name (F04), shown only when there are any.
  var favourites: [FoodRow]
  var recents: [FoodRow]
  var query: String
  var results: [FoodRow]

  var isSearching: Bool { !query.isEmpty }

  static func load(model: AppModel, query: String) -> LogSheetData {
    _ = model.storeRevision
    let today = model.today()
    let day = model.logDay()
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let foods = FoodRepository(context: model.context)
    let banner: String? =
      day < today
      ? String(
        localized: "Logging to \(DayTitle.long(day, calendar: model.calendar))",
        comment: "Log sheet banner when entries go to a past day. The argument is a date.")
      : nil
    return LogSheetData(
      day: day,
      pastDayBanner: banner,
      numbersLight: ProfileRepository(context: model.context).current()?.numbersLight ?? false,
      meals: trimmed.isEmpty ? MealItem.load(context: model.context, day: day) : [],
      favourites: trimmed.isEmpty ? foods.favourites().map(FoodRow.init) : [],
      recents: trimmed.isEmpty ? foods.recents().map(FoodRow.init) : [],
      query: trimmed,
      results: trimmed.isEmpty ? [] : foods.search(trimmed).map(FoodRow.init))
  }
}

/// Row text for the Log sheet.
enum LogSheetText {
  /// "4 items · 812 kcal", or "4 items" in numbers-light mode.
  static func mealDetail(_ meal: MealItem, numbersLight: Bool) -> String {
    let items =
      meal.componentCount == 1
      ? String(localized: "1 item", comment: "Number of foods in a saved meal, singular.")
      : String(
        localized: "\(meal.componentCount) items",
        comment: "Number of foods in a saved meal, like 4 items.")
    guard !numbersLight else { return items }
    let kcal = GainFormat.kcal(meal.macros.kcal)
    return String(
      localized: "\(items) · \(kcal)", comment: "Saved meal detail, like 4 items · 812 kcal.")
  }

  /// What VoiceOver reads after the meal's name.
  static func mealValue(_ meal: MealItem, numbersLight: Bool) -> String {
    var parts: [String] = []
    if meal.isLogged {
      parts.append(
        String(
          localized: "Logged", comment: "VoiceOver: this saved meal is logged on the day shown."))
    }
    if !numbersLight {
      parts.append(GainFormat.kcalSpoken(meal.macros.kcal))
    }
    return parts.joined(separator: ", ")
  }

  /// "Last time 150 g", "375 kcal per 100 g", or nil.
  static func foodDetail(_ food: FoodRow, numbersLight: Bool) -> String? {
    if let last = food.lastQuantity, last > 0 {
      let amount =
        EntryText.quantity(last, unitName: food.basis == .per100g ? "g" : food.unitLabel)
        ?? QuantityText.editing(last)
      return String(
        localized: "Last time \(amount)",
        comment: "Recent food detail: the amount logged last time, like Last time 150 g.")
    }
    guard !numbersLight else { return nil }
    let kcal = GainFormat.kcal(food.kcalPerBasis)
    switch food.basis {
    case .per100g:
      return String(
        localized: "\(kcal) per 100 g", comment: "Food detail, like 375 kcal per 100 g.")
    case .perUnit:
      return String(
        localized: "\(kcal) per \(food.unitLabel)",
        comment: "Food detail for a unit food, like 78 kcal per egg.")
    }
  }
}

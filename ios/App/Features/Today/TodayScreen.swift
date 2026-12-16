import GainCore
import GainData
import GainUI
import SwiftUI

/// The Today tab's root (03 Today, F02): fuel to go, the saved meals, the week's rhythm, what
/// was logged, and the day's status and tags. Glanceable in one second.
///
/// The shell owns the navigation stack and adds the Settings avatar. Everything here is
/// content on solid backgrounds; the only glass is system chrome (toolbar, sheets) and the
/// shell's Undo toast. Backfill: the toolbar steps back through the last 7 days by setting
/// `model.viewedDay`, and every write goes to `model.logDay()`.
struct TodayScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts
  @State private var sheet: TodaySheet?
  @State private var celebration = 0
  @State private var weeksOnRhythm = 0
  @State private var problem = false

  var body: some View {
    let snapshot = TodaySnapshot.load(model: model)
    List {
      if !snapshot.isToday {
        pastDaySection(snapshot)
      }
      Section {
        TodayFuelCard(fuel: snapshot.fuel, isToday: snapshot.isToday, celebration: celebration)
      } header: {
        Group {
          Text(DayTitle.long(snapshot.day, calendar: model.calendar))
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
      if let intro = snapshot.intro {
        introSection(intro, snapshot: snapshot)
      }
      mealsSection(snapshot)
      rhythmSection(snapshot)
      entriesSection(snapshot)
      daySection(snapshot)
    }
    .listSectionSpacing(.compact)
    .navigationTitle(DayTitle.short(snapshot.day, today: snapshot.today, calendar: model.calendar))
    .toolbar { dayStepper(snapshot) }
    .sheet(item: $sheet) { sheet in
      sheetContent(sheet, day: snapshot.day)
    }
    .sensoryFeedback(.success, trigger: celebration)
    .onChange(of: FuelMoment(day: snapshot.day, reached: snapshot.fuel.reachedTarget)) {
      old, new in
      if old.day == new.day, !old.reached, new.reached {
        celebration += 1
      }
    }
    .task(id: model.storeRevision) {
      normalizeViewedDay()
      weeksOnRhythm = RhythmWeeks.refresh(model: model)
    }
    .writeProblemAlert($problem)
  }

  // MARK: Sections

  private func pastDaySection(_ snapshot: TodaySnapshot) -> some View {
    Section {
      Text(
        "Viewing \(DayTitle.long(snapshot.day, calendar: model.calendar)). New entries go to this day.",
        comment: "Banner on Today when a past day is shown. The argument is a date."
      )
      .font(.subheadline)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("past-day-banner")
      // A plain list row: it wraps at every text size and is at least 44 pt tall.
      Button {
        model.viewedDay = nil
      } label: {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          Image(systemName: "arrow.uturn.forward")
            .foregroundStyle(GainColor.accentFuel)
            .accessibilityHidden(true)
          Text("Back to today", comment: "Returns Today to the current day.")
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
      }
      .accessibilityIdentifier("back-to-today")
    }
  }

  private func introSection(_ intro: TodayIntro, snapshot: TodaySnapshot) -> some View {
    Section {
      VStack(alignment: .leading, spacing: 4) {
        switch intro {
        case .firstDay:
          Text("Log your first meal", comment: "First day on Today: the first thing to do.")
            .font(.headline)
          Text(firstDayText(snapshot))
            .font(.subheadline)
            .foregroundStyle(TodayColor.secondaryText)
        case .welcomeBack:
          Text(
            "Good to see you. Start with one meal.",
            comment: "Today after a few days without entries (03 Voice). Never about streaks."
          )
          .font(.headline)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.vertical, 4)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("intro-card")
    }
  }

  private func firstDayText(_ snapshot: TodaySnapshot) -> String {
    let summary = FirstDaySummary.text(
      savedMealsKcal: snapshot.savedMealsKcal, mealCount: snapshot.meals.count,
      targets: snapshot.targets, numbersLight: snapshot.numbersLight)
    guard !snapshot.meals.isEmpty else { return summary }
    let tap = String(
      localized: "Tap a meal below to log it.",
      comment: "First day on Today, after what the saved meals add up to.")
    return "\(summary) \(tap)"
  }

  @ViewBuilder
  private func mealsSection(_ snapshot: TodaySnapshot) -> some View {
    if !snapshot.meals.isEmpty {
      Section {
        TodayMealButtons(
          meals: snapshot.meals,
          onAdd: { sheet = .logMeal($0) },
          onChangeCount: { id, delta in stepMeal(id, by: delta) },
          onMultiplier: { id, multiplier in logMeal(id, multiplier: multiplier) },
          onEditThisTime: { sheet = .editThisTime($0) })
      } header: {
        Group {
          Text("Meals", comment: "Header of the saved meal buttons on Today.")
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
    }
  }

  private func rhythmSection(_ snapshot: TodaySnapshot) -> some View {
    Section {
      VStack(alignment: .leading, spacing: 8) {
        RhythmDots(
          days: RhythmDisplay.dots(snapshot.rhythm), goal: max(snapshot.rhythm.effectiveGoal, 1))
        if let weeks = RhythmDisplay.weeksText(
          RhythmDisplay.weeksShown(computed: weeksOnRhythm, highWater: snapshot.weeksHighWater))
        {
          Text(weeks)
            .font(.footnote)
            .foregroundStyle(TodayColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("weeks-on-rhythm")
        }
      }
      .padding(.vertical, 4)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("rhythm")
    } header: {
      Group {
        Text("This week", comment: "Header of the weekly rhythm on Today.")
      }
      .foregroundStyle(TodayColor.secondaryText)
    }
  }

  private func entriesSection(_ snapshot: TodaySnapshot) -> some View {
    Section {
      if snapshot.groups.isEmpty {
        Text(
          snapshot.isToday
            ? String(localized: "Nothing logged yet today.", comment: "Today with no entries.")
            : String(
              localized: "Nothing logged on this day.", comment: "A past day with no entries.")
        )
        // Primary, not secondary: this line can sit under the floating glass bars, where the
        // grey measured under 4.5 : 1 (audit, 2026-12-07).
        .foregroundStyle(.primary)
        .accessibilityIdentifier("entries-empty")
      }
      ForEach(snapshot.groups) { group in
        TodayGroupHeader(group: group, numbersLight: snapshot.numbersLight)
        ForEach(group.entries) { entry in
          TodayEntryRow(entry: entry, numbersLight: snapshot.numbersLight) {
            sheet = .entry(entry.id)
          }
          .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
              delete(entry)
            } label: {
              Label {
                Text("Delete", comment: "Swipe action that deletes a logged entry.")
              } icon: {
                Image(systemName: "trash")
              }
            }
            .accessibilityIdentifier("entry-swipe-delete")
          }
        }
      }
    } header: {
      Group {
        Text(
          snapshot.isToday
            ? String(localized: "Logged today", comment: "Header of today's entries.")
            : String(localized: "Logged on this day", comment: "Header of a past day's entries."))
      }
      .foregroundStyle(TodayColor.secondaryText)
    }
  }

  @ViewBuilder
  private func daySection(_ snapshot: TodaySnapshot) -> some View {
    Section {
      completionRow(.complete, current: snapshot.completion, day: snapshot.day)
      completionRow(.partial, current: snapshot.completion, day: snapshot.day)
    } header: {
      Group {
        Text("This day", comment: "Header of the day's status, tags and actions on Today.")
      }
      .foregroundStyle(TodayColor.secondaryText)
    } footer: {
      Group {
        Text(TodayDayText.completionFooter(snapshot.completion, isAdult: snapshot.isAdult))
          .accessibilityIdentifier("completion-footer")
      }
      .foregroundStyle(TodayColor.secondaryText)
    }
    Section {
      Button {
        sheet = .tags
      } label: {
        AdaptiveRow {
          IconText(systemImage: "tag") {
            Text("Tag day", comment: "Opens the day tags.")
          }
        } trailing: {
          if !snapshot.tags.isEmpty {
            Text(TodayDayText.tags(snapshot.tags))
              .foregroundStyle(TodayColor.secondaryText)
              .multilineTextAlignment(.trailing)
          }
        }
      }
      .accessibilityValue(TodayDayText.tags(snapshot.tags))
      .accessibilityIdentifier("tag-day")
      Button {
        sheet = .weighIn
      } label: {
        IconText(systemImage: "scalemass") {
          Text("Weigh in", comment: "Opens the weigh-in sheet.")
        }
        .frame(minHeight: 44, alignment: .leading)
      }
      .accessibilityIdentifier("weigh-in")
    }
    Section {
      Button {
        sheet = .copyDay
      } label: {
        IconText(systemImage: "doc.on.doc") {
          Text("Copy a day", comment: "Opens the list of recent days to copy from.")
        }
        .frame(minHeight: 44, alignment: .leading)
      }
      .accessibilityIdentifier("copy-day")
    }
  }

  private func completionRow(_ kind: DayCompletion, current: DayCompletion, day: DayKey)
    -> some View
  {
    let selected = current == kind
    return Button {
      setCompletion(selected ? .unknown : kind, on: day)
    } label: {
      AdaptiveRow {
        IconText(systemImage: TodayDayText.completionSymbol(kind, selected: selected)) {
          Text(TodayDayText.completionTitle(kind, selected: selected))
        }
      } trailing: {
        if selected {
          Image(systemName: "checkmark")
            .accessibilityHidden(true)
        }
      }
    }
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityHint(
      selected
        ? Text("Clears this mark.", comment: "VoiceOver hint on a selected day status.")
        : Text("")
    )
    .accessibilityIdentifier(kind == .complete ? "mark-complete" : "mark-partial")
  }

  // MARK: Toolbar

  @ToolbarContentBuilder
  private func dayStepper(_ snapshot: TodaySnapshot) -> some ToolbarContent {
    ToolbarItemGroup(placement: .topBarLeading) {
      Button {
        model.viewedDay = Backfill.moved(model.viewedDay, by: -1, today: snapshot.today)
      } label: {
        Label {
          Text("Previous day", comment: "Shows the day before on Today (backfill).")
        } icon: {
          Image(systemName: "chevron.backward")
        }
      }
      .disabled(!Backfill.canGoBack(model.viewedDay, today: snapshot.today))
      .accessibilityIdentifier("day-previous")
      Button {
        model.viewedDay = Backfill.moved(model.viewedDay, by: 1, today: snapshot.today)
      } label: {
        Label {
          Text("Next day", comment: "Shows the day after on Today.")
        } icon: {
          Image(systemName: "chevron.forward")
        }
      }
      .disabled(!Backfill.canGoForward(model.viewedDay, today: snapshot.today))
      .accessibilityIdentifier("day-next")
    }
  }

  // MARK: Sheets

  @ViewBuilder
  private func sheetContent(_ sheet: TodaySheet, day: DayKey) -> some View {
    switch sheet {
    case .logMeal(let mealID):
      EditThisTimeSheet(mealID: mealID, usesYesterday: true)
    case .editThisTime(let mealID):
      EditThisTimeSheet(mealID: mealID)
    case .entry(let entryID):
      EntryEditSheet(entryID: entryID)
    case .tags:
      DayTagSheet(day: day)
    case .copyDay:
      CopyDaySheet()
    case .weighIn:
      WeighInSheet()
    }
  }

  // MARK: Actions

  private func logMeal(_ id: UUID, multiplier: MealMultiplier?) {
    do {
      try LogActions(model: model, toasts: toasts).logMeal(id, multiplier: multiplier)
    } catch {
      problem = true
    }
  }

  /// Plus adds one serving of what is already logged. Minus removes the latest serving,
  /// including the last one, which brings the plus button back.
  private func stepMeal(_ id: UUID, by delta: Int) {
    do {
      let actions = LogActions(model: model, toasts: toasts)
      if delta > 0 {
        try actions.logAnotherServing(id)
      } else if delta < 0 {
        try actions.removeLatestServing(id)
      }
    } catch {
      problem = true
    }
  }

  private func delete(_ entry: EntryItem) {
    do {
      try LogActions(model: model, toasts: toasts).delete([entry.id], name: entry.displayName)
    } catch {
      problem = true
    }
  }

  private func setCompletion(_ completion: DayCompletion, on day: DayKey) {
    do {
      try model.logService.setCompletion(completion, on: day)
    } catch {
      problem = true
    }
  }

  /// A viewed day that fell out of the backfill window (the date moved on) goes back to today,
  /// so writes never land on a day Today is not showing.
  private func normalizeViewedDay() {
    let normalized = Backfill.normalized(model.viewedDay, today: model.today())
    if normalized != model.viewedDay {
      model.viewedDay = normalized
    }
  }
}

/// Sheets Today presents.
enum TodaySheet: Identifiable, Hashable {
  case logMeal(UUID)
  case editThisTime(UUID)
  case entry(UUID)
  case tags
  case copyDay
  case weighIn

  var id: Self { self }
}

/// The value watched for the "Fuelled for today" moment.
private struct FuelMoment: Equatable {
  let day: DayKey
  let reached: Bool
}

/// A label with trailing detail; the detail moves under the label at accessibility sizes.
private struct AdaptiveRow<Leading: View, Trailing: View>: View {
  @ViewBuilder let leading: Leading
  @ViewBuilder let trailing: Trailing

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    layout {
      leading
      if !dynamicTypeSize.isAccessibilitySize {
        Spacer(minLength: 8)
      }
      trailing
    }
    .frame(minHeight: 44)
    .contentShape(.rect)
  }
}

/// Text for the day's status and tags.
enum TodayDayText {
  static func completionTitle(_ kind: DayCompletion, selected: Bool) -> String {
    switch (kind, selected) {
    case (.complete, false):
      String(localized: "Mark day complete", comment: "Marks the day's log as complete.")
    case (.complete, true):
      String(localized: "Day marked complete", comment: "The day's log is marked complete.")
    case (.partial, false):
      String(localized: "This day is partial", comment: "Marks the day's log as partial.")
    case (.partial, true):
      String(localized: "Marked as partial", comment: "The day's log is marked partial.")
    case (.unknown, _):
      ""
    }
  }

  static func completionSymbol(_ kind: DayCompletion, selected: Bool) -> String {
    switch kind {
    case .complete: selected ? "checkmark.circle.fill" : "checkmark.circle"
    case .partial: selected ? "circle.lefthalf.filled" : "circle.dashed"
    case .unknown: "circle"
    }
  }

  /// Explains what the day's status means (02 §3.3, §9).
  static func completionFooter(_ completion: DayCompletion, isAdult: Bool) -> String {
    switch completion {
    case .complete:
      return String(
        localized: "This day counts toward your weekly rhythm.",
        comment: "Footer when the day is marked complete.")
    case .partial:
      return String(
        localized: "A partial day is left out of intake averages.",
        comment: "Footer when the day is marked partial.")
    case .unknown:
      let entries = CoachConfig.default.presumedCompleteMinEntries
      guard isAdult else {
        return String(
          localized: "A day with \(entries) or more entries counts on its own.",
          comment: "Footer when the day is not marked, without targets (under 18).")
      }
      let share = GainFormat.percent(CoachConfig.default.presumedCompleteMinFraction)
      return String(
        localized:
          "A day with \(entries) or more entries and at least \(share) of its target counts on its own.",
        comment: "Footer when the day is not marked (02 §3.3 presumed complete).")
    }
  }

  /// "Sick, Travelling", in the tags' fixed order.
  static func tags(_ tags: Set<DayTagKind>) -> String {
    DayTagKind.allCases.filter(tags.contains).map(\.title).formatted(.list(type: .and))
  }
}

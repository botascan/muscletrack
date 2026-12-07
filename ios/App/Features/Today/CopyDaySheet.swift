import GainCore
import GainData
import GainUI
import SwiftUI

/// "Copy a day" (F05): recent days with their totals, and "Earlier day…" for any past day;
/// copy a whole day, or one meal group, to the day being viewed. Copies are one batch, so Undo
/// removes them together.
struct CopyDaySheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    let data = CopyDayData.load(model: model)
    NavigationStack {
      List {
        if data.days.isEmpty {
          Text(
            "No other days with entries in the last four weeks.",
            comment: "Copy a day sheet when there is nothing to copy."
          )
          .foregroundStyle(TodayColor.secondaryText)
        }
        Section {
          ForEach(data.days, id: \.day) { summary in
            NavigationLink(value: summary.day) {
              CopyDayRow(
                title: DayTitle.long(summary.day, calendar: model.calendar),
                summary: summary, numbersLight: data.numbersLight)
            }
            .accessibilityIdentifier("copy-day-row-\(summary.day.rawValue)")
          }
        } header: {
          Group {
            if !data.days.isEmpty {
              Text("Recent days", comment: "Header of the list of days to copy from.")
            }
          }
          .foregroundStyle(TodayColor.secondaryText)
        } footer: {
          Group {
            if !data.days.isEmpty {
              Text(
                "Copies go to \(DayTitle.long(data.target, calendar: model.calendar)).",
                comment: "Footer of the copy sheet. The argument is the day copies go to.")
            }
          }
          .foregroundStyle(TodayColor.secondaryText)
        }
        Section {
          NavigationLink(value: CopyEarlierDayRoute()) {
            Label {
              Text("Earlier day…", comment: "Copy a day sheet: choose any past day in a calendar.")
            } icon: {
              Image(systemName: "calendar")
            }
            .frame(minHeight: 44, alignment: .leading)
          }
          .accessibilityIdentifier("copy-earlier-day")
        }
      }
      .navigationTitle(Text("Copy a day", comment: "Title of the copy a day sheet."))
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(for: DayKey.self) { day in
        CopyDayDetail(source: day, numbersLight: data.numbersLight) {
          dismiss()
        }
      }
      .navigationDestination(for: CopyEarlierDayRoute.self) { _ in
        CopyEarlierDayView(target: data.target, numbersLight: data.numbersLight)
      }
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
            .accessibilityIdentifier("close-copy")
        }
      }
    }
  }
}

/// The days the sheet offers.
struct CopyDayData {
  var target: DayKey
  var days: [DaySummary]
  var numbersLight: Bool

  @MainActor
  static func load(model: AppModel) -> CopyDayData {
    _ = model.storeRevision
    let today = model.today()
    let target = model.logDay()
    let summaries = JournalRepository(context: model.context).summaries(
      from: today.adding(days: -CopyCandidates.lookbackDays), through: today)
    return CopyDayData(
      target: target,
      days: CopyCandidates.days(summaries: summaries, target: target, today: today),
      numbersLight: ProfileRepository(context: model.context).current()?.numbersLight ?? false)
  }

  /// One day's totals, for a day chosen under "Earlier day…".
  @MainActor
  static func summary(of day: DayKey, model: AppModel) -> DaySummary? {
    _ = model.storeRevision
    return JournalRepository(context: model.context).summaries(from: day, through: day)[day]
  }
}

/// The "Earlier day…" row's destination.
struct CopyEarlierDayRoute: Hashable {}

/// Any past day (F05 "Copy any past day"): a calendar limited to today and before, and the
/// chosen day's totals, which open the same copy screen as the recent days.
private struct CopyEarlierDayView: View {
  let target: DayKey
  let numbersLight: Bool

  @Environment(AppModel.self) private var model
  @State private var date: Date?

  var body: some View {
    let today = model.today()
    let calendar = model.calendar
    let day = CopyCandidates.pickedDay(
      date ?? today.adding(days: -1).noon(calendar: calendar), calendar: calendar, today: today)
    let summary = CopyDayData.summary(of: day, model: model)
    List {
      Section {
        DatePicker(
          selection: dateBinding(default: day.noon(calendar: calendar)),
          in: ...today.date(hour: 23, minute: 59, calendar: calendar),
          displayedComponents: .date
        ) {
          Text("Day to copy", comment: "Label of the calendar under Earlier day.")
        }
        .datePickerStyle(.graphical)
        .accessibilityIdentifier("copy-earlier-picker")
      }
      Section {
        if CopyCandidates.canCopy(summary, target: target), let summary {
          NavigationLink(value: day) {
            CopyDayRow(
              title: DayTitle.long(day, calendar: calendar), summary: summary,
              numbersLight: numbersLight)
          }
          .accessibilityIdentifier("copy-earlier-row-\(day.rawValue)")
        } else {
          VStack(alignment: .leading, spacing: 2) {
            Text(DayTitle.long(day, calendar: calendar))
            Group {
              if day == target {
                Text(
                  "Copies go to this day. Choose another one.",
                  comment: "Earlier day: the chosen day is the day copies go to.")
              } else {
                Text(
                  "Nothing logged on this day.",
                  comment: "Earlier day: the chosen day has no entries.")
              }
            }
            .font(.subheadline)
            .foregroundStyle(TodayColor.secondaryText)
          }
          .frame(minHeight: 44, alignment: .leading)
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("copy-earlier-empty")
        }
      } footer: {
        Group {
          Text(
            "Copies go to \(DayTitle.long(target, calendar: calendar)).",
            comment: "Footer of the copy sheet. The argument is the day copies go to.")
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
    }
    .environment(\.calendar, calendar)
    .environment(\.timeZone, calendar.timeZone)
    .navigationTitle(Text("Earlier day", comment: "Title of the screen to copy any past day."))
    .navigationBarTitleDisplayMode(.inline)
  }

  private func dateBinding(default fallback: Date) -> Binding<Date> {
    Binding(get: { date ?? fallback }, set: { date = $0 })
  }
}

private struct CopyDayRow: View {
  let title: String
  let summary: DaySummary
  let numbersLight: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
      Text(
        CopyText.detail(
          entries: summary.entryCount, kcal: summary.macros.kcal, numbersLight: numbersLight)
      )
      .font(.subheadline)
      .foregroundStyle(TodayColor.secondaryText)
    }
    .frame(minHeight: 44, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// One past day: copy all of it, or one meal group.
private struct CopyDayDetail: View {
  let source: DayKey
  let numbersLight: Bool
  let onCopied: () -> Void

  @Environment(AppModel.self) private var model
  @Environment(ToastCenter.self) private var toasts
  @State private var problem = false

  var body: some View {
    let groups = groupsOfSource
    List {
      Section {
        Button {
          copyDay()
        } label: {
          Label {
            Text("Copy the whole day", comment: "Copies every entry of a past day.")
          } icon: {
            Image(systemName: "doc.on.doc")
          }
          .frame(minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier("copy-whole-day")
      } footer: {
        Group {
          Text(
            "Copies go to \(DayTitle.long(model.logDay(), calendar: model.calendar)). Undo is offered.",
            comment: "Footer under Copy the whole day. The argument is the day copies go to.")
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
      Section {
        ForEach(groups) { group in
          Button {
            copy(group)
          } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              VStack(alignment: .leading, spacing: 2) {
                Text(group.title)
                  .foregroundStyle(.primary)
                Text(
                  CopyText.detail(
                    entries: group.entries.count, kcal: group.totals.kcal,
                    numbersLight: numbersLight)
                )
                .font(.subheadline)
                .foregroundStyle(TodayColor.secondaryText)
              }
              Spacer(minLength: 8)
              Image(systemName: "plus.square.on.square")
                .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
          }
          .accessibilityElement(children: .combine)
          .accessibilityHint(
            Text("Copies this meal group.", comment: "VoiceOver hint on a meal group to copy.")
          )
          .accessibilityIdentifier("copy-group-\(group.title)")
        }
      } header: {
        Group {
          Text("Or one meal", comment: "Header of the meal groups to copy.")
        }
        .foregroundStyle(TodayColor.secondaryText)
      }
    }
    .navigationTitle(DayTitle.long(source, calendar: model.calendar))
    .navigationBarTitleDisplayMode(.inline)
    .writeProblemAlert($problem)
  }

  private var groupsOfSource: [EntryGroup] {
    _ = model.storeRevision
    let entries = JournalRepository(context: model.context).entries(on: source)
    return EntryGrouping.groups(entries.map(EntryItem.init))
  }

  private func copyDay() {
    let batch = UUID()
    let target = model.logDay()
    do {
      let copies = try model.logService.copyDay(from: source, to: target, batchID: batch)
      guard !copies.isEmpty else { return }
      showUndo(
        String(
          localized: "Copied \(DayTitle.long(source, calendar: model.calendar))",
          comment: "Undo toast after copying a whole day. The argument is the source day."),
        batch: batch)
      onCopied()
    } catch {
      problem = true
    }
  }

  private func copy(_ group: EntryGroup) {
    let batch = UUID()
    do {
      let copies = try model.logService.copyEntries(
        group.entries.map(\.id), to: model.logDay(), batchID: batch)
      guard !copies.isEmpty else { return }
      showUndo(
        String(
          localized: "Copied \(group.title)",
          comment: "Undo toast after copying one meal group. The argument is the meal's name."),
        batch: batch)
      onCopied()
    } catch {
      problem = true
    }
  }

  private func showUndo(_ message: String, batch: UUID) {
    let model = model
    toasts.showUndo(message) {
      LogActions.attempt { try model.logService.undoBatch(batch) }
    }
  }
}

enum CopyText {
  /// "12 entries · 2,546 kcal", or "12 entries" in numbers-light mode.
  static func detail(entries: Int, kcal: Double, numbersLight: Bool) -> String {
    let count =
      entries == 1
      ? String(localized: "1 entry", comment: "Number of logged entries, singular.")
      : String(
        localized: "\(entries) entries", comment: "Number of logged entries, like 12 entries.")
    guard !numbersLight else { return count }
    let energy = GainFormat.kcal(kcal)
    return String(
      localized: "\(count) · \(energy)",
      comment: "Day or group detail, like 12 entries · 2,546 kcal.")
  }
}

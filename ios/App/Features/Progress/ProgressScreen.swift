import GainCore
import GainData
import GainUI
import SwiftUI

/// The Progress tab's root (F11, 03 Progress). The shell owns the navigation stack.
///
/// Weight trend with day tags and target changes, the early rate for adults, weekly averages,
/// daily fuel, and the target-change timeline with reasons. Each chart has an audio graph and
/// a text summary. Weight is a pace signal only: no verdict words, no body charts (06).
struct ProgressScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.locale) private var locale
  @State private var weighingIn = false

  var body: some View {
    let _ = model.storeRevision
    let context = ProgressContext(model: model)
    let report = context.report

    List {
      weightSection(report, context: context)
      weeksSection(report, context: context)
      fuelSection(report, context: context)
      if report.targetsVisible && !report.targetChanges.isEmpty {
        targetsSection(report, context: context)
      }
    }
    .navigationTitle("Progress")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          weighingIn = true
        } label: {
          Label("Weigh in", systemImage: "scalemass")
        }
        .accessibilityIdentifier("progress-weigh-in")
      }
    }
    .sheet(isPresented: $weighingIn) {
      WeighInSheet()
    }
  }

  // MARK: Weight

  @ViewBuilder
  private func weightSection(_ report: ProgressReport, context: ProgressContext) -> some View {
    Section {
      if report.hasTrend {
        let summary = ProgressCopy.weightSummary(
          report, unitSystem: context.unitSystem, locale: locale)
        WeightTrendChart(
          report: report, unitSystem: context.unitSystem, calendar: model.calendar,
          summary: summary
        )
        .padding(.vertical, 8)
        Text(verbatim: summary)
          .font(.subheadline)
          .accessibilityIdentifier("progress-weight-summary")
        if let rate = report.rate {
          Text(
            verbatim: ProgressCopy.rateLine(rate, unitSystem: context.unitSystem, locale: locale)
          )
          .font(.subheadline.weight(.semibold))
          .accessibilityIdentifier("progress-rate")
        } else if report.rateVisible {
          Text("A rate appears once there are weigh-ins at least 5 days apart in the last 2 weeks.")
            .font(.subheadline)
            .foregroundStyle(SubtleText.color)
        }
        legend(report)
      } else {
        weightEmptyState(report, context: context)
      }
    } header: {
      Group {
        Text("Weight trend")
      }
      .foregroundStyle(SubtleText.color)
    }
  }

  private func legend(_ report: ProgressReport) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      legendItem(
        Image(systemName: "circle.fill"), Text("Dots: each weigh-in"), opacity: 0.3)
      legendItem(
        Image(systemName: "line.diagonal"), Text("Line: the smoothed trend"),
        tint: GainColor.accentFuel)
      if !report.targetChangeDays.isEmpty {
        legendItem(Image(systemName: "flag.fill"), Text("Flag: a target change"))
      }
      ForEach(
        Array(Set(report.tagMarkers.map(\.kind))).sorted { $0.rawValue < $1.rawValue }, id: \.self
      ) { kind in
        legendItem(
          Image(systemName: ProgressCopy.tagSymbol(kind)),
          Text(verbatim: ProgressCopy.tagName(kind)))
      }
    }
    .font(.footnote)
    .accessibilityElement(children: .combine)
  }

  private func legendItem(_ image: Image, _ text: Text, tint: Color? = nil, opacity: Double = 1)
    -> some View
  {
    HStack(spacing: 8) {
      image
        .foregroundStyle(tint ?? Color.primary.opacity(opacity))
        .frame(minWidth: 20)
        .accessibilityHidden(true)
      text
    }
  }

  private func weightEmptyState(_ report: ProgressReport, context: ProgressContext) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      IconText(systemImage: "scalemass") {
        Text("Weigh in on a few mornings to see your trend.")
          .font(.headline)
      }
      if let latest = report.latestWeighIn {
        Text(
          "Latest weigh-in: \(GainFormat.weight(kg: latest.kg, unitSystem: context.unitSystem, locale: locale))."
        )
        .font(.subheadline)
      }
      Text("Weigh after waking and the bathroom, before eating or drinking.")
        .font(.subheadline)
        .foregroundStyle(SubtleText.color)
      Button {
        weighingIn = true
      } label: {
        Text("Weigh in")
          .foregroundStyle(GainColor.onAccentFuel)
          .frame(minHeight: 44)
      }
      .buttonStyle(.borderedProminent)
      .accessibilityIdentifier("progress-empty-weigh-in")
    }
    .padding(.vertical, 8)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("progress-weight-empty")
  }

  // MARK: Weeks

  private func weeksSection(_ report: ProgressReport, context: ProgressContext) -> some View {
    Section {
      ForEach(report.weeks) { week in
        VStack(alignment: .leading, spacing: 4) {
          Text(verbatim: ProgressCopy.weekTitle(week, calendar: model.calendar, locale: locale))
            .font(.headline)
          ForEach(
            ProgressCopy.weekLines(
              week, numbersLight: context.numbersLight, unitSystem: context.unitSystem,
              locale: locale), id: \.self
          ) { line in
            Text(verbatim: line)
              .font(.subheadline)
          }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
      }
    } header: {
      Group {
        Text("Weekly averages")
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        Text("Averages use only the days with something logged.")
      }
      .foregroundStyle(SubtleText.color)
    }
    .accessibilityIdentifier("progress-weeks")
  }

  // MARK: Fuel

  private func fuelSection(_ report: ProgressReport, context: ProgressContext) -> some View {
    let summary = ProgressCopy.fuelSummary(
      report, numbersLight: context.numbersLight, locale: locale)
    return Section {
      if !report.loggedFuelDays.isEmpty {
        FuelHistoryChart(
          report: report, numbersLight: context.numbersLight, calendar: model.calendar,
          summary: summary
        )
        .padding(.vertical, 8)
      }
      Text(verbatim: summary)
        .font(.subheadline)
        .accessibilityIdentifier("progress-fuel-summary")
      if report.targetsVisible && !report.loggedFuelDays.isEmpty {
        Text("Bars show each logged day. The soft band is your calorie range.")
          .font(.footnote)
          .foregroundStyle(SubtleText.color)
      }
    } header: {
      Group {
        Text("Daily fuel, last 30 days")
      }
      .foregroundStyle(SubtleText.color)
    }
  }

  // MARK: Targets

  private func targetsSection(_ report: ProgressReport, context: ProgressContext) -> some View {
    let changes = report.targetChanges
    return Section {
      ForEach(Array(changes.enumerated()), id: \.element.id) { index, item in
        let previous = index + 1 < changes.count ? changes[index + 1].values : nil
        TargetChangeRow(
          item: item, previous: previous, numbersLight: context.numbersLight,
          calendar: model.calendar)
      }
    } header: {
      Group {
        Text("Target changes")
      }
      .foregroundStyle(SubtleText.color)
    } footer: {
      Group {
        Text("Every change is kept here with its reason.")
      }
      .foregroundStyle(SubtleText.color)
    }
    .accessibilityIdentifier("progress-targets")
  }
}

/// One entry in the target-change timeline: when, who, why, and the numbers.
private struct TargetChangeRow: View {
  let item: ProgressReport.TargetItem
  let previous: TargetValues?
  let numbersLight: Bool
  let calendar: Calendar

  @Environment(\.locale) private var locale

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(verbatim: dateText)
        .font(.headline)
      Text(verbatim: ProgressCopy.sourceLabel(item.source))
        .font(.subheadline)
      Text(
        verbatim: ProgressCopy.targetValues(item.values, numbersLight: numbersLight, locale: locale)
      )
      .font(.subheadline)
      if let change = ProgressCopy.calorieChange(
        from: previous, to: item.values, numbersLight: numbersLight, locale: locale)
      {
        Text(verbatim: change)
          .font(.subheadline)
      }
      if let reason = ProgressCopy.reasonText(item.reason, source: item.source) {
        Text(verbatim: reason)
          .font(.footnote)
          .foregroundStyle(SubtleText.color)
      }
    }
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }

  private var dateText: String {
    let style = Date.FormatStyle(
      date: .long, time: .omitted, locale: locale, calendar: calendar,
      timeZone: calendar.timeZone)
    return item.effectiveDay.noon(calendar: calendar).formatted(style)
  }
}

/// The store reads the Progress tab needs, gathered in one place.
@MainActor
private struct ProgressContext {
  let unitSystem: UnitSystem
  let numbersLight: Bool
  let report: ProgressReport

  init(model: AppModel) {
    let context = model.context
    let today = model.today()
    let profile = ProfileRepository(context: context).current()
    unitSystem = profile?.unitSystem ?? .metric
    numbersLight = profile?.numbersLight ?? false
    let checkInWeekday = profile?.checkInWeekday ?? 1
    let safety = SafetyState(
      isAdult: Safety.isAdult(birthYear: profile?.birthYear ?? 0, today: today),
      screening: profile?.screening ?? .unanswered,
      coachingPaused: profile?.coachingPaused ?? false)
    let first = ProgressReport.firstDayNeeded(today: today, checkInWeekday: checkInWeekday)
    report = ProgressReport.build(
      ProgressReport.Input(
        today: today,
        weighIns: WeighInRepository(context: context).points(from: first, through: today),
        summaries: JournalRepository(context: context).summaries(from: first, through: today),
        targets: TargetRepository(context: context).history().map(ProgressReport.TargetItem.init),
        checkInWeekday: checkInWeekday,
        safety: safety))
  }
}

#Preview("Progress, persona") {
  ProgressPreview(persona: true)
}

#Preview("Progress, empty, dark") {
  ProgressPreview(persona: false)
    .preferredColorScheme(.dark)
}

private struct ProgressPreview: View {
  @State private var model: AppModel

  init(persona: Bool) {
    var arguments = ["-ui-testing", "-skip-onboarding"]
    #if DEBUG
      if persona { arguments += ["-persona", "steadyGainer"] }
    #endif
    _model = State(initialValue: try! AppModel(launch: LaunchOptions(arguments: arguments)))
  }

  var body: some View {
    NavigationStack {
      ProgressScreen()
    }
    .environment(model)
  }
}

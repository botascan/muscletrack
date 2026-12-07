import Foundation
import GainCore
import GainData
import Testing

@testable import MuscleTrack

@MainActor
struct ProgressReportTests {
  let us = Locale(identifier: "en_US")
  let today = DayKey(year: 2026, month: 12, day: 6)  // a Sunday
  let adult = SafetyState(isAdult: true, screening: .no, coachingPaused: false)
  let minor = SafetyState(isAdult: false, screening: .unanswered, coachingPaused: false)

  private func target(
    _ effective: DayKey, calories: Double = 3200, source: TargetSource = .onboarding,
    reason: String = ""
  ) -> ProgressReport.TargetItem {
    var values = TargetValues.prototypeDefaults
    values.calories = calories
    values.caloriesMin = calories - 100
    values.caloriesMax = calories + 200
    return ProgressReport.TargetItem(
      id: UUID(), effectiveDay: effective,
      createdAt: Date(timeIntervalSince1970: Double(effective.dayNumber) * 86_400),
      values: values, source: source, reason: reason)
  }

  private func summary(
    _ day: DayKey, kcal: Double, protein: Double = 150, tags: Set<DayTagKind> = []
  )
    -> DaySummary
  {
    DaySummary(
      day: day, macros: Macros(kcal: kcal, protein: protein, carbs: 300, fat: 90),
      entryCount: kcal > 0 ? 5 : 0, completion: .unknown, tags: tags)
  }

  private func input(
    weighIns: [WeightPoint] = [], summaries: [DaySummary] = [],
    targets: [ProgressReport.TargetItem]? = nil, safety: SafetyState? = nil
  ) -> ProgressReport.Input {
    ProgressReport.Input(
      today: today, weighIns: weighIns,
      summaries: Dictionary(uniqueKeysWithValues: summaries.map { ($0.day, $0) }),
      targets: targets ?? [target(today.adding(days: -90))], checkInWeekday: 1,
      safety: safety ?? adult)
  }

  /// 0.30 kg a week, every day for `days` days ending yesterday.
  private func steadyWeighIns(days: Int = 40) -> [WeightPoint] {
    (1...days).map { offset in
      WeightPoint(day: today.adding(days: -offset), kg: 70 - 0.3 * Double(offset) / 7)
    }
  }

  @Test func noWeighInsMeansNoTrendAndNoRate() {
    let report = ProgressReport.build(input())
    #expect(!report.hasTrend)
    #expect(report.rate == nil)
    #expect(report.latestWeighIn == nil)
    #expect(report.weeks.count == 8)
    #expect(report.fuelDays.count == 30)
    #expect(report.fuelDays.last?.day == today)
  }

  @Test func oneWeighInStillShowsTheEmptyState() {
    let report = ProgressReport.build(input(weighIns: [WeightPoint(day: today, kg: 70)]))
    #expect(!report.hasTrend)
    #expect(report.latestWeighIn?.kg == 70)
  }

  @Test func adultsGetTheEarlyRate() throws {
    let report = ProgressReport.build(input(weighIns: steadyWeighIns()))
    #expect(report.hasTrend)
    #expect(report.trend.count == report.weighIns.count)
    let rate = try #require(report.rate)
    #expect(abs(rate.kgPerWeek - 0.30) < 1e-9)
    #expect(
      ProgressCopy.rateLine(rate, unitSystem: .metric, locale: us)
        == "Rate over the last 14 days: +0.30 kg a week. Early estimate.")
  }

  @Test func underEighteenGetsNoRateAndNoTargets() {
    let report = ProgressReport.build(
      input(
        weighIns: steadyWeighIns(),
        summaries: [summary(today.adding(days: -1), kcal: 2500)],
        targets: [
          target(today.adding(days: -90)), target(today.adding(days: -10), calories: 3400),
        ],
        safety: minor))
    #expect(report.hasTrend)
    #expect(report.rate == nil)
    #expect(!report.rateVisible)
    #expect(report.targetChanges.isEmpty)
    #expect(report.targetChangeDays.isEmpty)
    #expect(report.fuelDays.allSatisfy { $0.range == nil && $0.target == nil })
    #expect(report.weeks.allSatisfy { $0.kcalStatus == nil })
  }

  @Test func trendIsSmoothedWithTheLeadDays() {
    let points = steadyWeighIns(days: 100)
    let report = ProgressReport.build(input(weighIns: points))
    let all = WeightMath.smoothedTrend(points)
    #expect(report.weighIns.allSatisfy { $0.day >= report.chartStart })
    #expect(report.weighIns.count == ProgressReport.chartDays - 1)  // none today
    // The first trend value already carries the smoothing from the lead days.
    #expect(report.trend.first == all.first(where: { $0.day >= report.chartStart }))
  }

  @Test func weeksAverageOnlyLoggedDays() throws {
    let report = ProgressReport.build(
      input(
        weighIns: [
          WeightPoint(day: today.adding(days: -2), kg: 70),
          WeightPoint(day: today.adding(days: -1), kg: 71),
        ],
        summaries: [
          summary(today.adding(days: -1), kcal: 3000, protein: 160),
          summary(today.adding(days: -2), kcal: 3400, protein: 140),
          summary(today.adding(days: -3), kcal: 0),
        ]))
    let week = try #require(report.weeks.first)
    #expect(week.isCurrent)
    #expect(week.end == today)  // weeks end on the check-in day (Sunday)
    #expect(week.start == today.adding(days: -6))
    #expect(week.loggedDays == 2)
    #expect(week.averageKcal == 3200)
    #expect(week.averageProtein == 150)
    #expect(week.averageWeightKg == 70.5)
    #expect(week.kcalStatus == .inRange)
    #expect(report.weeks[1].loggedDays == 0)
    #expect(report.weeks[1].averageKcal == nil)
  }

  @Test func fuelDaysCarryTheTargetInForceThatDay() {
    let change = today.adding(days: -10)
    let report = ProgressReport.build(
      input(
        summaries: [summary(today.adding(days: -11), kcal: 3000), summary(change, kcal: 3300)],
        targets: [target(today.adding(days: -90)), target(change, calories: 3450, source: .coach)]))
    let before = report.fuelDays.first { $0.day == today.adding(days: -11) }
    let after = report.fuelDays.first { $0.day == change }
    #expect(before?.target == 3200)
    #expect(after?.target == 3450)
    #expect(after?.range == 3350...3650)
    #expect(report.loggedFuelDays.count == 2)
    #expect(report.targetChangeDays == [change])
    #expect(report.targetChanges.map(\.values.calories) == [3450, 3200])
  }

  @Test func dayTagsBecomeMarkers() {
    let sick = today.adding(days: -5)
    let report = ProgressReport.build(
      input(summaries: [summary(sick, kcal: 1500, tags: [.sick, .routineChange])]))
    #expect(report.tagMarkers.map(\.kind) == [.routineChange, .sick])
    #expect(report.tagMarkers.allSatisfy { $0.day == sick })
  }

  @Test func numbersLightCopyHasNoCalorieFigures() {
    let report = ProgressReport.build(
      input(summaries: (1...10).map { summary(today.adding(days: -$0), kcal: 3150) }))
    let light = ProgressCopy.fuelSummary(report, numbersLight: true, locale: us)
    #expect(!light.contains("kcal"))
    #expect(light == "10 of the last 30 days logged. 10 days in your calorie range.")
    let full = ProgressCopy.fuelSummary(report, numbersLight: false, locale: us)
    #expect(full.contains("3,150 kcal"))
    let week = report.weeks[0]
    let lines = ProgressCopy.weekLines(week, numbersLight: true, unitSystem: .metric, locale: us)
    #expect(lines.allSatisfy { !$0.contains("kcal") })
    #expect(lines.first == "In your calorie range on average")
    let values = ProgressCopy.targetValues(.prototypeDefaults, numbersLight: true, locale: us)
    #expect(!values.contains("kcal"))
  }

  @Test func signedWeightsAndChanges() {
    #expect(ProgressCopy.signedWeight(kg: -0.123, unitSystem: .metric, locale: us) == "-0.12 kg")
    #expect(ProgressCopy.signedWeight(kg: 0.001, unitSystem: .metric, locale: us) == "+0.00 kg")
    #expect(ProgressCopy.signedWeight(kg: 0.3, unitSystem: .imperial, locale: us) == "+0.66 lb")
    var raised = TargetValues.prototypeDefaults
    raised.calories = 3450
    #expect(
      ProgressCopy.calorieChange(
        from: .prototypeDefaults, to: raised, numbersLight: false, locale: us) == "Up 250 kcal")
    #expect(
      ProgressCopy.calorieChange(
        from: .prototypeDefaults, to: raised, numbersLight: true, locale: us)
        == "Calorie target raised")
    #expect(
      ProgressCopy.calorieChange(from: nil, to: raised, numbersLight: false, locale: us) == nil)
    #expect(ProgressCopy.reasonText(CLIImporter.targetReason, source: .importCLI) == nil)
    #expect(ProgressCopy.reasonText(" Week 4 check-in ", source: .coach) == "Week 4 check-in")
    // Reasons the app stores itself show as display text, as in Settings (S10).
    #expect(
      ProgressCopy.reasonText(SettingsTargetReason.onboarding, source: .onboarding)
        == SettingsTargetReason.display(SettingsTargetReason.onboarding))
    #expect(
      ProgressCopy.reasonText(SettingsTargetReason.onboarding, source: .onboarding)
        == "Starting targets from setup")
    #expect(
      ProgressCopy.reasonText(SettingsTargetReason.skipOnboarding, source: .manual)
        == "Prototype defaults")
  }

  @Test func progressCopyFollowsTheRules() {
    let report = ProgressReport.build(
      input(
        weighIns: steadyWeighIns(),
        summaries: (1...10).map { summary(today.adding(days: -$0), kcal: 2500) }))
    var texts = [
      ProgressCopy.weightSummary(report, unitSystem: .metric, locale: us),
      ProgressCopy.fuelSummary(report, numbersLight: false, locale: us),
      ProgressCopy.fuelSummary(report, numbersLight: true, locale: us),
    ]
    texts += RangeStatus.allCasesForTests.map(ProgressCopy.statusText)
    texts += TargetSource.allCases.map(ProgressCopy.sourceLabel)
    texts += DayTagKind.allCases.map(ProgressCopy.tagName)
    for week in report.weeks {
      texts += ProgressCopy.weekLines(week, numbersLight: false, unitSystem: .metric, locale: us)
    }
    for text in texts {
      #expect(!text.isEmpty)
      #expect(FoodCopyRules.violations(text).isEmpty, "\(text)")
    }
    let weight = ProgressCopy.weightSummary(report, unitSystem: .metric, locale: us)
    #expect(weight.hasPrefix("Weigh-ins in the last 8 weeks: 40. The trend line went from "))
    // Automatic grammar agreement resolves "day" (checked here, since "weigh-in" is not).
    #expect(
      ProgressCopy.fuelSummary(report, numbersLight: true, locale: us)
        == "10 of the last 30 days logged. 0 days in your calorie range.")
    let week = ProgressCopy.weekLines(
      report.weeks[0], numbersLight: false, unitSystem: .metric, locale: us)
    #expect(week.contains("Days logged: 6"), "\(week)")
  }

  #if DEBUG
    @Test func steadyGainerPersonaHasATrendAndARate() throws {
      let model = try AppModel(
        launch: LaunchOptions(arguments: [
          "-ui-testing", "-skip-onboarding", "-today", "2026-12-06", "-persona", "steadyGainer",
        ]))
      let day = model.today()
      let first = ProgressReport.firstDayNeeded(today: day, checkInWeekday: 1)
      let report = ProgressReport.build(
        ProgressReport.Input(
          today: day,
          weighIns: WeighInRepository(context: model.context).points(from: first, through: day),
          summaries: JournalRepository(context: model.context).summaries(from: first, through: day),
          targets: TargetRepository(context: model.context).history().map(
            ProgressReport.TargetItem.init),
          checkInWeekday: 1, safety: adult))
      #expect(report.hasTrend)
      let rate = try #require(report.rate)
      #expect(rate.kgPerWeek > 0)
      #expect(report.loggedFuelDays.count == 29)  // history ends yesterday
      #expect(report.targetChanges.count == 1)
    }
  #endif
}

extension RangeStatus {
  fileprivate static let allCasesForTests: [RangeStatus] = [.inRange, .close, .below, .above]
}

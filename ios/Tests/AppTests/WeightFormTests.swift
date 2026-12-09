import Foundation
import GainCore
import GainData
import Testing

@testable import MuscleTrack

@MainActor
struct WeightFormTests {
  let us = Locale(identifier: "en_US")
  let gb = Locale(identifier: "en_GB")
  let today = DayKey(year: 2026, month: 12, day: 6)

  private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
  }

  @Test func offersTodayAndTheSixDaysBefore() {
    let days = WeighInForm.selectableDays(today: today)
    #expect(days.count == 7)
    #expect(days.first == today)
    #expect(days.last == DayKey(year: 2026, month: 11, day: 30))
    #expect(WeighInForm.dayLabel(today, today: today, calendar: utc, locale: us) == "Today")
    #expect(
      WeighInForm.dayLabel(today.adding(days: -1), today: today, calendar: utc, locale: us)
        == "Yesterday")
    #expect(
      WeighInForm.dayLabel(today.adding(days: -3), today: today, calendar: utc, locale: us)
        .contains("Thursday"))
  }

  @Test func fieldShowsOneDecimalInThePersonsUnits() {
    #expect(WeighInForm.fieldText(kg: 70.25, unitSystem: .metric, locale: us) == "70.3")
    #expect(WeighInForm.fieldText(kg: 70, unitSystem: .metric, locale: us) == "70.0")
    #expect(WeighInForm.fieldText(kg: 70, unitSystem: .imperial, locale: us) == "154.3")
    #expect(
      WeighInForm.fieldText(kg: 70.2, unitSystem: .metric, locale: Locale(identifier: "de_DE"))
        == "70,2")
  }

  @Test func typedWeightIsStoredInKilograms() throws {
    #expect(WeighInForm.kg(from: "70,4", unitSystem: .metric, locale: us) == 70.4)
    let kg = try #require(WeighInForm.kg(from: "154.3", unitSystem: .imperial, locale: us))
    #expect(abs(kg - 69.989) < 0.01)
    #expect(WeighInForm.kg(from: "", unitSystem: .metric, locale: us) == nil)
    #expect(WeighInForm.kg(from: "0", unitSystem: .metric, locale: us) == nil)
  }

  @Test func measuredAtIsNowTodayAndNoonEarlier() {
    let now = Date(timeIntervalSince1970: 1_796_000_000)
    #expect(WeighInForm.measuredAt(day: today, today: today, now: now, calendar: utc) == now)
    let earlier = today.adding(days: -2)
    #expect(
      WeighInForm.measuredAt(day: earlier, today: today, now: now, calendar: utc)
        == earlier.noon(calendar: utc))
  }

  private func points(_ values: [(Int, Double)]) -> [WeightPoint] {
    values.map { WeightPoint(day: today.adding(days: $0.0), kg: $0.1) }
  }

  @Test func farWeightIsQueriedWithItsDistance() throws {
    let recent = points([(-3, 70.0), (-2, 70.2), (-1, 70.1), (1, 70.3), (2, 70.2), (3, 70.4)])
    let distance = try #require(
      WeighInForm.outlierDistanceKg(newKg: 73.5, on: today, recent: recent))
    // Median of the six neighbours is (70.2 + 70.2) / 2.
    #expect(abs(distance - 3.3) < 1e-9)
    #expect(WeighInForm.outlierDistanceKg(newKg: 71.0, on: today, recent: recent) == nil)
  }

  @Test func theDaysOwnWeighInIsReplacedNotCounted() {
    // Today already has 90 kg (a typing slip); the new 70.1 is compared with the others only.
    let recent = points([(-3, 70.0), (-2, 70.2), (-1, 70.1), (0, 90.0)])
    #expect(WeighInForm.outlierDistanceKg(newKg: 70.1, on: today, recent: recent) == nil)
  }

  @Test func tooFewNeighboursAreNeverQueried() {
    let recent = points([(-2, 70.0), (-1, 70.1)])
    #expect(WeighInForm.outlierDistanceKg(newKg: 80, on: today, recent: recent) == nil)
    let far = points([(-20, 70.0), (-19, 70.1), (-18, 70.0)])
    #expect(WeighInForm.outlierDistanceKg(newKg: 80, on: today, recent: far) == nil)
  }

  @Test func replacesLineNamesTheWeightAndTime() {
    let measured = utc.date(
      from: DateComponents(year: 2026, month: 12, day: 6, hour: 7, minute: 10))!
    let text = WeighInForm.replacesText(
      kg: 70.2, measuredAt: measured, unitSystem: .metric, calendar: utc, locale: gb)
    // The time is the locale's short time in the given calendar's time zone.
    let time = measured.formatted(
      Date.FormatStyle(
        date: .omitted, time: .shortened, locale: gb, calendar: utc, timeZone: utc.timeZone))
    #expect(time.contains("7:10"))
    #expect(text == "Replaces 70.2 kg from \(time).")
    let pounds = WeighInForm.replacesText(
      kg: 70.2, measuredAt: measured, unitSystem: .imperial, calendar: utc, locale: gb)
    #expect(pounds.hasPrefix("Replaces 154.8 lb from"))
  }

  @Test func outlierQuestionAndRangeCopy() {
    #expect(
      WeighInForm.outlierTitle(distanceKg: 3.1, unitSystem: .metric, locale: us)
        == "That's 3.1 kg from your recent weigh-ins.")
    let range = WeighInForm.rangeMessage(unitSystem: .metric, locale: us)
    #expect(range == "Enter a weight between 20.0 kg and 400.0 kg.")
    for text in [range, WeighInForm.rangeMessage(unitSystem: .imperial, locale: us)] {
      #expect(FoodCopyRules.violations(text).isEmpty)
    }
  }

  @Test func secondManualEntryReplacesTheFirst() throws {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
    let day = model.today()
    let first = WeighInForm.measuredAt(
      day: day, today: day, now: model.clock.now(), calendar: model.calendar)
    let inserted = try model.logService.recordWeighIn(kg: 70.2, on: day, measuredAt: first)
    guard case .inserted = inserted else {
      Issue.record("Expected an insert, got \(inserted)")
      return
    }
    let later = first.addingTimeInterval(600)
    let replaced = try model.logService.recordWeighIn(kg: 70.6, on: day, measuredAt: later)
    guard case .replaced(_, let previousKg, let previousAt) = replaced else {
      Issue.record("Expected a replacement, got \(replaced)")
      return
    }
    #expect(previousKg == 70.2)
    #expect(previousAt == first)
    #expect(WeighInRepository(context: model.context).weighIn(on: day)?.kg == 70.6)
  }
}

import Foundation
import Testing

@testable import GainCore

@Suite("Macros")
struct MacrosTests {
  @Test func addsComponentwise() {
    let a = Macros(kcal: 100, protein: 10, carbs: 20, fat: 5)
    let b = Macros(kcal: 50.5, protein: 1, carbs: 2, fat: 0.5)
    #expect(a + b == Macros(kcal: 150.5, protein: 11, carbs: 22, fat: 5.5))
    var c = a
    c += b
    #expect(c == a + b)
  }

  @Test func zeroIsIdentityAndSumOfEmptyIsZero() {
    let a = Macros(kcal: 1, protein: 2, carbs: 3, fat: 4)
    #expect(a + .zero == a)
    #expect([Macros]().sum() == .zero)
    #expect([a, a].sum() == a.scaled(by: 2))
  }

  @Test func scalesAllFields() {
    let a = Macros(kcal: 100, protein: 10, carbs: 20, fat: 4)
    #expect(a.scaled(by: 0.5) == Macros(kcal: 50, protein: 5, carbs: 10, fat: 2))
  }

  @Test func roundTripsThroughCodable() throws {
    let a = Macros(kcal: 819.1, protein: 32.2, carbs: 102.34, fat: 31.95)
    let data = try JSONEncoder().encode(a)
    #expect(try JSONDecoder().decode(Macros.self, from: data) == a)
  }
}

@Suite("DayKey")
struct DayKeyTests {
  private func calendar(_ tz: String) -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: tz)!
    return cal
  }

  private func date(_ iso: String) -> Date {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f.date(from: iso)!
  }

  @Test func parsesAndFormatsISODates() {
    let key = DayKey("2026-12-06")
    #expect(key?.rawValue == "2026-12-06")
    #expect(key?.year == 2026)
    #expect(key?.month == 12)
    #expect(key?.day == 6)
    #expect(DayKey(year: 2026, month: 1, day: 5).rawValue == "2026-01-05")
  }

  @Test(arguments: [
    "2026-13-01", "2026-02-30", "2026-2-03", "20261206", "", "abcd-ef-gh", "2025-02-29",
  ])
  func rejectsInvalidStrings(_ text: String) {
    #expect(DayKey(text) == nil)
  }

  @Test func acceptsLeapDay() {
    #expect(DayKey("2024-02-29") != nil)
  }

  @Test func addsDaysAcrossMonthsYearsAndLeapDays() {
    let k = DayKey("2024-02-28")!
    #expect(k.adding(days: 1).rawValue == "2024-02-29")
    #expect(k.adding(days: 2).rawValue == "2024-03-01")
    #expect(DayKey("2026-12-31")!.adding(days: 1).rawValue == "2027-01-01")
    #expect(DayKey("2027-01-01")!.adding(days: -1).rawValue == "2026-12-31")
    #expect(DayKey("2026-12-06")!.adding(days: -60).rawValue == "2026-10-07")
  }

  @Test func countsDaysBetween() {
    let a = DayKey("2026-10-07")!
    let b = DayKey("2026-12-06")!
    #expect(b.days(since: a) == 60)
    #expect(a.days(since: b) == -60)
    #expect(a.days(since: a) == 0)
  }

  @Test func ordersChronologically() {
    #expect(DayKey("2026-01-31")! < DayKey("2026-02-01")!)
    #expect(DayKey("2025-12-31")! < DayKey("2026-01-01")!)
  }

  @Test func weekdayMatchesGregorianCalendar() {
    // 6 December 2026 is a Sunday (Calendar weekday 1).
    #expect(DayKey("2026-12-06")!.weekday == 1)
    #expect(DayKey("2026-12-07")!.weekday == 2)
    #expect(DayKey("2026-12-12")!.weekday == 7)
  }

  @Test func usesLocalDateWithMidnightStart() {
    let cal = calendar("Europe/Vienna")
    // 23:30 UTC on 5 Dec is 00:30 on 6 Dec in Vienna.
    let key = DayKey.containing(date("2026-12-05T23:30:00Z"), calendar: cal, dayStartHour: 0)
    #expect(key.rawValue == "2026-12-06")
  }

  @Test func dayStartHourMovesLateNightToPreviousDay() {
    let cal = calendar("Europe/Vienna")
    // 02:30 local on 6 Dec with a 03:00 day start belongs to 5 Dec.
    let late = date("2026-12-06T01:30:00Z")
    #expect(DayKey.containing(late, calendar: cal, dayStartHour: 3).rawValue == "2026-12-05")
    #expect(DayKey.containing(late, calendar: cal, dayStartHour: 0).rawValue == "2026-12-06")
    // Exactly at the day-start hour the new day begins.
    let atStart = date("2026-12-06T02:00:00Z")
    #expect(DayKey.containing(atStart, calendar: cal, dayStartHour: 3).rawValue == "2026-12-06")
  }

  @Test func dayStartHourIsClampedToMidnightThroughFour() {
    let cal = calendar("UTC")
    let d = date("2026-12-06T05:00:00Z")
    #expect(DayKey.containing(d, calendar: cal, dayStartHour: 9).rawValue == "2026-12-06")
    #expect(DayKey.containing(d, calendar: cal, dayStartHour: -3).rawValue == "2026-12-06")
  }

  @Test func handlesDaylightSavingTransitions() {
    let cal = calendar("Europe/Vienna")
    // 29 March 2026: clocks go from 02:00 to 03:00. 01:30 UTC is 03:30 local.
    #expect(
      DayKey.containing(date("2026-03-29T01:30:00Z"), calendar: cal, dayStartHour: 3).rawValue
        == "2026-03-29")
    // 25 October 2026: clocks go back. 00:30 UTC is 02:30 local (summer time) -> previous day.
    #expect(
      DayKey.containing(date("2026-10-25T00:30:00Z"), calendar: cal, dayStartHour: 3).rawValue
        == "2026-10-24")
  }

  @Test func startDateIsLocalMidnightPlusDayStartHour() {
    let cal = calendar("Europe/Vienna")
    let key = DayKey("2026-12-06")!
    #expect(key.startDate(calendar: cal, dayStartHour: 0) == date("2026-12-05T23:00:00Z"))
    #expect(key.startDate(calendar: cal, dayStartHour: 3) == date("2026-12-06T02:00:00Z"))
  }

  @Test func noonDateForImportedEntries() {
    let cal = calendar("Europe/Vienna")
    #expect(DayKey("2026-12-06")!.noon(calendar: cal) == date("2026-12-06T11:00:00Z"))
  }

  /// Day keys are Gregorian whatever calendar the person uses (C1/D3/K1 in DECISIONS.md):
  /// the user's calendar supplies only the time zone.
  @Test(arguments: [
    Calendar.Identifier.hebrew, .persian, .islamicUmmAlQura, .japanese, .buddhist, .indian,
    .chinese,
  ])
  func usesGregorianDaysForAnyCalendar(_ identifier: Calendar.Identifier) {
    var cal = Calendar(identifier: identifier)
    cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
    // 23:30 UTC on 5 Dec is 00:30 on 6 Dec in Vienna.
    let key = DayKey.containing(date("2026-12-05T23:30:00Z"), calendar: cal, dayStartHour: 0)
    #expect(key.rawValue == "2026-12-06")
    #expect(
      DayKey("2026-12-06")!.startDate(calendar: cal, dayStartHour: 3)
        == date("2026-12-06T02:00:00Z"))
    #expect(DayKey("2026-12-06")!.noon(calendar: cal) == date("2026-12-06T11:00:00Z"))
    #expect(DayKey("2026-12-06")!.date(hour: 7, calendar: cal) == date("2026-12-06T06:00:00Z"))
  }

  /// Days that are not valid Gregorian triples in another calendar (Hebrew 13th month,
  /// Persian 31-day months, Umm al-Qura day 30) must not trap.
  @Test func everyDayOf2026IsContainedUnderEveryCalendar() {
    let identifiers: [Calendar.Identifier] = [.hebrew, .persian, .islamicUmmAlQura, .indian]
    for identifier in identifiers {
      var cal = Calendar(identifier: identifier)
      cal.timeZone = TimeZone(identifier: "UTC")!
      var day = DayKey("2026-01-01")!
      while day.year == 2026 {
        let noon = day.noon(calendar: cal)
        #expect(DayKey.containing(noon, calendar: cal, dayStartHour: 0) == day)
        day = day.adding(days: 1)
      }
    }
  }

  @Test func dateAtHourAndMinute() {
    let cal = calendar("Europe/Vienna")
    #expect(
      DayKey("2026-12-06")!.date(hour: 9, minute: 30, calendar: cal)
        == date("2026-12-06T08:30:00Z"))
  }

  @Test func rangeIsInclusiveAndEmptyWhenReversed() {
    let a = DayKey("2026-12-01")!
    let b = DayKey("2026-12-03")!
    #expect(
      DayKey.range(from: a, through: b).map(\.rawValue) == [
        "2026-12-01", "2026-12-02", "2026-12-03",
      ])
    #expect(DayKey.range(from: b, through: a).isEmpty)
  }

  @Test func codableAsPlainString() throws {
    let key = DayKey("2026-12-06")!
    let data = try JSONEncoder().encode([key])
    #expect(String(decoding: data, as: UTF8.self) == "[\"2026-12-06\"]")
    #expect(try JSONDecoder().decode([DayKey].self, from: data) == [key])
  }
}

@Suite("Clock")
struct ClockTests {
  @Test func fixedClockReturnsItsDate() {
    let d = Date(timeIntervalSince1970: 1_000_000)
    #expect(FixedClock(d).now() == d)
  }

  @Test func offsetClockShiftsBase() {
    let base = FixedClock(Date(timeIntervalSince1970: 0))
    #expect(OffsetClock(base: base, offset: 86_400).now() == Date(timeIntervalSince1970: 86_400))
  }
}

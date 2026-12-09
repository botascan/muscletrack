import Foundation
import GainCore
import SwiftData
import Testing

@testable import GainData

@Suite("Export: CSV")
@MainActor
struct ExportCSVTests {
  let container: ModelContainer
  var context: ModelContext { container.mainContext }

  init() throws {
    container = try GainStore.makeContainer(.inMemory)
  }

  func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

  @Test func logEntriesAreQuotedPerRFC4180() throws {
    let tricky = LogEntry(
      dayKey: "2026-10-01", loggedAt: date("2026-10-01T06:05:00Z"), timeZoneID: "Europe/Vienna")
    context.insert(tricky)
    tricky.foodName = "Toast, \"buttered\"\nwith jam"
    tricky.unitName = "slice"
    tricky.quantity = 2
    tricky.macros = Macros(kcal: 312.5, protein: 8.25, carbs: 40, fat: 12.0004)
    tricky.mealName = "Breakfast, early"
    tricky.source = .widget

    let quick = LogEntry(
      dayKey: "2026-10-01", loggedAt: date("2026-10-01T18:30:00Z"), timeZoneID: "America/New_York")
    context.insert(quick)
    quick.foodName = "Restaurant\r\nmeal"
    quick.unitName = "serving"
    quick.quantity = 1
    quick.macros = Macros(kcal: 3000, protein: 0.1 + 0.2, carbs: 1234.5, fat: 0)
    quick.isEstimate = true
    quick.source = .importCLI

    let earlier = LogEntry(
      dayKey: "2026-09-30", loggedAt: date("2026-09-30T10:00:00Z"), timeZoneID: "UTC")
    context.insert(earlier)
    earlier.foodName = "Oats (dry)"
    earlier.quantity = 80
    earlier.macros = Macros(kcal: 300, protein: 10.4, carbs: 48, fat: 5.6)
    try context.save()

    let csv = try Exporter.logEntriesCSV(context)
    let expected =
      "date,time,food,quantity,unit,kcal,protein,carbs,fat,meal,estimate,source\r\n"
      + "2026-09-30,10:00,Oats (dry),80,g,300,10.4,48,5.6,,false,app\r\n"
      + "2026-10-01,08:05,\"Toast, \"\"buttered\"\"\nwith jam\",2,slice,312.5,8.25,40,12,"
      + "\"Breakfast, early\",false,widget\r\n"
      + "2026-10-01,14:30,\"Restaurant\r\nmeal\",1,serving,3000,0.3,1234.5,0,,true,importCLI\r\n"
    #expect(csv == expected)
  }

  @Test func weighInsUseTheGivenTimeZone() throws {
    context.insert(
      WeighIn(
        dayKey: "2026-10-02", measuredAt: date("2026-10-02T05:00:00Z"), kg: 72.35,
        source: .importCLI))
    context.insert(
      WeighIn(
        dayKey: "2026-10-01", measuredAt: date("2026-10-01T04:45:00Z"), kg: 72, source: .manual))
    try context.save()

    let vienna = try #require(TimeZone(identifier: "Europe/Vienna"))
    let csv = try Exporter.weighInsCSV(context, timeZone: vienna)
    #expect(
      csv
        == "date,time,kg,source\r\n2026-10-01,06:45,72,manual\r\n2026-10-02,07:00,72.35,importCLI\r\n"
    )
    // The public variant produces the same columns.
    #expect(try Exporter.weighInsCSV(context).hasPrefix("date,time,kg,source\r\n"))
  }

  @Test func emptyStoreGivesOnlyHeaders() throws {
    #expect(
      try Exporter.logEntriesCSV(context)
        == "date,time,food,quantity,unit,kcal,protein,carbs,fat,meal,estimate,source\r\n")
    #expect(try Exporter.weighInsCSV(context) == "date,time,kg,source\r\n")
  }

  /// Spreadsheets run a cell that starts with = + - @, tab or CR as a formula (D8). Free text
  /// gets a leading apostrophe; numbers stay as they are.
  @Test func textThatLooksLikeAFormulaIsDefused() {
    #expect(
      ExportCSV.field(ExportCSV.text("=HYPERLINK(\"x\")")) == "\"'=HYPERLINK(\"\"x\"\")\"")
    #expect(ExportCSV.text("+1 bar") == "'+1 bar")
    #expect(ExportCSV.text("-cmd") == "'-cmd")
    #expect(ExportCSV.text("@SUM(A1)") == "'@SUM(A1)")
    #expect(ExportCSV.text("\tTab") == "'\tTab")
    #expect(ExportCSV.text("Oats") == "Oats")
    #expect(ExportCSV.text("") == "")
    #expect(ExportCSV.number(-1.5) == "-1.5")
  }

  @Test func fieldsAreQuotedOnlyWhenNeeded() {
    #expect(ExportCSV.field("Oats") == "Oats")
    #expect(ExportCSV.field("") == "")
    #expect(ExportCSV.field("a,b") == "\"a,b\"")
    #expect(ExportCSV.field("say \"hi\"") == "\"say \"\"hi\"\"\"")
    #expect(ExportCSV.field("line\nbreak") == "\"line\nbreak\"")
    #expect(ExportCSV.field("cr\rreturn") == "\"cr\rreturn\"")
    #expect(ExportCSV.field("crlf\r\nbreak") == "\"crlf\r\nbreak\"")
    #expect(ExportCSV.field("Crème brûlée") == "Crème brûlée")
  }

  @Test func numbersUseADotAndNoGrouping() {
    #expect(ExportCSV.number(1234.5) == "1234.5")
    #expect(ExportCSV.number(12_345_678) == "12345678")
    #expect(ExportCSV.number(0.1 + 0.2) == "0.3")
    #expect(ExportCSV.number(0.0004) == "0")
    #expect(ExportCSV.number(0.001) == "0.001")
    #expect(ExportCSV.number(-0.0) == "0")
    #expect(ExportCSV.number(-2.5) == "-2.5")
    #expect(ExportCSV.number(72.35) == "72.35")
    #expect(ExportCSV.number(.nan) == "")
  }
}

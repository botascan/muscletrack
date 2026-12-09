import Foundation
import GainCore
import GainData
import SwiftData
import Testing
import UniformTypeIdentifiers

@testable import MuscleTrack

@MainActor
struct DataTransferExportTests {
  final class Counter {
    var count = 0
  }

  let day = DayKey(year: 2026, month: 12, day: 6)

  @Test func fileNamesFollowTheBrief() {
    #expect(ExportKind.json.fileName(on: day) == "MuscleTrack-export-2026-12-06.json")
    #expect(ExportKind.logCSV.fileName(on: day) == "MuscleTrack-export-2026-12-06-log.csv")
    #expect(ExportKind.weightsCSV.fileName(on: day) == "MuscleTrack-export-2026-12-06-weights.csv")
    #expect(ExportKind.json.contentType == .json)
    #expect(ExportKind.logCSV.contentType == .commaSeparatedText)
  }

  @Test func bundleHoldsTheJSONAndBothCSVs() throws {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
    let meal = try #require(MealRepository(context: model.context).all().first)
    try model.logService.logMeal(meal, on: model.today())
    try model.logService.recordWeighIn(kg: 70.4, on: model.today(), measuredAt: model.clock.now())

    let bundle = try ExportBundle.make(
      context: model.context, exportedAt: model.clock.now(), day: model.today())
    let json = try #require(
      try JSONSerialization.jsonObject(with: bundle.json) as? [String: Any])
    #expect(json["version"] as? Int == ExportDocument.currentVersion)
    #expect((json["logEntries"] as? [Any])?.isEmpty == false)

    let log = try #require(String(data: bundle.logCSV, encoding: .utf8))
    #expect(
      log.hasPrefix("date,time,food,quantity,unit,kcal,protein,carbs,fat,meal,estimate,source"))
    #expect(log.contains(meal.name))
    let weights = try #require(String(data: bundle.weightsCSV, encoding: .utf8))
    #expect(weights.hasPrefix("date,time,kg,source"))
    #expect(weights.contains("70.4"))

    #expect(bundle.file(.weightsCSV).fileName == ExportKind.weightsCSV.fileName(on: model.today()))
    #expect(bundle.file(.json).data == bundle.json)
  }

  /// Each share builds only its own file, and only when the share sheet asks (K3).
  @Test func aShareBuildsItsFileOnlyWhenAsked() async throws {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
    try model.logService.recordWeighIn(kg: 70.4, on: model.today(), measuredAt: model.clock.now())
    let builds = Counter()
    let share = ExportShare(kind: .weightsCSV, fileName: ExportKind.weightsCSV.fileName(on: day)) {
      builds.count += 1
      return try ExportBundle.data(
        .weightsCSV, context: model.context, exportedAt: model.clock.now())
    }
    #expect(builds.count == 0)
    let file = try await share.file()
    #expect(builds.count == 1)
    #expect(file.fileName == "MuscleTrack-export-2026-12-06-weights.csv")
    #expect(file.kind == .weightsCSV)
    let bundle = try ExportBundle.make(
      context: model.context, exportedAt: model.clock.now(), day: day)
    #expect(file.data == bundle.weightsCSV)
    #expect(String(decoding: file.data, as: UTF8.self).contains("70.4"))
  }

  @Test func sharingWritesARealFileWithTheExactName() throws {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "export-test-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = ExportFile(
      kind: .logCSV, fileName: ExportKind.logCSV.fileName(on: day), data: Data("a,b\r\n".utf8))
    let url = try file.write(in: folder)
    #expect(url.lastPathComponent == "MuscleTrack-export-2026-12-06-log.csv")
    #expect(try Data(contentsOf: url) == Data("a,b\r\n".utf8))
    // Writing again replaces the file.
    _ = try ExportFile(kind: .logCSV, fileName: file.fileName, data: Data("c\r\n".utf8)).write(
      in: folder)
    #expect(try Data(contentsOf: url) == Data("c\r\n".utf8))

    ExportFile.removeOldFiles(in: folder)
    #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
  }
}

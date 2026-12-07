import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// The CLI import flow with injected operations (F22, 04).
@MainActor
struct CLIImportModelTests {
  /// Records what the flow asked for, in order.
  final class Recorder {
    var calls: [String] = []
    /// The flow, to read its phase from inside an operation.
    weak var flow: CLIImportModel?
    var phaseAtBackup: CLIImportModel.Phase?
  }

  /// What the synthetic fixture would import into a fresh store, read for real. The fake
  /// operations below return it (or a copy with changed counts).
  private static func fixturePreview() throws -> CLIImportPreview {
    let model = try AppModel(launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
    return try CLIImporter.preview(CLIImporter.read(url: fixtureURL), context: model.context)
  }

  /// The same preview with nothing new in it, as after a first import.
  private static func nothingNew(_ preview: CLIImportPreview) -> CLIImportPreview {
    var copy = preview
    copy.newFoods = 0
    copy.meals = 0
    copy.newLogEntries = 0
    copy.newWeighIns = 0
    copy.targets = nil
    return copy
  }

  private static let fixtureURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // AppTests
    .deletingLastPathComponent()  // Tests
    .deletingLastPathComponent()  // ios
    .appending(path: "Packages/GainData/Tests/GainDataTests/Resources/cli-v1.db")

  /// A flow whose "file" is the real synthetic fixture, read for real, with fake store steps.
  private func makeFlow(
    recorder: Recorder, preview: CLIImportPreview,
    backup: BackupOutcome = .written(fileName: "MuscleTrack-2026-12-06.json"),
    read: (@Sendable (URL) throws -> CLIDatabase)? = nil
  ) -> CLIImportModel {
    CLIImportModel(
      operations: .init(
        read: read ?? { try CLIImporter.read(url: $0) },
        preview: { _ in
          recorder.calls.append("preview")
          return preview
        },
        backup: {
          recorder.calls.append("backup")
          recorder.phaseAtBackup = recorder.flow?.phase
          return backup
        },
        apply: { _ in
          recorder.calls.append("apply")
          return preview
        }))
  }

  @Test func successBacksUpFirstThenImports() async throws {
    let preview = try Self.fixturePreview()
    let recorder = Recorder()
    let flow = makeFlow(recorder: recorder, preview: preview)
    #expect(flow.phase == .start)
    await flow.fileChosen(.success(Self.fixtureURL))
    #expect(flow.phase == .preview(preview))
    #expect(!CLIImportModel.hasNothingNew(preview))
    await flow.startImport()
    #expect(recorder.calls == ["preview", "backup", "apply"])
    #expect(flow.phase == .done(preview))
  }

  /// "Importing…" is on screen before the synchronous backup and import run (K3).
  @Test func importingShowsBeforeTheBackupRuns() async throws {
    let preview = try Self.fixturePreview()
    let recorder = Recorder()
    let flow = makeFlow(recorder: recorder, preview: preview)
    recorder.flow = flow
    await flow.read(Self.fixtureURL)
    await flow.startImport()
    #expect(recorder.phaseAtBackup == .importing)
    #expect(flow.phase == .done(preview))
  }

  /// A backup that was written but could not rotate older copies away is still a backup:
  /// the import goes ahead (K5; BackupService keeps the note in `lastError`).
  @Test func aWrittenBackupWithARotationNoteStillImports() async throws {
    let preview = try Self.fixturePreview()
    let recorder = Recorder()
    let flow = makeFlow(
      recorder: recorder, preview: preview,
      backup: .written(fileName: "MuscleTrack-2026-12-06.json"))
    await flow.read(Self.fixtureURL)
    await flow.startImport()
    #expect(recorder.calls == ["preview", "backup", "apply"])
    #expect(flow.phase == .done(preview))
  }

  /// Targets are shown to adults only, and never while the age is unknown (06, S2).
  @Test func targetsShowOnlyToAdults() throws {
    let today = DayKey(year: 2026, month: 12, day: 6)
    #expect(!CLIImportModel.showsTargets(profile: nil, today: today))
    let unknown = Profile()
    unknown.birthYear = 0
    #expect(!CLIImportModel.showsTargets(profile: unknown, today: today))
    let minor = Profile()
    minor.birthYear = 2012
    #expect(!CLIImportModel.showsTargets(profile: minor, today: today))
    let adult = Profile()
    adult.birthYear = 1990
    #expect(CLIImportModel.showsTargets(profile: adult, today: today))

    // Hidden targets do not make an otherwise empty file look new.
    var targetsOnly = Self.nothingNew(try Self.fixturePreview())
    targetsOnly.targets = .prototypeDefaults
    #expect(!CLIImportModel.hasNothingNew(targetsOnly, countingTargets: true))
    #expect(CLIImportModel.hasNothingNew(targetsOnly, countingTargets: false))
  }

  @Test func noBackupFolderAsksAndCanContinue() async throws {
    let preview = try Self.fixturePreview()
    let recorder = Recorder()
    let flow = makeFlow(recorder: recorder, preview: preview, backup: .noFolder)
    await flow.read(Self.fixtureURL)
    await flow.startImport()
    #expect(flow.phase == .backupProblem(.noFolder, preview))
    #expect(!recorder.calls.contains("apply"))
    await flow.continueWithoutBackup()
    #expect(recorder.calls == ["preview", "backup", "apply"])
    guard case .done = flow.phase else {
      Issue.record("Expected done, got \(flow.phase)")
      return
    }
  }

  @Test(arguments: [
    (BackupOutcome.needsFolderAgain, CLIImportModel.BackupProblem.needsFolderAgain),
    (BackupOutcome.failed("disk"), CLIImportModel.BackupProblem.failed),
    (BackupOutcome.noFolder, CLIImportModel.BackupProblem.noFolder),
  ])
  func backupProblemsCanBeCancelled(
    outcome: BackupOutcome, problem: CLIImportModel.BackupProblem
  ) async throws {
    let preview = try Self.fixturePreview()
    let recorder = Recorder()
    let flow = makeFlow(recorder: recorder, preview: preview, backup: outcome)
    await flow.read(Self.fixtureURL)
    await flow.startImport()
    #expect(flow.phase == .backupProblem(problem, preview))
    flow.cancelImport()
    #expect(flow.phase == .preview(preview))
    #expect(!recorder.calls.contains("apply"))
    let message = CLIImportModel.message(for: problem)
    #expect(message.contains("without a backup"))
    #expect(FoodCopyRules.violations(message).isEmpty)
  }

  @Test func unreadableFileSaysSoKindly() async throws {
    let recorder = Recorder()
    let flow = makeFlow(
      recorder: recorder, preview: try Self.fixturePreview(),
      read: { _ in throw CLIImportError.unreadable })
    await flow.read(URL(fileURLWithPath: "/nonexistent/data.db"))
    #expect(flow.phase == .failed(CLIImportModel.message(for: CLIImportError.unreadable)))
    #expect(recorder.calls.isEmpty)
    await flow.startImport()  // nothing to import
    #expect(recorder.calls.isEmpty)
    flow.reset()
    #expect(flow.phase == .start)

    await flow.fileChosen(.failure(CocoaError(.fileReadNoPermission)))
    guard case .failed = flow.phase else {
      Issue.record("Expected failed, got \(flow.phase)")
      return
    }
  }

  @Test func readingANonDatabaseIsExplained() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "notes.txt")
    try Data("not a database".utf8).write(to: url)
    let flow = makeFlow(recorder: Recorder(), preview: try Self.fixturePreview())
    await flow.read(url)
    #expect(flow.phase == .failed(CLIImportModel.message(for: CLIImportError.notADatabase)))
  }

  @Test func errorCopyFollowsTheRules() {
    let errors: [any Error] = [
      CLIImportError.unreadable, CLIImportError.notADatabase,
      CLIImportError.missingTables(["foods"]), CLIImportError.unsupportedVersion(3),
      CocoaError(.fileReadUnknown),
    ]
    for error in errors {
      let text = CLIImportModel.message(for: error)
      #expect(!text.isEmpty)
      #expect(!text.contains("/"), "No paths in messages: \(text)")
      #expect(FoodCopyRules.violations(text).isEmpty, "\(text)")
    }
  }

  @Test func nothingNewIsRecognised() throws {
    let preview = try Self.fixturePreview()
    let none = Self.nothingNew(preview)
    #expect(CLIImportModel.hasNothingNew(none))
    var targetsOnly = none
    targetsOnly.targets = .prototypeDefaults
    #expect(!CLIImportModel.hasNothingNew(targetsOnly))
    var oneWeighIn = none
    oneWeighIn.newWeighIns = 1
    #expect(!CLIImportModel.hasNothingNew(oneWeighIn))
  }

  /// The real operations against an in-memory store: importing the same file twice shows
  /// nothing new the second time and writes nothing.
  @Test func importingTwiceShowsNothingNew() async throws {
    let model = try AppModel(
      launch: LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"]))
    let operations = CLIImportModel.Operations.live(model: model)

    let first = CLIImportModel(operations: operations)
    await first.read(Self.fixtureURL)
    guard case .preview(let preview) = first.phase else {
      Issue.record("Expected a preview, got \(first.phase)")
      return
    }
    #expect(!CLIImportModel.hasNothingNew(preview))
    let revision = model.storeRevision
    await first.startImport()
    // The test store has no backup folder: the flow asks, and the person continues.
    #expect(first.phase == .backupProblem(.noFolder, preview))
    await first.continueWithoutBackup()
    guard case .done(let written) = first.phase else {
      Issue.record("Expected done, got \(first.phase)")
      return
    }
    #expect(written.newLogEntries == preview.newLogEntries)
    #expect(model.storeRevision > revision)

    let second = CLIImportModel(operations: operations)
    await second.read(Self.fixtureURL)
    guard case .preview(let again) = second.phase else {
      Issue.record("Expected a preview, got \(second.phase)")
      return
    }
    #expect(CLIImportModel.hasNothingNew(again))
    let entries = try model.context.fetchCount(FetchDescriptor<LogEntry>())
    await second.startImport()
    await second.continueWithoutBackup()
    guard case .done(let none) = second.phase else {
      Issue.record("Expected done, got \(second.phase)")
      return
    }
    #expect(CLIImportModel.hasNothingNew(none))
    #expect(try model.context.fetchCount(FetchDescriptor<LogEntry>()) == entries)
  }
}

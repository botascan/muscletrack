import CoreTransferable
import Foundation
import GainCore
import GainData
import SwiftData
import UniformTypeIdentifiers

/// The three export files (F12): everything as versioned JSON, the food log and the weigh-ins
/// as CSV.
nonisolated enum ExportKind: String, CaseIterable, Sendable {
  case json, logCSV, weightsCSV

  /// `MuscleTrack-export-2026-12-06.json`, `…-log.csv`, `…-weights.csv`.
  func fileName(on day: DayKey) -> String {
    let base = "MuscleTrack-export-\(day.rawValue)"
    switch self {
    case .json: return base + ".json"
    case .logCSV: return base + "-log.csv"
    case .weightsCSV: return base + "-weights.csv"
    }
  }

  var contentType: UTType {
    self == .json ? .json : .commaSeparatedText
  }
}

/// All three exports, built in memory. The export screen does not build them up front: each
/// file is built from the store when the person shares it (`ExportShare`).
struct ExportBundle: Equatable {
  var day: DayKey
  var json: Data
  var logCSV: Data
  var weightsCSV: Data

  /// Builds every export from the store.
  static func make(context: ModelContext, exportedAt: Date, day: DayKey) throws -> ExportBundle {
    ExportBundle(
      day: day,
      json: try data(.json, context: context, exportedAt: exportedAt),
      logCSV: try data(.logCSV, context: context, exportedAt: exportedAt),
      weightsCSV: try data(.weightsCSV, context: context, exportedAt: exportedAt))
  }

  /// Builds one export from the store.
  static func data(_ kind: ExportKind, context: ModelContext, exportedAt: Date) throws -> Data {
    switch kind {
    case .json:
      try Exporter.json(Exporter.document(context, exportedAt: exportedAt))
    case .logCSV:
      Data(try Exporter.logEntriesCSV(context).utf8)
    case .weightsCSV:
      Data(try Exporter.weighInsCSV(context).utf8)
    }
  }

  func file(_ kind: ExportKind) -> ExportFile {
    let data: Data =
      switch kind {
      case .json: json
      case .logCSV: logCSV
      case .weightsCSV: weightsCSV
      }
    return ExportFile(kind: kind, fileName: kind.fileName(on: day), data: data)
  }
}

/// One built export, written as a real file with the right name when it is shared.
nonisolated struct ExportFile: Sendable, Equatable {
  let kind: ExportKind
  let fileName: String
  let data: Data

  /// Where shared exports are written: a folder of their own in the temporary directory,
  /// emptied each time the export screen opens.
  static var folder: URL {
    FileManager.default.temporaryDirectory.appending(
      path: "MuscleTrack-exports", directoryHint: .isDirectory)
  }

  /// Writes the file into `folder` (replacing one with the same name) and returns its URL.
  func write(in folder: URL = ExportFile.folder) throws -> URL {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: fileName, directoryHint: .notDirectory)
    try data.write(to: url, options: [.atomic, .completeFileProtection])
    return url
  }

  /// Removes earlier shared exports. Errors are ignored: the folder may not exist.
  static func removeOldFiles(in folder: URL = ExportFile.folder) {
    try? FileManager.default.removeItem(at: folder)
  }

}

/// One export as `ShareLink` offers it: a file with the right name and type whose contents are
/// built from the store only when the share sheet asks for them, never while the export screen
/// is just open, so store changes do not rebuild the JSON and both CSVs (K3).
nonisolated struct ExportShare: Transferable, Sendable {
  let kind: ExportKind
  let fileName: String
  /// Builds the file's contents from the store.
  let build: @MainActor @Sendable () throws -> Data

  /// Builds the contents and returns them as a file value.
  func file() async throws -> ExportFile {
    ExportFile(kind: kind, fileName: fileName, data: try await build())
  }

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .json) { share in
      SentTransferredFile(try await share.file().write())
    }
    .exportingCondition { $0.kind == .json }
    FileRepresentation(exportedContentType: .commaSeparatedText) { share in
      SentTransferredFile(try await share.file().write())
    }
    .exportingCondition { $0.kind != .json }
  }
}

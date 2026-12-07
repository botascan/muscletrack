import Foundation
import GainData
import SwiftData

/// Why "Delete all data" stopped, so Settings can say what happened.
enum SettingsDataEraseError: Error, Equatable {
  /// The first save failed and was rolled back: every record is still there.
  case nothingRemoved
  /// The first save removed records, then a later step failed: some data is gone. Trying
  /// again removes the rest.
  case partlyRemoved
}

/// "Delete all data" (06 Privacy): removes every record of every model in the store and the
/// shared export files in the app's temporary folder, then seeds the food library again so the
/// app is usable when onboarding starts over. Backup files in the folder the person chose are
/// files they own and are never touched.
enum SettingsDataEraser {
  /// - Parameters:
  ///   - exportFolder: Where shared exports are written (`ExportFile.folder`).
  ///   - sweep: The batch delete after the first save. Tests inject a failure.
  ///   - reseed: Seeds the food library again. A failure here is not an erase failure: the
  ///     data is gone, and onboarding adds missing seed foods with the starter meals.
  @MainActor
  static func eraseEverything(
    _ context: ModelContext, exportFolder: URL = ExportFile.folder,
    sweep: @MainActor (ModelContext) throws -> Void = sweepAll,
    reseed: @MainActor (ModelContext) throws -> Void = { try Seeder.seedIfEmpty($0) }
  ) throws {
    do {
      for type in SchemaV1.models {
        try erase(type, in: context)
      }
      try context.save()
    } catch {
      context.rollback()
      throw SettingsDataEraseError.nothingRemoved
    }
    // From here on records are gone, so exported copies go too, whatever happens next.
    ExportFile.removeOldFiles(in: exportFolder)
    do {
      // Anything the per-record pass could not see (written by another process meanwhile).
      try sweep(context)
    } catch {
      context.rollback()
      CrossProcessSignal.post()
      throw SettingsDataEraseError.partlyRemoved
    }
    do {
      try reseed(context)
    } catch {
      context.rollback()
    }
    CrossProcessSignal.post()
  }

  /// Deletes every `T` record by record. A batch delete alone does not reach the views'
  /// `@Query` results, so the onboarding gate would keep showing the deleted profile.
  @MainActor
  private static func erase<T: PersistentModel>(_ type: T.Type, in context: ModelContext) throws {
    for record in try context.fetch(FetchDescriptor<T>()) where !record.isDeleted {
      context.delete(record)
    }
  }

  /// A batch delete of whatever is still stored after the per-record pass, for every model.
  @MainActor
  static func sweepAll(_ context: ModelContext) throws {
    for type in SchemaV1.models {
      try sweep(type, in: context)
    }
  }

  @MainActor
  private static func sweep<T: PersistentModel>(_ type: T.Type, in context: ModelContext) throws {
    guard try context.fetchCount(FetchDescriptor<T>()) > 0 else { return }
    try context.delete(model: T.self)
    try context.save()
  }
}

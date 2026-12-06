import Foundation
import SwiftData

/// The one place GainData saves a context: save in one transaction, roll back on failure and
/// rethrow, then tell other processes (widgets, intents) that the store changed.
enum DataWrite {
  @MainActor
  static func save(_ context: ModelContext) throws {
    do {
      try context.save()
    } catch {
      context.rollback()
      throw error
    }
    CrossProcessSignal.post()
  }

  /// Runs `body` (which mutates `context`) and saves. Any error thrown by `body` or by the
  /// save rolls back every unsaved change and is rethrown.
  @MainActor
  static func perform<T>(_ context: ModelContext, _ body: () throws -> T) throws -> T {
    let result: T
    do {
      result = try body()
    } catch {
      context.rollback()
      throw error
    }
    try save(context)
    return result
  }
}

import Foundation
import SwiftData

/// The single profile. Duplicates (two processes, a sync merge) resolve to the oldest.
@MainActor
public struct ProfileRepository {
  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  /// The oldest profile, if any.
  public func current() -> Profile? {
    var descriptor = FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.createdAt)])
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  /// The profile, created if missing. If there are several, keeps the oldest and deletes the
  /// rest.
  @discardableResult
  public func ensure() throws -> Profile {
    let all = try context.fetch(FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.createdAt)]))
    if let oldest = all.first {
      guard all.count > 1 else { return oldest }
      try DataWrite.perform(context) {
        for duplicate in all.dropFirst() { context.delete(duplicate) }
      }
      return oldest
    }
    let profile = Profile()
    try DataWrite.perform(context) { context.insert(profile) }
    return profile
  }
}

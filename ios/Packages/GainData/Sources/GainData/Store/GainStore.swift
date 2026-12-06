import Foundation
import SwiftData

/// Opens the one SwiftData store shared by the app and its extensions (04-architecture.md).
public enum GainStore {
  public enum Location: Sendable {
    /// For tests and previews.
    case inMemory
    /// A specific file, for tests that need a real on-disk store.
    case file(URL)
    /// The App Group container, falling back to Application Support if the group is
    /// unavailable (for example an unsigned build). See DECISIONS.md.
    case appGroup(String)
  }

  /// The store file name inside its directory.
  public static let storeFileName = "MuscleTrack.store"

  /// Every process opens the store through this function.
  ///
  /// - Parameter cloudKit: the `ICLOUD_SYNC` switch. Off by default; free accounts have no
  ///   iCloud entitlement, so `true` is only for a future paid build.
  public static func makeContainer(_ location: Location, cloudKit: Bool = false) throws
    -> ModelContainer
  {
    let schema = Schema(versionedSchema: SchemaV1.self)
    let database: ModelConfiguration.CloudKitDatabase = cloudKit ? .automatic : .none
    let configuration: ModelConfiguration
    switch location {
    case .inMemory:
      configuration = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    case .file(let url):
      configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: database)
    case .appGroup(let groupID):
      configuration = ModelConfiguration(
        schema: schema, url: try storeURL(appGroup: groupID), cloudKitDatabase: database)
    }
    return try ModelContainer(
      for: schema, migrationPlan: GainMigrationPlan.self, configurations: [configuration])
  }

  /// Why the store cannot be opened where it was before.
  public enum LocationError: Error, Equatable, Sendable {
    /// The App Group held the store on an earlier launch but is unavailable now (for example
    /// a build signed differently). Opening the fallback would show an empty app.
    case appGroupUnavailable
  }

  /// `UserDefaults` key recording where this app's store lives.
  static let locationKey = "GainStore.location"

  /// The store URL in the App Group container, or Application Support when the group
  /// container is unavailable and was never used (D2 in DECISIONS.md).
  public static func storeURL(appGroup groupID: String) throws -> URL {
    let fm = FileManager.default
    let group =
      groupID.isEmpty
      ? nil
      : fm.containerURL(forSecurityApplicationGroupIdentifier: groupID)?.appending(
        path: "Library/Application Support", directoryHint: .isDirectory)
    let support = try fm.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let directory = try storeDirectory(group: group, applicationSupport: support, .standard)
    return directory.appending(path: storeFileName)
  }

  /// Chooses the store's directory and remembers it.
  ///
  /// - With the group: uses it. A store left in Application Support by an earlier fallback is
  ///   moved into the group first, unless the group already has one.
  /// - Without the group: uses Application Support, unless the group held the store before,
  ///   which throws `LocationError.appGroupUnavailable` instead of opening an empty store.
  static func storeDirectory(
    group: URL?, applicationSupport support: URL, _ defaults: UserDefaults
  ) throws -> URL {
    let fm = FileManager.default
    guard let group else {
      if defaults.string(forKey: locationKey) == "appGroup" {
        throw LocationError.appGroupUnavailable
      }
      try fm.createDirectory(at: support, withIntermediateDirectories: true)
      defaults.set("applicationSupport", forKey: locationKey)
      return support
    }
    try fm.createDirectory(at: group, withIntermediateDirectories: true)
    let groupStore = group.appending(path: storeFileName).path(percentEncoded: false)
    let oldStore = support.appending(path: storeFileName).path(percentEncoded: false)
    if !fm.fileExists(atPath: groupStore), fm.fileExists(atPath: oldStore) {
      for suffix in ["", "-wal", "-shm"] {
        let source = support.appending(path: storeFileName + suffix)
        guard fm.fileExists(atPath: source.path(percentEncoded: false)) else { continue }
        try fm.moveItem(at: source, to: group.appending(path: storeFileName + suffix))
      }
    }
    defaults.set("appGroup", forKey: locationKey)
    return group
  }
}

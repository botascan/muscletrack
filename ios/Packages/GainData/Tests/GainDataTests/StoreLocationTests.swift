import Foundation
import Testing

@testable import GainData

/// D2: the App Group store and the Application Support fallback never silently swap.
@Suite("Store location")
struct StoreLocationTests {
  let root: URL
  let group: URL
  let support: URL
  let defaults: UserDefaults
  let suite = "StoreLocationTests-\(UUID().uuidString)"

  init() throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "StoreLocation-\(UUID().uuidString)", directoryHint: .isDirectory)
    group = root.appending(path: "group", directoryHint: .isDirectory)
    support = root.appending(path: "support", directoryHint: .isDirectory)
    for url in [group, support] {
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    defaults = try #require(UserDefaults(suiteName: suite))
  }

  func cleanUp() {
    try? FileManager.default.removeItem(at: root)
    defaults.removePersistentDomain(forName: suite)
  }

  func write(_ name: String, in directory: URL, _ text: String = "data") throws {
    try Data(text.utf8).write(to: directory.appending(path: name))
  }

  func exists(_ name: String, in directory: URL) -> Bool {
    FileManager.default.fileExists(
      atPath: directory.appending(path: name).path(percentEncoded: false))
  }

  @Test func usesTheGroupWhenAvailable() throws {
    defer { cleanUp() }
    let url = try GainStore.storeDirectory(group: group, applicationSupport: support, defaults)
    #expect(url == group)
    #expect(defaults.string(forKey: GainStore.locationKey) == "appGroup")
  }

  @Test func fallsBackWhenTheGroupWasNeverUsed() throws {
    defer { cleanUp() }
    let url = try GainStore.storeDirectory(group: nil, applicationSupport: support, defaults)
    #expect(url == support)
  }

  @Test func refusesTheFallbackOnceTheGroupWasUsed() throws {
    defer { cleanUp() }
    _ = try GainStore.storeDirectory(group: group, applicationSupport: support, defaults)
    #expect(throws: GainStore.LocationError.appGroupUnavailable) {
      try GainStore.storeDirectory(group: nil, applicationSupport: support, defaults)
    }
  }

  @Test func movesAFallbackStoreIntoTheGroup() throws {
    defer { cleanUp() }
    for suffix in ["", "-wal", "-shm"] {
      try write(GainStore.storeFileName + suffix, in: support, "old\(suffix)")
    }
    let url = try GainStore.storeDirectory(group: group, applicationSupport: support, defaults)
    #expect(url == group)
    for suffix in ["", "-wal", "-shm"] {
      #expect(exists(GainStore.storeFileName + suffix, in: group))
      #expect(!exists(GainStore.storeFileName + suffix, in: support))
    }
    let moved = try String(
      contentsOf: group.appending(path: GainStore.storeFileName), encoding: .utf8)
    #expect(moved == "old")
  }

  @Test func neverOverwritesAGroupStore() throws {
    defer { cleanUp() }
    try write(GainStore.storeFileName, in: support, "fallback")
    try write(GainStore.storeFileName, in: group, "group")
    _ = try GainStore.storeDirectory(group: group, applicationSupport: support, defaults)
    let kept = try String(
      contentsOf: group.appending(path: GainStore.storeFileName), encoding: .utf8)
    #expect(kept == "group")
    #expect(exists(GainStore.storeFileName, in: support))
  }
}

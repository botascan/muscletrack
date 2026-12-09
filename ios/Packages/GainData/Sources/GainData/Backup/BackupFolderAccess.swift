import Foundation

/// Access to the backup folder the user picked once in Files. Injected so tests can use a
/// temporary directory.
public protocol BackupFolderAccess: Sendable {
  /// A bookmark that finds the folder again after relaunch.
  func bookmark(for url: URL) throws -> Data
  /// The folder for a stored bookmark. `isStale` means the bookmark should be recreated.
  func resolve(_ bookmark: Data) throws -> (url: URL, isStale: Bool)
  /// Runs `body` while the folder is accessible.
  func withAccess<T>(to url: URL, _ body: (URL) throws -> T) throws -> T
}

/// Security-scoped bookmarks for a folder chosen with the document picker. Needs no iCloud
/// entitlement: the user may pick a folder in iCloud Drive.
public struct SecurityScopedFolderAccess: BackupFolderAccess {
  public init() {}

  public func bookmark(for url: URL) throws -> Data {
    // A document-picker URL must be accessed while its bookmark is created.
    try withAccess(to: url) { scoped in
      try scoped.bookmarkData(
        options: Self.creationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
    }
  }

  public func resolve(_ bookmark: Data) throws -> (url: URL, isStale: Bool) {
    var isStale = false
    let url = try URL(
      resolvingBookmarkData: bookmark, options: Self.resolutionOptions, relativeTo: nil,
      bookmarkDataIsStale: &isStale)
    return (url, isStale)
  }

  public func withAccess<T>(to url: URL, _ body: (URL) throws -> T) throws -> T {
    let started = url.startAccessingSecurityScopedResource()
    defer { if started { url.stopAccessingSecurityScopedResource() } }
    return try body(url)
  }

  #if os(macOS)
    private static let creationOptions: URL.BookmarkCreationOptions = [.withSecurityScope]
    private static let resolutionOptions: URL.BookmarkResolutionOptions = [.withSecurityScope]
  #else
    // iOS and watchOS: document-picker URLs carry their security scope in a minimal bookmark.
    private static let creationOptions: URL.BookmarkCreationOptions = [.minimalBookmark]
    private static let resolutionOptions: URL.BookmarkResolutionOptions = []
  #endif
}

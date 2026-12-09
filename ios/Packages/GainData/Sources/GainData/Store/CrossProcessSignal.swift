import CoreFoundation
import Foundation
import Synchronization

/// Cross-process "the store changed" signal, for writes made by the widget extension or an
/// intent while the app is running (04 "Several processes, one store").
///
/// A Darwin notification carries no payload, so observers re-read the store (SwiftData
/// history) when it arrives. A process also receives its own posts.
public enum CrossProcessSignal {
  /// The Darwin notification name. Bundle-agnostic, so the app and its extensions agree on it
  /// whatever `BUNDLE_PREFIX` is.
  public static let name: String = "muscletrack.storeDidChange"

  /// Tells every process that observes the signal that the store changed.
  public static func post() {
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil,
      nil, true)
  }

  /// Calls `handler` on the main actor whenever the signal is posted, until the returned token
  /// is released.
  @MainActor
  public static func observe(_ handler: @escaping @MainActor () -> Void) -> AnyObject {
    let id = registry.withLock { state in
      state.nextID += 1
      state.handlers[state.nextID] = handler
      return state.nextID
    }
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), UnsafeRawPointer(bitPattern: id), callback,
      name as CFString, nil, .deliverImmediately)
    return Observation(id: id)
  }

  // MARK: Private

  /// Handlers by observer ID. The CF observer pointer is the ID, never an object pointer, so a
  /// callback racing with a released token finds no handler instead of a freed object.
  private struct Registry {
    var nextID = 0
    var handlers: [Int: @MainActor @Sendable () -> Void] = [:]
  }

  private static let registry = Mutex(Registry())

  private static let callback: CFNotificationCallback = { _, observer, _, _, _ in
    guard let observer else { return }
    let id = Int(bitPattern: observer)
    guard let handler = CrossProcessSignal.registry.withLock({ $0.handlers[id] }) else { return }
    Task { @MainActor in handler() }
  }

  fileprivate static func removeObserver(id: Int) {
    CFNotificationCenterRemoveObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), UnsafeRawPointer(bitPattern: id),
      CFNotificationName(name as CFString), nil)
    _ = registry.withLock { $0.handlers.removeValue(forKey: id) }
  }
}

/// The token returned by `CrossProcessSignal.observe`. Releasing it stops observation.
private final class Observation: Sendable {
  let id: Int

  init(id: Int) {
    self.id = id
  }

  deinit {
    CrossProcessSignal.removeObserver(id: id)
  }
}

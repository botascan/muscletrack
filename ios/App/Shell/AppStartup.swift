import Foundation
import Observation
import UIKit
import os

/// Opens the store at launch and keeps either a ready `AppModel` or the failure.
///
/// A store that cannot be opened shows `StoreErrorView` with "Try again"; the app never
/// crashes and never falls back to an empty store that could hide the person's data.
@Observable
@MainActor
final class AppStartup {
  enum State {
    case ready(AppModel)
    case failed
  }

  let launch: LaunchOptions
  private(set) var state: State
  /// The last opening error, for the debug build's error screen only.
  private(set) var lastErrorDescription: String?

  init(launch: LaunchOptions = .current) {
    self.launch = launch
    if launch.uiTesting {
      UIView.setAnimationsEnabled(false)
    }
    let result = Self.open(launch)
    state = result.state
    lastErrorDescription = result.error
  }

  /// Tries to open the store again.
  func retry() {
    let result = Self.open(launch)
    state = result.state
    lastErrorDescription = result.error
  }

  private static func open(_ launch: LaunchOptions) -> (state: State, error: String?) {
    do {
      return (.ready(try AppModel(launch: launch)), nil)
    } catch {
      logger.error(
        "Opening the store did not succeed: \(String(describing: error), privacy: .private)")
      return (.failed, String(describing: error))
    }
  }

  private static let logger = Logger(subsystem: "MuscleTrack", category: "AppStartup")
}

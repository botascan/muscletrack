import Foundation
import GainCore

/// Launch arguments handled by the shell (CONTRACT.md, App).
///
/// - `-ui-testing`: in-memory store, no animations.
/// - `-skip-onboarding`: an adult profile with onboarding done and the prototype targets.
/// - `-persona <raw>` (DEBUG): a synthetic history to load. Parsed here; loading is wired by
///   the lead once `SyntheticHistory` exists.
/// - `-today <yyyy-MM-dd>` (DEBUG): a fixed clock at 12:00 local time on that day.
/// - `-toast-seconds <n>` (DEBUG): how long Undo toasts stay, so a UI test on a slow simulator
///   can reach Undo.
/// - `-tab <today|progress|coach|food>` (DEBUG): the tab selected at launch.
/// - `-sheet <log|settings>` (DEBUG): a shell sheet open at launch. Both exist so screenshots
///   of every main screen can be taken without driving the UI.
///
/// Unit tests hosted in the app also get an in-memory store, so a test run never touches the
/// simulator's real store.
nonisolated struct LaunchOptions: Equatable, Sendable {
  var uiTesting = false
  var skipOnboarding = false
  /// True when the process is the host app of a unit-test bundle.
  var hostingUnitTests = false
  #if DEBUG
    var persona: String?
    var today: DayKey?
    var toastSeconds: Int?
    var tab: String?
    var sheet: String?
  #endif

  /// Whether the store should live in memory only.
  var usesInMemoryStore: Bool { uiTesting || hostingUnitTests }

  /// How long an Undo toast stays: 5 seconds, unless a debug launch argument says otherwise.
  var toastDuration: Duration {
    #if DEBUG
      if let toastSeconds { return .seconds(toastSeconds) }
    #endif
    return .seconds(5)
  }

  init(arguments: [String], environment: [String: String] = [:]) {
    var index = arguments.startIndex
    while index < arguments.endIndex {
      let argument = arguments[index]
      let next = arguments.index(after: index)
      let value = next < arguments.endIndex ? Self.value(arguments[next]) : nil
      switch argument {
      // Test switches exist only in debug builds (S9): a Release build ignores them, so they
      // can never write a made-up profile into someone's real store.
      case "-ui-testing":
        #if DEBUG
          uiTesting = true
        #endif
      case "-skip-onboarding":
        #if DEBUG
          skipOnboarding = true
        #endif
      case "-persona":
        #if DEBUG
          persona = value
        #endif
        if value != nil { index = next }
      case "-today":
        #if DEBUG
          today = value.flatMap(DayKey.init)
        #endif
        if value != nil { index = next }
      case "-toast-seconds":
        #if DEBUG
          toastSeconds = value.flatMap { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
        #endif
        if value != nil { index = next }
      case "-tab", "-sheet":
        #if DEBUG
          if argument == "-tab" { tab = value } else { sheet = value }
        #endif
        if value != nil { index = next }
      default:
        break
      }
      index = arguments.index(after: index)
    }
    hostingUnitTests = environment["XCTestConfigurationFilePath"] != nil
  }

  /// The options of the running process.
  static var current: LaunchOptions {
    let process = ProcessInfo.processInfo
    return LaunchOptions(arguments: process.arguments, environment: process.environment)
  }

  /// An argument's value: the next element, unless it is missing or another flag.
  private static func value(_ candidate: String) -> String? {
    candidate.isEmpty || candidate.hasPrefix("-") ? nil : candidate
  }
}

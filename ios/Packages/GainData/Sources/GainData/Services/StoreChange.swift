import Foundation
import GainCore

/// What a write changed, so the app can refresh only what it shows (Today, widgets, Live
/// Activity, watch snapshot, notifications).
public enum StoreChange: Sendable, Hashable {
  case foodLog(DayKey)
  case weighIn(DayKey)
  case dayStatus(DayKey)
  case dayTags(DayKey)
  case targets
  case library
  case profile
  case bulk
}

/// Receives in-process change notifications from `LogService`. The app's model implements it
/// to reload widget timelines, update a Live Activity, push a watch snapshot and reschedule
/// notifications (04 "Several processes, one store").
@MainActor
public protocol StoreChangeSink: AnyObject {
  func storeDidChange(_ change: StoreChange)
}

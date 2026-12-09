import Foundation

/// The source of "now". Injected everywhere so logic stays deterministic and testable.
public protocol GainClock: Sendable {
  func now() -> Date
}

public struct SystemClock: GainClock {
  public init() {}
  public func now() -> Date { Date() }
}

public struct FixedClock: GainClock {
  public let date: Date
  public init(_ date: Date) { self.date = date }
  public func now() -> Date { date }
}

/// Shifts another clock. Used by the debug menu to move time.
public struct OffsetClock: GainClock {
  public let base: any GainClock
  public let offset: TimeInterval
  public init(base: any GainClock, offset: TimeInterval) {
    self.base = base
    self.offset = offset
  }
  public func now() -> Date { base.now().addingTimeInterval(offset) }
}

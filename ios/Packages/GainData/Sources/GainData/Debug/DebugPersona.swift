#if DEBUG
  import Foundation

  /// Synthetic users for the debug menu and simulation tests (04 "Debug tools"). Phase 3 adds
  /// the coach fixtures S1...S12.
  public enum DebugPersona: String, CaseIterable, Sendable {
    /// Onboarded today: profile, targets, seed foods and starter meals, no history.
    case freshStart
    /// All five seed meals every day for 28 days (about 2546 kcal), days marked complete;
    /// weight +0.10 kg a week with ±0.3 kg noise.
    case seedMealsFourWeeks
    /// 8 weeks at about 3250 kcal; weight +0.35 kg a week.
    case steadyGainer
    /// 6 weeks with 2 or 3 logged days a week and irregular weigh-ins.
    case sparseLogger
    /// 6 weeks on target (about 3200 kcal) with ±1.0 kg daily scale noise.
    case noisyScale
    /// 4 weeks with 3 sick days and 2 travelling days.
    case taggedWeeks

    /// Days of history before today.
    public var historyDays: Int {
      switch self {
      case .freshStart: 0
      case .seedMealsFourWeeks, .taggedWeeks: 28
      case .steadyGainer: 56
      case .sparseLogger, .noisyScale: 42
      }
    }
  }
#endif

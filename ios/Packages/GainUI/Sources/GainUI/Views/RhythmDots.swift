import SwiftUI

/// How one day of the week shows in ``RhythmDots`` (02 §9).
public enum RhythmDotState: String, Sendable, Hashable, CaseIterable {
  /// The day's log is complete: a filled dot.
  case counted
  /// A sick or travelling day: neither counts nor counts against. A short dash.
  case neutral
  /// A past or current day that does not count (yet): an empty ring.
  case open
  /// A day still to come: a faint dashed ring.
  case future
}

/// The weekly rhythm: one mark per day and "3 of 5 days this week" (02 §9, 03 Today).
///
/// Every state has its own shape, so colour is never the only signal. There is no streak
/// counter and nothing is red.
public struct RhythmDots: View {
  private let days: [RhythmDotState]
  private let goal: Int

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .subheadline) private var dotSize: CGFloat = 12
  @ScaledMetric(relativeTo: .subheadline) private var dotSpacing: CGFloat = 8

  /// - Parameters:
  ///   - days: the week's days in order, usually seven.
  ///   - goal: the rhythm goal in days (3...7), as adjusted for neutral days by the caller.
  public init(days: [RhythmDotState], goal: Int) {
    self.days = days
    self.goal = goal
  }

  var countedDays: Int { days.count(where: { $0 == .counted }) }
  var neutralDays: Int { days.count(where: { $0 == .neutral }) }

  public var body: some View {
    let stacked = dynamicTypeSize.isAccessibilitySize
    let layout =
      stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 12))

    layout {
      HStack(spacing: dotSpacing) {
        ForEach(Array(days.enumerated()), id: \.offset) { _, state in
          RhythmDot(state: state, size: dotSize)
        }
      }
      Text(summary)
        .font(.subheadline)
        .foregroundStyle(GainColor.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      String(
        localized: "Weekly rhythm", bundle: .module,
        comment: "VoiceOver label of the week's rhythm dots.")
    )
    .accessibilityValue(accessibilityValue)
  }

  /// "3 of 5 days this week". Past the goal, the count still reads naturally.
  var summary: String {
    let counted = countedDays
    if counted > goal {
      return String(
        localized: "\(counted) days this week, goal \(goal)", bundle: .module,
        comment:
          "Weekly rhythm when the counted days exceed the goal, like 6 days this week, goal 5.")
    }
    return String(
      localized: "\(counted) of \(goal) days this week", bundle: .module,
      comment: "Weekly rhythm: complete days against the goal, like 3 of 5 days this week.")
  }

  private var accessibilityValue: String {
    let neutral = neutralDays
    guard neutral > 0 else { return summary }
    return String(
      localized: "\(summary). Neutral days: \(neutral)", bundle: .module,
      comment: "VoiceOver: the rhythm summary, then the number of sick or travelling days.")
  }
}

/// One day's mark. Each state has a distinct shape as well as a distinct colour.
private struct RhythmDot: View {
  let state: RhythmDotState
  let size: CGFloat

  var body: some View {
    ZStack {
      switch state {
      case .counted:
        Circle().fill(GainColor.accentFuel)
      case .neutral:
        Capsule()
          .fill(.secondary)
          .frame(height: max(2, size * 0.25))
      case .open:
        Circle().strokeBorder(.secondary, lineWidth: max(1.5, size * 0.125))
      case .future:
        Circle().strokeBorder(
          .tertiary,
          style: StrokeStyle(lineWidth: max(1, size * 0.1), dash: [max(1.5, size * 0.15)]))
      }
    }
    .frame(width: size, height: size)
  }
}

#Preview("Rhythm, light") {
  RhythmSamples()
}

#Preview("Rhythm, dark") {
  RhythmSamples()
    .preferredColorScheme(.dark)
}

private struct RhythmSamples: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      RhythmDots(days: [.counted, .counted, .counted, .open, .counted, .future, .future], goal: 5)
      RhythmDots(days: [.counted, .neutral, .counted, .open, .future, .future, .future], goal: 5)
      RhythmDots(
        days: [.counted, .counted, .counted, .counted, .counted, .counted, .open], goal: 5)
    }
    .padding()
  }
}

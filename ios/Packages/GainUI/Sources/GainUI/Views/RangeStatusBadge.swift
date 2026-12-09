import GainCore
import SwiftUI

/// Range status with a symbol and a text label, replacing the prototype's emoji (03 Colour).
///
/// In range shows a checkmark, almost in range a half circle, below and above an arrow down
/// or up. Colour is never the only signal, and nothing is red.
public struct RangeStatusBadge: View {
  private let status: RangeStatus

  public init(_ status: RangeStatus) {
    self.status = status
  }

  public var body: some View {
    Label {
      Text(status.gainTitle)
    } icon: {
      Image(systemName: status.gainSymbolName)
    }
    .labelStyle(.titleAndIcon)
    .font(.caption.weight(.medium))
    .foregroundStyle(GainColor.secondaryText)
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(status.gainTitle)
  }
}

extension RangeStatus {
  /// The SF Symbol for this status.
  public var gainSymbolName: String {
    switch self {
    case .inRange: "checkmark.circle"
    case .close: "circle.lefthalf.filled"
    case .below: "arrow.down.circle"
    case .above: "arrow.up.circle"
    }
  }

  /// The short text label for this status, also read by VoiceOver.
  public var gainTitle: String {
    switch self {
    case .inRange:
      String(
        localized: "In range", bundle: .module,
        comment: "Range status: the value is inside its target range.")
    case .close:
      String(
        localized: "Almost in range", bundle: .module,
        comment: "Range status: the value is just outside its target range, above or below.")
    case .below:
      String(
        localized: "Below range", bundle: .module,
        comment: "Range status: the value is under its target range.")
    case .above:
      String(
        localized: "Above range", bundle: .module,
        comment: "Range status: the value is over its target range.")
    }
  }
}

#Preview("Range status, light") {
  RangeStatusSamples()
}

#Preview("Range status, dark") {
  RangeStatusSamples()
    .preferredColorScheme(.dark)
}

private struct RangeStatusSamples: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      RangeStatusBadge(.inRange)
      RangeStatusBadge(.close)
      RangeStatusBadge(.below)
      RangeStatusBadge(.above)
    }
    .padding()
  }
}

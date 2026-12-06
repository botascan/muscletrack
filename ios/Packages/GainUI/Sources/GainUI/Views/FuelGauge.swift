import SwiftUI

/// The fuel progress bar: how much of the day's energy target has been eaten (03 Today).
///
/// The bar fills with `accentFuel` and stops at full; going past the target or the maximum is
/// stated neutrally by the caller, never painted red. In numbers-light mode
/// (`showsFigures: false`) the figures are hidden and VoiceOver reads a percentage instead of
/// calories.
public struct FuelGauge: View {
  private let eaten: Double
  private let target: Double
  private let showsFigures: Bool
  private let title: String?

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorSchemeContrast) private var contrast
  @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 12

  /// - Parameters:
  ///   - eaten: energy eaten today, in kcal.
  ///   - target: the day's energy target, in kcal.
  ///   - showsFigures: false in numbers-light mode.
  ///   - title: the VoiceOver label; defaults to "Fuel".
  public init(eaten: Double, target: Double, showsFigures: Bool = true, title: String? = nil) {
    self.eaten = eaten
    self.target = target
    self.showsFigures = showsFigures
    self.title = title
  }

  /// Eaten over target, clamped to 0...1. Zero when there is no usable target.
  var progress: Double {
    guard target > 0, target.isFinite, eaten.isFinite else { return 0 }
    return min(max(eaten / target, 0), 1)
  }

  public var body: some View {
    VStack(alignment: .trailing, spacing: 8) {
      bar
      if showsFigures {
        Text(GainFormat.ratio(eaten, of: target, unit: .kcal))
          .font(.gainNumber(.subheadline))
          .foregroundStyle(GainColor.secondaryText)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      title
        ?? String(
          localized: "Fuel", bundle: .module, comment: "VoiceOver label of the fuel progress bar.")
    )
    .accessibilityValue(accessibilityValue)
  }

  private var bar: some View {
    Capsule()
      .fill(.quaternary)
      .overlay(alignment: .leading) {
        GeometryReader { proxy in
          Capsule()
            .fill(GainColor.accentFuel)
            .frame(width: fillWidth(in: proxy.size.width))
        }
      }
      .overlay {
        if contrast == .increased {
          Capsule().strokeBorder(.secondary, lineWidth: 1)
        }
      }
      .frame(height: barHeight)
      .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: progress)
  }

  /// A started bar is never thinner than its own height, so the rounded end stays visible.
  private func fillWidth(in width: CGFloat) -> CGFloat {
    guard progress > 0 else { return 0 }
    return min(width, max(barHeight, width * progress))
  }

  private var accessibilityValue: String {
    if showsFigures {
      GainFormat.ratioSpoken(eaten, of: target, unit: .kcal)
    } else {
      GainFormat.percent(progress)
    }
  }
}

#Preview("Fuel gauge, light") {
  FuelGaugeSamples()
}

#Preview("Fuel gauge, dark") {
  FuelGaugeSamples()
    .preferredColorScheme(.dark)
}

private struct FuelGaugeSamples: View {
  var body: some View {
    VStack(spacing: 24) {
      FuelGauge(eaten: 0, target: 3200)
      FuelGauge(eaten: 1464, target: 3200)
      FuelGauge(eaten: 3550, target: 3200)
      FuelGauge(eaten: 1464, target: 3200, showsFigures: false)
    }
    .padding()
  }
}

import GainCore
import SwiftUI

/// One nutrient against its target: `▌ Protein   75 / 155 g   ↓ Below range` (03 Today).
///
/// The colour swatch only decorates; the label, the figures and the range status carry the
/// meaning. At accessibility text sizes the parts stack vertically instead of truncating.
public struct MacroLine: View {
  private let label: String
  private let eaten: Double
  private let target: Double
  private let unit: NutrientUnit
  private let status: RangeStatus?
  private let color: Color

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .subheadline) private var swatchHeight: CGFloat = 16

  /// - Parameters:
  ///   - label: the localized nutrient name, such as "Protein".
  ///   - eaten: the amount eaten, in `unit`.
  ///   - target: the target amount, in `unit`.
  ///   - unit: grams for macros, kcal for energy.
  ///   - status: the range status, or nil to hide the badge.
  ///   - color: the nutrient's token, such as `GainColor.macroProtein`.
  public init(
    _ label: String, eaten: Double, target: Double, unit: NutrientUnit = .grams,
    status: RangeStatus? = nil, color: Color
  ) {
    self.label = label
    self.eaten = eaten
    self.target = target
    self.unit = unit
    self.status = status
    self.color = color
  }

  public var body: some View {
    let stacked = dynamicTypeSize.isAccessibilitySize
    let layout =
      stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

    layout {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Capsule()
          .fill(color)
          .frame(width: 4, height: swatchHeight)
          .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
        Text(label)
          .font(.subheadline.weight(.medium))
      }
      if !stacked {
        Spacer(minLength: 8)
      }
      Text(GainFormat.ratio(eaten, of: target, unit: unit))
        .font(.gainNumber(.subheadline))
      if let status {
        RangeStatusBadge(status)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(accessibilityValue)
  }

  private var accessibilityValue: String {
    let amount = GainFormat.ratioSpoken(eaten, of: target, unit: unit)
    guard let status else { return amount }
    return String(
      localized: "\(amount), \(status.gainTitle)", bundle: .module,
      comment: "VoiceOver value of a nutrient line: amount against target, then its range status.")
  }
}

#Preview("Macro lines, light") {
  MacroLineSamples()
}

#Preview("Macro lines, dark") {
  MacroLineSamples()
    .preferredColorScheme(.dark)
}

private struct MacroLineSamples: View {
  var body: some View {
    VStack(spacing: 12) {
      MacroLine("Protein", eaten: 75, target: 155, status: .below, color: GainColor.macroProtein)
      MacroLine("Carbs", eaten: 144, target: 431, status: .below, color: GainColor.macroCarbs)
      MacroLine("Fat", eaten: 92, target: 95, status: .inRange, color: GainColor.macroFat)
      MacroLine(
        "Energy", eaten: 3150, target: 3200, unit: .kcal, status: .close,
        color: GainColor.accentFuel)
    }
    .padding()
  }
}

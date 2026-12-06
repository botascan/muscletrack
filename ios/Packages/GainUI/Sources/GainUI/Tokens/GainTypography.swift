import SwiftUI

extension Font {
  /// The font for large numbers (03-design.md, Type): SF Rounded, semibold, monospaced
  /// digits. Built from a text style, so it scales with Dynamic Type.
  ///
  /// ```swift
  /// Text(GainFormat.number(1736)).font(.gainNumber(.largeTitle))
  /// ```
  public static func gainNumber(_ style: Font.TextStyle = .body) -> Font {
    .system(style, design: .rounded, weight: .semibold).monospacedDigit()
  }
}

extension View {
  /// Applies `Font.gainNumber(_:)`.
  public func gainNumberFont(_ style: Font.TextStyle = .body) -> some View {
    font(.gainNumber(style))
  }
}

#Preview("Numbers, light") {
  GainNumberSamples()
}

#Preview("Numbers, dark") {
  GainNumberSamples()
    .preferredColorScheme(.dark)
}

private struct GainNumberSamples: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(GainFormat.number(1736)).gainNumberFont(.largeTitle)
      Text(GainFormat.kcal(1464)).gainNumberFont(.title2)
      Text(GainFormat.grams(75)).gainNumberFont(.body)
      Text(GainFormat.weight(kg: 70.25, unitSystem: .metric)).gainNumberFont(.subheadline)
    }
    .padding()
  }
}

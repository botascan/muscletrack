import SwiftUI

#if canImport(UIKit) && !os(watchOS)
  import UIKit
#endif

/// Colour tokens (03-design.md, Colour). Everything else uses semantic system colours.
///
/// Each token has light and dark values from the spec, plus higher-contrast variants used
/// when Increase Contrast is on: darker in light mode, lighter in dark mode. Contrast ratios
/// (WCAG 2.x relative luminance), base values from 03 and high-contrast values chosen here:
///
/// | Token | Light HC | on white | on #F2F2F7 | Dark HC | on #1C1C1E | on black | on #2C2C2E |
/// |---|---|---|---|---|---|---|---|
/// | accentFuel | #8F2F09 | 8.14 | 7.30 | #FFAA70 | 9.10 | 11.24 | 7.46 |
/// | macroProtein | #1E40AF | 8.72 | 7.82 | #A3BFFF | 9.28 | 11.45 | 7.60 |
/// | macroCarbs | #035A41 | 8.26 | 7.40 | #86F0C0 | 12.35 | 15.24 | 10.11 |
/// | macroFat | #6B21A8 | 8.72 | 7.81 | #D6B4FF | 9.59 | 11.83 | 7.85 |
/// | secondaryText | #545458 | 7.54 | 6.75 | #C7C7CC | 10.1 | | 8.28 |
///
/// ``secondaryText`` replaces the system secondary label for text: that grey measures about
/// 3.4 : 1 on white and 3.3 : 1 on the grouped background, under the 4.5 : 1 that 03
/// Accessibility asks for. Its base values are #636366 light (5.99 on white, 5.37 on
/// #F2F2F7, 4.77 on #E5E5EA) and #AEAEB2 dark (7.69 on #1C1C1E, 6.30 on #2C2C2E). Shapes may
/// keep the system grey, which clears the 3 : 1 asked of graphics.
///
/// Text on an accent fill: white on the light fill (5.18 : 1, 8.14 : 1 high contrast), black
/// on the dark fill (8.95 : 1, 11.24 : 1 high contrast). Use ``onAccentFuel``.
///
/// watchOS always uses the dark values (watch faces and apps are dark).
public enum GainColor {
  /// Primary action, fuel progress, selected tab.
  public static let accentFuel = Color(gain: .accentFuel)
  /// Protein.
  public static let macroProtein = Color(gain: .macroProtein)
  /// Carbs.
  public static let macroCarbs = Color(gain: .macroCarbs)
  /// Fat.
  public static let macroFat = Color(gain: .macroFat)
  /// Text and symbols placed on an ``accentFuel`` fill: white in light mode, black in dark.
  public static let onAccentFuel = Color(gain: .onAccentFuel)
  /// Secondary text (captions, footers, summaries) that keeps 4.5 : 1 on every background.
  public static let secondaryText = Color(gain: .secondaryText)
}

/// The four sRGB values of one colour token, as `0xRRGGBB`.
struct GainColorValues: Sendable, Hashable {
  let light: UInt32
  let dark: UInt32
  let lightHighContrast: UInt32
  let darkHighContrast: UInt32

  static let accentFuel = GainColorValues(
    light: 0xC2_410C, dark: 0xFF_8A3D, lightHighContrast: 0x8F_2F09, darkHighContrast: 0xFF_AA70)
  static let macroProtein = GainColorValues(
    light: 0x1D_4ED8, dark: 0x7A_A2FF, lightHighContrast: 0x1E_40AF, darkHighContrast: 0xA3_BFFF)
  static let macroCarbs = GainColorValues(
    light: 0x04_7857, dark: 0x4A_DE9C, lightHighContrast: 0x03_5A41, darkHighContrast: 0x86_F0C0)
  static let macroFat = GainColorValues(
    light: 0x7E_22CE, dark: 0xC9_9BFF, lightHighContrast: 0x6B_21A8, darkHighContrast: 0xD6_B4FF)
  static let onAccentFuel = GainColorValues(
    light: 0xFF_FFFF, dark: 0x00_0000, lightHighContrast: 0xFF_FFFF, darkHighContrast: 0x00_0000)
  static let secondaryText = GainColorValues(
    light: 0x63_6366, dark: 0xAE_AEB2, lightHighContrast: 0x54_5458, darkHighContrast: 0xC7_C7CC)

  /// The value for a given appearance.
  func value(dark isDark: Bool, highContrast: Bool) -> UInt32 {
    switch (isDark, highContrast) {
    case (false, false): light
    case (true, false): dark
    case (false, true): lightHighContrast
    case (true, true): darkHighContrast
    }
  }
}

extension Color {
  /// A colour that follows light/dark mode and Increase Contrast.
  init(gain values: GainColorValues) {
    #if canImport(UIKit) && !os(watchOS)
      self.init(
        uiColor: UIColor { traits in
          let hex = values.value(
            dark: traits.userInterfaceStyle == .dark,
            highContrast: traits.accessibilityContrast == .high)
          return UIColor(gainHex: hex)
        })
    #else
      self.init(gainHex: values.dark)
    #endif
  }

  /// An opaque sRGB colour from `0xRRGGBB`.
  init(gainHex hex: UInt32) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255,
      opacity: 1)
  }
}

#if canImport(UIKit) && !os(watchOS)
  extension UIColor {
    /// An opaque sRGB colour from `0xRRGGBB`.
    fileprivate convenience init(gainHex hex: UInt32) {
      self.init(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1)
    }
  }
#endif

#Preview("Tokens, light") {
  GainColorSwatches()
}

#Preview("Tokens, dark") {
  GainColorSwatches()
    .preferredColorScheme(.dark)
}

/// Preview helper: every token as a swatch with a label.
private struct GainColorSwatches: View {
  var body: some View {
    List {
      swatch("accentFuel", GainColor.accentFuel)
      swatch("macroProtein", GainColor.macroProtein)
      swatch("macroCarbs", GainColor.macroCarbs)
      swatch("macroFat", GainColor.macroFat)
      Text(verbatim: "Text on accent")
        .font(.headline)
        .foregroundStyle(GainColor.onAccentFuel)
        .padding()
        .frame(maxWidth: .infinity)
        .background(GainColor.accentFuel, in: .rect(cornerRadius: 12))
    }
  }

  private func swatch(_ name: String, _ color: Color) -> some View {
    HStack {
      RoundedRectangle(cornerRadius: 6)
        .fill(color)
        .frame(width: 44, height: 28)
      Text(verbatim: name)
        .foregroundStyle(color)
        .font(.body.weight(.semibold))
    }
  }
}

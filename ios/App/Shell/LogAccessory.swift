import GainUI
import SwiftUI

/// The persistent "Log food" action in the tab bar's bottom accessory (03 Structure).
///
/// The accessory is already Liquid Glass, so the button inside is plain: no glass on glass,
/// text in `.primary`. Text follows Dynamic Type without a cap (03 Accessibility). At the
/// accessibility sizes, where the accessory is too short for the words, it shows the symbol
/// alone, keeps "Log food" as its VoiceOver label, and offers the Large Content Viewer.
struct LogAccessory: View {
  let action: () -> Void
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: "plus.circle.fill")
          .imageScale(.large)
          .foregroundStyle(GainColor.accentFuel)
          .accessibilityHidden(true)
        if !dynamicTypeSize.isAccessibilitySize {
          Text("Log food")
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
        }
      }
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Log food"))
    .accessibilityShowsLargeContentViewer {
      Label("Log food", systemImage: "plus.circle.fill")
    }
    .accessibilityIdentifier("log-accessory")
  }
}

#Preview("Log accessory, light") {
  TabView {
    Tab("Today", systemImage: "sun.max") { Color.clear }
  }
  .tabViewBottomAccessory { LogAccessory {} }
}

#Preview("Log accessory, dark") {
  TabView {
    Tab("Today", systemImage: "sun.max") { Color.clear }
  }
  .tabViewBottomAccessory { LogAccessory {} }
  .preferredColorScheme(.dark)
}

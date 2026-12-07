import GainUI
import SwiftUI

/// The Coach tab's root (03 Coach). Placeholder until phase 3; the Coach feature replaces
/// this file. The shell owns the navigation stack.
struct CoachScreen: View {
  var body: some View {
    // Not `ContentUnavailableView`: its title is reported as clipped by the accessibility audit.
    VStack(spacing: 8) {
      Image(systemName: "bubble.left.and.text.bubble.right")
        .font(.largeTitle)
        .foregroundStyle(GainColor.secondaryText)
        .accessibilityHidden(true)
      Text("Coming in phase 3")
        .font(.title2.bold())
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
      Text("Weekly check-ins and plans will appear here.")
        .foregroundStyle(GainColor.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    }
    .multilineTextAlignment(.center)
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .accessibilityElement(children: .combine)
    .navigationTitle("Coach")
  }
}

import GainUI
import SwiftUI

/// Shown when the store cannot be opened. Calm, no blame, one action (02 §10).
struct StoreErrorView: View {
  /// The underlying error, shown only in debug builds.
  let detail: String?
  let retry: () -> Void

  var body: some View {
    ContentUnavailableView {
      Label("MuscleTrack can't open your data right now", systemImage: "externaldrive")
    } description: {
      VStack(spacing: 12) {
        Text("Nothing has been deleted. Try again, or close and reopen the app.")
        #if DEBUG
          if let detail {
            Text(verbatim: detail)
              .font(.footnote.monospaced())
              .foregroundStyle(GainColor.secondaryText)
              .textSelection(.enabled)
          }
        #endif
      }
    } actions: {
      Button(action: retry) {
        Text("Try again")
          .foregroundStyle(GainColor.onAccentFuel)
          .padding(.horizontal, 8)
          .frame(minHeight: 44)
      }
      .buttonStyle(.borderedProminent)
      .tint(GainColor.accentFuel)
      .accessibilityIdentifier("store-error-retry")
    }
  }
}

#Preview("Store error, light") {
  StoreErrorView(detail: "Preview error") {}
}

#Preview("Store error, dark") {
  StoreErrorView(detail: nil) {}
    .preferredColorScheme(.dark)
}

import Accessibility
import SwiftUI

/// A short confirmation with an Undo button, shown after every log (03 Log sheet).
///
/// It floats above content, so it is a functional-layer control and uses Liquid Glass; the
/// Undo button inside uses a plain fill (no glass on glass) and text is `.primary`.
///
/// When it appears it announces itself to VoiceOver, then dismisses itself after `duration`
/// (twice as long while VoiceOver is running, so there is time to reach Undo). Show and hide
/// it inside `withAnimation` so the glass materializes; recreate it (for example with `.id`)
/// to restart the timer.
public struct UndoToast: View {
  private let message: String
  private let duration: Duration
  private let announces: Bool
  private let onUndo: @MainActor () -> Void
  private let onDismiss: @MainActor () -> Void

  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
  @Environment(\.accessibilityShowBorders) private var showBorders
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .subheadline) private var cornerRadius: CGFloat = 28

  /// - Parameters:
  ///   - message: the localized confirmation, such as "Breakfast logged".
  ///   - duration: how long it stays before dismissing itself.
  ///   - announces: post a VoiceOver announcement on appear. A host that already announced
  ///     the same toast passes false.
  ///   - onUndo: reverts the action. The toast does not dismiss itself on Undo.
  ///   - onDismiss: called when the time is up.
  public init(
    _ message: String, duration: Duration = .seconds(5), announces: Bool = true,
    onUndo: @escaping @MainActor () -> Void, onDismiss: @escaping @MainActor () -> Void
  ) {
    self.message = message
    self.duration = duration
    self.announces = announces
    self.onUndo = onUndo
    self.onDismiss = onDismiss
  }

  public var body: some View {
    let stacked = dynamicTypeSize.isAccessibilitySize
    let layout =
      stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

    layout {
      Text(message)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(action: onUndo) {
        Text(
          "Undo", bundle: .module,
          comment: "Button on the confirmation toast that reverts the last log."
        )
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.primary)
        .padding(.horizontal, 16)
        .frame(minWidth: 44, minHeight: 44)
        .background(.fill.tertiary, in: .capsule)
        .contentShape(.capsule)
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("undo-toast-button")
    }
    .padding(.leading, 20)
    .padding(.trailing, 8)
    .padding(.vertical, 8)
    .frame(minHeight: 56)
    .glassEffect(.regular, in: shape)
    .overlay {
      if showBorders {
        shape.strokeBorder(.primary.opacity(0.4), lineWidth: 1)
      }
    }
    .glassEffectTransition(.materialize)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("undo-toast")
    .task {
      if announces {
        AccessibilityNotification.Announcement(announcement).post()
      }
      let wait = voiceOverEnabled ? duration * 2 : duration
      try? await Task.sleep(for: wait)
      guard !Task.isCancelled else { return }
      onDismiss()
    }
  }

  private var announcement: String {
    String(
      localized: "\(message). Undo is available.", bundle: .module,
      comment:
        "VoiceOver announcement when a confirmation toast appears. The argument is its message.")
  }
}

#Preview("Undo toast, light") {
  UndoToastSample()
}

#Preview("Undo toast, dark") {
  UndoToastSample()
    .preferredColorScheme(.dark)
}

private struct UndoToastSample: View {
  var body: some View {
    ZStack(alignment: .bottom) {
      List(0..<20, id: \.self) { index in
        Text(verbatim: "Row \(index)")
      }
      UndoToast("Breakfast logged", duration: .seconds(600), onUndo: {}, onDismiss: {})
        .padding()
    }
  }
}

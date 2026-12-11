import Accessibility
import GainUI
import Observation
import SwiftUI

/// Undo toasts for the whole app (03 Log sheet: "Every log shows an Undo toast").
///
/// Features read it from the environment and call `showUndo(_:undo:)` after a write:
///
/// ```swift
/// @Environment(ToastCenter.self) private var toasts
/// toasts.showUndo(String(localized: "Breakfast logged")) { try? logService.undoBatch(id) }
/// ```
///
/// One toast shows at a time; a new one replaces the current one. The shell places hosts on
/// each tab and on its own sheets, and only the frontmost host draws the toast. The
/// VoiceOver announcement is posted once, here, so moving between hosts never repeats it.
@Observable
@MainActor
final class ToastCenter {
  struct Toast: Identifiable {
    let id = UUID()
    let message: String
    let duration: Duration
    let shownAt: ContinuousClock.Instant
    let undo: @MainActor () -> Void
  }

  private(set) var current: Toast?

  /// How long a toast stays when the caller does not say.
  @ObservationIgnored private let defaultDuration: Duration

  init(defaultDuration: Duration = .seconds(5)) {
    self.defaultDuration = defaultDuration
  }

  /// Shows `message` with an Undo button. `undo` runs once if the person taps Undo.
  func showUndo(
    _ message: String, duration: Duration? = nil, undo: @escaping @MainActor () -> Void
  ) {
    let toast = Toast(
      message: message, duration: duration ?? defaultDuration, shownAt: .now, undo: undo)
    withAnimation(.smooth) {
      current = toast
    }
    AccessibilityNotification.Announcement(
      String(
        localized: "\(message). Undo is available.",
        comment:
          "VoiceOver announcement when a confirmation toast appears. The argument is its message."
      )
    ).post()
  }

  /// Runs the toast's undo and hides it.
  func performUndo(_ id: Toast.ID) {
    guard let toast = current, toast.id == id else { return }
    dismiss(id)
    toast.undo()
  }

  /// Hides the toast if it is still the current one.
  func dismiss(_ id: Toast.ID) {
    guard current?.id == id else { return }
    withAnimation(.smooth) {
      current = nil
    }
  }

  /// Time left before `toast` dismisses itself, at least one second so a toast that moves to
  /// another host (a sheet closing) stays readable.
  func remaining(for toast: Toast) -> Duration {
    let elapsed = ContinuousClock.now - toast.shownAt
    return max(.seconds(1), toast.duration - elapsed)
  }
}

extension View {
  /// Draws the current undo toast at the bottom of this view while `isActive`. The bottom
  /// safe area keeps it above the tab bar and its Log accessory.
  func toastHost(_ center: ToastCenter, isActive: Bool = true) -> some View {
    modifier(ToastHost(center: center, isActive: isActive))
  }
}

private struct ToastHost: ViewModifier {
  let center: ToastCenter
  let isActive: Bool

  func body(content: Content) -> some View {
    content.overlay(alignment: .bottom) {
      if isActive, let toast = center.current {
        UndoToast(
          toast.message,
          duration: center.remaining(for: toast),
          announces: false,
          onUndo: { center.performUndo(toast.id) },
          onDismiss: { center.dismiss(toast.id) }
        )
        .id(toast.id)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
      }
    }
  }
}

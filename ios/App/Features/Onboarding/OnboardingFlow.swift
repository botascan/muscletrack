import GainCore
import GainData
import GainUI
import SwiftUI

/// Onboarding (03 Onboarding, F01): short steps, about two minutes, no permission
/// prompts. The shell shows it until `Profile.onboardingCompletedAt` is set; `finish` sets it,
/// then `onFinish` runs and the shell shows the tabs.
struct OnboardingFlow: View {
  let onFinish: () -> Void

  @Environment(AppModel.self) private var model
  @State private var onboarding = OnboardingModel(
    today: DayKey.containing(Date(), calendar: .autoupdatingCurrent, dayStartHour: 0))
  @State private var prepared = false

  var body: some View {
    @Bindable var onboarding = onboarding
    NavigationStack(path: $onboarding.path) {
      OnboardingWelcomeStep(onboarding: onboarding)
        .navigationDestination(for: OnboardingStep.self) { step in
          destination(step)
        }
    }
    .onAppear {
      guard !prepared else { return }
      prepared = true
      onboarding.refresh(from: model.context, today: model.today())
    }
  }

  @ViewBuilder
  private func destination(_ step: OnboardingStep) -> some View {
    switch step {
    case .welcome: OnboardingWelcomeStep(onboarding: onboarding)
    case .age: OnboardingAgeStep(onboarding: onboarding)
    case .body: OnboardingBodyStep(onboarding: onboarding)
    case .dailyLife: OnboardingDailyLifeStep(onboarding: onboarding)
    case .questions: OnboardingQuestionsStep(onboarding: onboarding)
    case .targets: OnboardingTargetsStep(onboarding: onboarding)
    case .diet: OnboardingDietStep(onboarding: onboarding)
    case .tastes: OnboardingTastesStep(onboarding: onboarding)
    case .meals: OnboardingMealsStep(onboarding: onboarding)
    case .done: OnboardingDoneStep(onboarding: onboarding, onFinish: onFinish)
    }
  }
}

/// The one primary action at the bottom of each step (03 Onboarding). A solid prominent button
/// in a fixed action area below the content, not glass: the content no longer scrolls under it,
/// so it is not a floating control, and the solid fill keeps the label at 5.2 : 1 (text on the
/// accent fill uses `GainColor.onAccentFuel`). It is never disabled: a disabled label fails the
/// contrast audit and gives no reason, so a step with missing answers says what is missing
/// (`OnboardingMissingHint`) when the button is pressed.
struct OnboardingPrimaryButton: View {
  let title: String
  let identifier: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.headline)
        .foregroundStyle(GainColor.onAccentFuel)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.borderedProminent)
    .tint(GainColor.accentFuel)
    .controlSize(.large)
    .accessibilityIdentifier(identifier)
  }
}

/// Says what a step still needs, after Continue was pressed with an answer missing. VoiceOver
/// announces it.
struct OnboardingMissingHint: View {
  let onboarding: OnboardingModel
  let step: OnboardingStep

  var body: some View {
    let hint = onboarding.missingHint(for: step)
    Group {
      if let hint {
        Text(hint)
          .font(.subheadline)
          .foregroundStyle(Color.primary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity)
          .accessibilityIdentifier("onboarding-missing-hint")
      }
    }
    .onChange(of: hint) { _, new in
      if let new {
        AccessibilityNotification.Announcement(new).post()
      }
    }
  }
}

extension View {
  /// A Done button above the number pad, which has no return key.
  func onboardingKeyboardDone(_ action: @escaping () -> Void) -> some View {
    toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button(action: action) {
          Text("Done")
            .fontWeight(.semibold)
            .foregroundStyle(Color.primary)
        }
        .accessibilityIdentifier("onboarding-keyboard-done")
      }
    }
  }

  /// Places the step's actions in a fixed area below the content (and above the keyboard).
  /// The content ends where the actions start, so no text sits behind the buttons.
  func onboardingActions(
    background: Color = Color(uiColor: .systemGroupedBackground),
    @ViewBuilder _ actions: () -> some View
  ) -> some View {
    VStack(spacing: 0) {
      self
      VStack(spacing: 12) {
        actions()
      }
      .padding(.horizontal, 20)
      .padding(.top, 12)
      .padding(.bottom, 8)
      .background(background)
    }
  }
}

#Preview("Onboarding") {
  OnboardingPreviewHost()
}

#Preview("Onboarding, dark") {
  OnboardingPreviewHost()
    .preferredColorScheme(.dark)
}

/// Preview support: an in-memory store with nothing onboarded.
private struct OnboardingPreviewHost: View {
  @State private var model = try? AppModel(
    launch: LaunchOptions(arguments: ["-ui-testing"]))

  var body: some View {
    if let model {
      OnboardingFlow(onFinish: {})
        .environment(model)
        .modelContainer(model.container)
    }
  }
}

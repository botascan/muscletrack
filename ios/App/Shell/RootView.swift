import GainData
import GainUI
import SwiftData
import SwiftUI

/// The onboarding gate, then the four tabs (03 Structure).
struct RootView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase
  @Query(sort: \Profile.createdAt) private var profiles: [Profile]

  var body: some View {
    Group {
      if profiles.first?.onboardingCompletedAt == nil {
        OnboardingFlow(onFinish: { model.completeOnboarding() })
      } else {
        MainTabView()
      }
    }
    .tint(GainColor.accentFuel)
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        model.sceneDidBecomeActive()
      }
    }
  }
}

/// The tabs, in order.
enum AppTab: String, Hashable, CaseIterable {
  case today, progress, coach, food
}

/// Sheets the shell presents.
enum ShellSheet: String, Identifiable {
  case log, settings
  var id: String { rawValue }
}

/// Today, Progress, Coach and Food, each in its own navigation stack, with the Log
/// accessory, the Settings sheet and the undo-toast hosts.
struct MainTabView: View {
  @Environment(AppModel.self) private var model
  @State private var selection: AppTab = .today
  @State private var sheet: ShellSheet?
  @State private var appliedLaunchState = false
  @State private var toasts = ToastCenter(
    defaultDuration: LaunchOptions.current.toastDuration)
  @Namespace private var transitions

  var body: some View {
    TabView(selection: $selection) {
      Tab("Today", systemImage: "sun.max", value: AppTab.today) {
        NavigationStack {
          TodayScreen()
            .toolbar { settingsButton }
        }
        .toastHost(toasts, isActive: hostsToast(on: .today))
      }
      Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
        NavigationStack {
          ProgressScreen()
        }
        .toastHost(toasts, isActive: hostsToast(on: .progress))
      }
      Tab("Coach", systemImage: "bubble.left.and.text.bubble.right", value: AppTab.coach) {
        NavigationStack {
          CoachScreen()
        }
        .toastHost(toasts, isActive: hostsToast(on: .coach))
      }
      Tab("Food", systemImage: "fork.knife", value: AppTab.food) {
        NavigationStack {
          FoodScreen()
        }
        .toastHost(toasts, isActive: hostsToast(on: .food))
      }
    }
    .tabBarMinimizeBehavior(.onScrollDown)
    .tabViewBottomAccessory {
      LogAccessory { sheet = .log }
    }
    .sheet(item: $sheet) { sheet in
      switch sheet {
      case .log:
        LogSheet()
          .toastHost(toasts)
      case .settings:
        NavigationStack {
          SettingsScreen()
            .toolbar {
              ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { self.sheet = nil }
                  .accessibilityIdentifier("close-settings")
              }
            }
        }
        .toastHost(toasts)
        .navigationTransition(.zoom(sourceID: ShellSheet.settings, in: transitions))
      }
    }
    .environment(toasts)
    .onAppear(perform: applyLaunchState)
  }

  /// Applied once: the Log sheet right after onboarding, and in DEBUG the `-tab` and `-sheet`
  /// launch arguments.
  private func applyLaunchState() {
    guard !appliedLaunchState else { return }
    appliedLaunchState = true
    #if DEBUG
      if let tab = model.launch.tab.flatMap(AppTab.init(rawValue:)) { selection = tab }
      if let sheet = model.launch.sheet.flatMap(ShellSheet.init(rawValue:)) { self.sheet = sheet }
    #endif
    if model.opensLogAfterOnboarding {
      model.opensLogAfterOnboarding = false
      sheet = .log
    }
  }

  /// The avatar button on Today that opens Settings (03 Structure).
  private var settingsButton: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Button {
        sheet = .settings
      } label: {
        Label("Settings", systemImage: "person.crop.circle")
      }
      .accessibilityIdentifier("settings-button")
    }
    .matchedTransitionSource(id: ShellSheet.settings, in: transitions)
  }

  /// Only the frontmost host draws the toast: the selected tab, unless a shell sheet covers it.
  private func hostsToast(on tab: AppTab) -> Bool {
    sheet == nil && selection == tab
  }
}

#Preview("Shell, light") {
  RootView()
    .previewShell()
}

#Preview("Shell, dark") {
  RootView()
    .previewShell()
    .preferredColorScheme(.dark)
}

extension View {
  /// Preview support: an in-memory store with onboarding skipped.
  fileprivate func previewShell() -> some View {
    let launch = LaunchOptions(arguments: ["-ui-testing", "-skip-onboarding"])
    let model = try! AppModel(launch: launch)
    return environment(model).modelContainer(model.container)
  }
}

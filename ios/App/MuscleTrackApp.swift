import SwiftUI

@main
struct MuscleTrackApp: App {
  @State private var startup = AppStartup()

  var body: some Scene {
    WindowGroup {
      switch startup.state {
      case .ready(let model):
        // SwiftUI may call a transaction closure off the main thread: read the flag here and
        // keep the closure nonisolated (`@Sendable`), or the main-actor check traps.
        let disablesAnimations = model.launch.uiTesting
        RootView()
          .environment(model)
          .modelContainer(model.container)
          .transaction { @Sendable transaction in
            if disablesAnimations {
              transaction.disablesAnimations = true
            }
          }
      case .failed:
        StoreErrorView(detail: startup.lastErrorDescription) {
          startup.retry()
        }
      }
    }
  }
}

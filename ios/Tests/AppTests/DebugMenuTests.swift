#if DEBUG
  import Foundation
  import GainCore
  import GainData
  import SwiftData
  import Testing

  @testable import MuscleTrack

  /// The developer menu's actions (04 Debug tools).
  @MainActor
  struct DebugMenuTests {
    private func makeAppModel(_ extra: [String] = []) throws -> AppModel {
      try AppModel(
        launch: LaunchOptions(arguments: ["app", "-ui-testing", "-today", "2026-12-06"] + extra))
    }

    @Test func clockStepsMoveTodayAndResetRestoresIt() throws {
      let app = try makeAppModel()
      let start = app.today()
      DebugActions.move(.forwardOneDay, model: app)
      #expect(app.today() == start.adding(days: 1))
      DebugActions.move(.forwardOneWeek, model: app)
      #expect(app.today() == start.adding(days: 8))
      DebugActions.move(.backOneDay, model: app)
      #expect(app.today() == start.adding(days: 7))
      #expect(app.logService.today() == start.adding(days: 7))
      DebugActions.move(.reset, model: app)
      #expect(app.today() == start)
      #expect(app.clockOffset == 0)
    }

    @Test func clockStepOffsets() {
      #expect(DebugClockStep.backOneDay.offset(from: 0) == -86_400)
      #expect(DebugClockStep.forwardOneWeek.offset(from: 86_400) == 8 * 86_400)
      #expect(DebugClockStep.reset.offset(from: 123) == 0)
    }

    @Test func loadingAPersonaReplacesTheStore() throws {
      let app = try makeAppModel(["-skip-onboarding"])
      let before = app.storeRevision
      try DebugActions.load(.steadyGainer, model: app)
      #expect(app.storeRevision > before)
      let yesterday = app.today().adding(days: -1)
      #expect(!JournalRepository(context: app.context).entries(on: yesterday).isEmpty)
      #expect(try app.context.fetchCount(FetchDescriptor<Profile>()) == 1)
      let reason = TargetRepository(context: app.context).history().first?.reason
      #expect(reason?.contains(DebugPersona.steadyGainer.rawValue) == true)
    }

    @Test func eraseAllLeavesOnlyTheSeedLibrary() throws {
      let app = try makeAppModel(["-skip-onboarding"])
      try DebugActions.eraseAll(model: app)
      #expect(try app.context.fetchCount(FetchDescriptor<Profile>()) == 0)
      #expect(try app.context.fetchCount(FetchDescriptor<TargetSet>()) == 0)
      #expect(try app.context.fetchCount(FetchDescriptor<Meal>()) == 0)
      #expect(try app.context.fetchCount(FetchDescriptor<Food>()) == Seeder.foods.count)
    }

    @Test func deduplicationRemovesDuplicateProfiles() throws {
      let app = try makeAppModel(["-skip-onboarding"])
      let duplicate = Profile()
      duplicate.createdAt = Date()
      app.context.insert(duplicate)
      try app.context.save()
      #expect(try DebugActions.deduplicate(model: app) == 1)
      #expect(try app.context.fetchCount(FetchDescriptor<Profile>()) == 1)
      #expect(try DebugActions.deduplicate(model: app) == 0)
    }

    @Test func everyPersonaHasADescription() {
      for persona in DebugPersona.allCases {
        #expect(!DebugActions.describe(persona).isEmpty)
      }
    }
  }
#endif

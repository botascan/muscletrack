import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

/// The lead's wiring of GainData into `AppModel`.
@MainActor
struct AppIntegrationTests {
  private func makeModel(_ arguments: [String]) throws -> AppModel {
    try AppModel(launch: LaunchOptions(arguments: arguments))
  }

  @Test func everyLaunchSeedsTheFoodLibraryOnce() throws {
    let model = try makeModel(["-ui-testing"])
    #expect(try model.context.fetchCount(FetchDescriptor<Food>()) == Seeder.foods.count)
    try Seeder.seedIfEmpty(model.context)
    #expect(try model.context.fetchCount(FetchDescriptor<Food>()) == Seeder.foods.count)
  }

  @Test func skipOnboardingAddsTheStarterMeals() throws {
    let model = try makeModel(["-ui-testing", "-skip-onboarding"])
    let names = try model.context.fetch(FetchDescriptor<Meal>()).map(\.name).sorted()
    #expect(names == ["Breakfast", "Dinner", "Evening Snack", "Lunch", "Snack"])
  }

  @Test func loggingThroughTheServiceBumpsTheRevision() throws {
    let model = try makeModel(["-ui-testing", "-skip-onboarding"])
    let before = model.storeRevision
    let meal = try #require(MealRepository(context: model.context).all().first)
    try model.logService.logMeal(meal, on: model.today())
    #expect(model.storeRevision > before)
    #expect(JournalRepository(context: model.context).entries(on: model.today()).count > 0)
  }

  #if DEBUG
    @Test func personaArgumentLoadsASyntheticHistory() throws {
      let model = try makeModel([
        "-ui-testing", "-today", "2026-12-06", "-persona", DebugPersona.seedMealsFourWeeks.rawValue,
      ])
      let yesterday = DayKey(year: 2026, month: 12, day: 5)
      #expect(JournalRepository(context: model.context).entries(on: yesterday).count > 0)
      #expect(WeighInRepository(context: model.context).latest() != nil)
    }

    @Test func movingTheClockRebuildsTheService() throws {
      let model = try makeModel(["-ui-testing", "-today", "2026-12-06"])
      model.setClockOffset(86_400)
      #expect(model.logService.today() == DayKey(year: 2026, month: 12, day: 7))
    }
  #endif
}

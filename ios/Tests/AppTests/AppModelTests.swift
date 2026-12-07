import Foundation
import GainCore
import GainData
import SwiftData
import Testing

@testable import MuscleTrack

struct AppModelTests {
  /// A fixed calendar so day boundaries do not depend on the test machine.
  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
    return calendar
  }()

  private func makeModel(_ arguments: [String]) throws -> AppModel {
    try AppModel(
      launch: LaunchOptions(arguments: ["app"] + arguments), calendar: Self.calendar)
  }

  @Test func uiTestingStartsWithAnEmptyInMemoryStore() throws {
    let model = try makeModel(["-ui-testing"])
    #expect(try model.context.fetchCount(FetchDescriptor<Profile>()) == 0)
    #expect(try model.context.fetchCount(FetchDescriptor<TargetSet>()) == 0)
    let inMemory = model.container.configurations.allSatisfy { $0.isStoredInMemoryOnly }
    #expect(inMemory)
  }

  @Test func skipOnboardingInsertsAnAdultProfileAndPrototypeTargets() throws {
    let model = try makeModel(["-ui-testing", "-skip-onboarding"])
    let today = model.today()

    let profiles = try model.context.fetch(FetchDescriptor<Profile>())
    #expect(profiles.count == 1)
    let profile = try #require(profiles.first)
    #expect(profile.onboardingCompletedAt != nil)
    #expect(profile.birthYear > 0)
    #expect(today.year - profile.birthYear - 1 >= 18)

    let targets = try model.context.fetch(FetchDescriptor<TargetSet>())
    #expect(targets.count == 1)
    let target = try #require(targets.first)
    #expect(target.effectiveDayKey == today.rawValue)
    #expect(target.source == .manual)
    #expect(target.calories == 3200)
    #expect(target.caloriesMin == 3100)
    #expect(target.caloriesMax == 3400)
    #expect(target.protein == 155)
    #expect(target.proteinMin == 150)
    #expect(target.proteinMax == 160)
    #expect(target.fat == 95)
    #expect(target.fatMin == 80)
    #expect(target.fatMax == 110)
    #expect(target.bandMode == .kgPerWeek)
    #expect(target.bandMin == 0.25)
    #expect(target.bandMax == 0.50)
  }

  @Test func skipOnboardingIsIdempotent() throws {
    let model = try makeModel(["-ui-testing", "-skip-onboarding"])
    try model.applySkipOnboarding()
    try model.applySkipOnboarding()
    #expect(try model.context.fetchCount(FetchDescriptor<Profile>()) == 1)
    #expect(try model.context.fetchCount(FetchDescriptor<TargetSet>()) == 1)
  }

  @Test func completeOnboardingCreatesAndStampsTheProfile() throws {
    let model = try makeModel(["-ui-testing"])
    model.completeOnboarding()
    let profile = try #require(try model.context.fetch(FetchDescriptor<Profile>()).first)
    let stamp = try #require(profile.onboardingCompletedAt)

    model.completeOnboarding()
    #expect(try model.context.fetchCount(FetchDescriptor<Profile>()) == 1)
    #expect(profile.onboardingCompletedAt == stamp)
  }

  /// The onboarding flow stamps the profile itself before the shell is told it finished; the
  /// Log sheet must still open for the first meal (03 Onboarding step 8).
  @Test func finishingAFlowThatStampedTheProfileStillOpensLog() throws {
    let model = try makeModel(["-ui-testing"])
    let profile = Profile()
    profile.onboardingCompletedAt = model.clock.now()
    model.context.insert(profile)
    try model.context.save()
    #expect(!model.opensLogAfterOnboarding)
    model.completeOnboarding()
    #expect(model.opensLogAfterOnboarding)
  }

  #if DEBUG
    @Test func todayArgumentFixesTheClockAtNoonLocal() throws {
      let model = try makeModel(["-ui-testing", "-today", "2026-03-29"])
      let now = model.clock.now()
      #expect(Self.calendar.component(.hour, from: now) == 12)
      #expect(model.today() == DayKey(year: 2026, month: 3, day: 29))
      #expect(model.clock.now() == now)
    }

    @Test func clockOffsetMovesTimeAndResets() throws {
      let model = try makeModel(["-ui-testing", "-today", "2026-12-06"])
      model.setClockOffset(86_400)
      #expect(model.today() == DayKey(year: 2026, month: 12, day: 7))
      model.setClockOffset(0)
      #expect(model.today() == DayKey(year: 2026, month: 12, day: 6))
    }

    @Test func skipOnboardingTargetsStartOnTheFixedDay() throws {
      let model = try makeModel(["-ui-testing", "-skip-onboarding", "-today", "2026-12-06"])
      let target = try #require(try model.context.fetch(FetchDescriptor<TargetSet>()).first)
      #expect(target.effectiveDayKey == "2026-12-06")
    }
  #endif

  /// K3: the signal this process hears after its own LogService write does not bump the
  /// revision a second time; a signal from another process still does.
  @Test func ownSignalEchoDoesNotBumpTwice() throws {
    let model = try makeModel(["-ui-testing"])
    let start = model.storeRevision
    model.storeDidChange(.foodLog(DayKey(year: 2026, month: 12, day: 6)))
    #expect(model.storeRevision == start + 1)
    model.crossProcessSignalReceived()
    #expect(model.storeRevision == start + 1)
    model.crossProcessSignalReceived()
    #expect(model.storeRevision == start + 2)
  }

  @Test func appGroupIdentifierIsReadFromTheInfoDictionary() {
    #expect(
      AppModel.appGroupID(from: ["AppGroupIdentifier": "group.example.app"]) == "group.example.app")
    #expect(AppModel.appGroupID(from: ["AppGroupIdentifier": "$(APP_GROUP_ID)"]).isEmpty)
    #expect(AppModel.appGroupID(from: [:]).isEmpty)
  }

  @Test func toastCenterShowsUndoesAndDismisses() throws {
    let center = ToastCenter()
    var undone = 0
    center.showUndo("Logged") { undone += 1 }
    let id = try #require(center.current?.id)
    #expect(center.current?.message == "Logged")

    center.performUndo(UUID())
    #expect(undone == 0)
    center.performUndo(id)
    center.performUndo(id)
    #expect(undone == 1)
    #expect(center.current == nil)
  }
}

import Foundation
import GainCore
import GainData
import Observation
import SwiftData
import os

/// The app's shared state: the store, the clock and the calendar. Features read services
/// from it through `@Environment(AppModel.self)` (CONTRACT.md, App).
///
/// An `AppModel` exists only when the store opened, so features never see a broken store.
/// Opening failures are handled by `AppStartup`, which shows a calm error screen instead.
@Observable
@MainActor
final class AppModel {
  /// The launch arguments this process started with.
  let launch: LaunchOptions
  /// The one SwiftData store, shared with the widget extension (04 Several processes).
  let container: ModelContainer
  /// The main-actor context. Every food-log write goes through `LogService`, not this.
  let context: ModelContext
  /// The calendar used to turn moments into days.
  let calendar: Calendar
  /// The source of "now". `SystemClock` normally; fixed or offset in debug builds.
  private(set) var clock: any GainClock

  /// The clock before any debug offset: system time, or the `-today` fixed clock.
  private let baseClock: any GainClock
  /// The debug menu's time shift, in seconds. Always zero in release builds.
  private(set) var clockOffset: TimeInterval = 0

  /// Every food-log, weigh-in, tag and day-status write goes through this (04, CLAUDE.md).
  /// Rebuilt when the debug clock moves, so it always uses the current clock.
  private(set) var logService: LogService

  /// Bumped after every write in this process and every signal from another process.
  /// Views that compute from the store (totals, rhythm) read it so they recompute.
  private(set) var storeRevision = 0

  /// The day Today shows and the Log sheet writes to. Nil means today. Backfilling the last 7
  /// days counts (02 §9), so Today can step back a week and the Log sheet follows it.
  var viewedDay: DayKey?

  /// The day new log entries go to: `viewedDay`, or today.
  func logDay() -> DayKey { viewedDay ?? today() }

  /// Keeps the cross-process observer alive.
  @ObservationIgnored private var signalToken: AnyObject?

  /// Opens the store for `launch`. Throws if the store cannot be opened.
  ///
  /// - Parameters:
  ///   - bundle: where the `AppGroupIdentifier` Info.plist key is read.
  ///   - calendar: injected for tests; the app uses the user's current calendar.
  init(
    launch: LaunchOptions, bundle: Bundle = .main,
    calendar: Calendar = .autoupdatingCurrent
  ) throws {
    self.launch = launch
    self.calendar = calendar

    let location: GainStore.Location =
      launch.usesInMemoryStore ? .inMemory : .appGroup(Self.appGroupID(in: bundle))
    let container = try GainStore.makeContainer(location)
    self.container = container
    self.context = container.mainContext

    var clock: any GainClock = SystemClock()
    #if DEBUG
      if let day = launch.today {
        clock = FixedClock(day.noon(calendar: calendar))
      }
    #endif
    self.baseClock = clock
    self.clock = clock
    // A first service without a sink: `self` is not available until every property is set.
    self.logService = LogService(context: context, clock: clock, calendar: calendar)
    self.logService = makeLogService()

    // Every launch: the seed library when there are no foods, then the de-duplication pass
    // (04: uniqueness is enforced in code, and another process may have raced a write).
    // Neither may keep the person out of a store that opened (D10): a failure is rolled back
    // and retried on the next launch.
    do {
      try Seeder.seedIfEmpty(context)
    } catch {
      context.rollback()
      Self.logger.error("Seeding failed: \(error, privacy: .private)")
    }
    do {
      _ = try Deduplicator.run(context)
    } catch {
      context.rollback()
      Self.logger.error("De-duplication failed: \(error, privacy: .private)")
    }

    if launch.skipOnboarding {
      try applySkipOnboarding()
    }
    #if DEBUG
      // Only into a throwaway in-memory store: a persona replaces everything (D9).
      if launch.usesInMemoryStore, let raw = launch.persona,
        let persona = DebugPersona(rawValue: raw)
      {
        try loadPersona(persona)
      }
    #endif

    signalToken = CrossProcessSignal.observe { [weak self] in
      self?.crossProcessSignalReceived()
    }
  }

  // MARK: - Days

  /// Today, using the profile's day-start hour (late eaters).
  func today() -> DayKey {
    DayKey.containing(
      clock.now(), calendar: calendar, dayStartHour: currentProfile()?.dayStartHour ?? 0)
  }

  // MARK: - Onboarding

  /// Marks onboarding as done. Called by the shell when `OnboardingFlow` finishes; a no-op if
  /// the flow already set `onboardingCompletedAt`. Creates the profile if the flow did not.
  /// Set when onboarding finishes, so the tabs open the Log sheet once ("Log your first
  /// meal.", 03 Onboarding step 8). The tab view clears it.
  var opensLogAfterOnboarding = false

  func completeOnboarding() {
    let profile = currentProfile() ?? insertProfile()
    if profile.onboardingCompletedAt == nil {
      profile.onboardingCompletedAt = clock.now()
    }
    // The flow normally sets the completion date itself, so the Log sheet opens whenever the
    // flow finishes, not only when this call completes the profile.
    opensLogAfterOnboarding = true
    do {
      try context.save()
    } catch {
      let detail = String(describing: error)
      Self.logger.error(
        "Saving onboarding completion did not succeed: \(detail, privacy: .private)")
    }
  }

  /// `-skip-onboarding`: an adult profile with onboarding done, and the prototype targets
  /// effective today. Idempotent: an existing profile is completed, not duplicated, and
  /// targets are added only when there are none.
  func applySkipOnboarding() throws {
    let now = clock.now()
    let today = DayKey.containing(now, calendar: calendar, dayStartHour: 0)

    let profile = currentProfile() ?? insertProfile()
    if profile.birthYear == 0 {
      profile.birthYear = today.year - 30
    }
    if profile.heightCm == 0 {
      profile.heightCm = 180
    }
    if profile.screening == .unanswered {
      profile.screening = .no
    }
    if profile.disclaimerSeenAt == nil {
      profile.disclaimerSeenAt = now
    }
    if profile.onboardingCompletedAt == nil {
      profile.onboardingCompletedAt = now
    }
    if profile.coachingStartDayKey == nil {
      profile.coachingStartDayKey = today.rawValue
    }

    // UI tests log meals, so the starter meals come with a skipped onboarding.
    try Seeder.addStarterMeals(context)

    if try context.fetchCount(FetchDescriptor<TargetSet>()) == 0 {
      // The prototype's numbers (CONTRACT.md TargetValues.prototypeDefaults), written as
      // literals so the shell does not depend on GainCore types still being built.
      let targets = TargetSet(effectiveDayKey: today.rawValue, createdAt: now)
      targets.calories = 3200
      targets.caloriesMin = 3100
      targets.caloriesMax = 3400
      targets.protein = 155
      targets.proteinMin = 150
      targets.proteinMax = 160
      targets.fat = 95
      targets.fatMin = 80
      targets.fatMax = 110
      targets.bandMode = .kgPerWeek
      targets.bandMin = 0.25
      targets.bandMax = 0.50
      targets.source = .manual
      targets.reason = "Prototype defaults (-skip-onboarding)"
      context.insert(targets)
    }
    try context.save()
  }

  // MARK: - Store refresh

  /// Called when the scene becomes active and when another process (or a repository write in
  /// this one) posts the cross-process signal.
  ///
  /// Phase 2 has no second process yet, so this only asks views to recompute. The SwiftData
  /// history merge for widget and intent writes, and its multi-process UI test, land with the
  /// widgets in phase 5 (DECISIONS.md).
  func storeMayHaveChanged() {
    storeRevision &+= 1
  }

  /// The cross-process signal. This process hears its own posts too: one that follows a
  /// `LogService` write here already bumped the revision, so views do not recompute twice (K3).
  func crossProcessSignalReceived() {
    if let last = lastOwnWriteUptime,
      ProcessInfo.processInfo.systemUptime - last < Self.ownSignalWindow
    {
      lastOwnWriteUptime = nil
      return
    }
    storeMayHaveChanged()
  }

  /// How long after an own write a signal is taken to be its echo.
  static let ownSignalWindow: TimeInterval = 1
  @ObservationIgnored private var lastOwnWriteUptime: TimeInterval?

  /// The scene became active: refresh, then the weekly automatic backup when one is due
  /// (F25). Never under UI tests or unit tests, which use an in-memory store.
  ///
  /// The backup runs a moment later, not inside activation, so the first frame is not held up
  /// by the export and the coordinated write (K3; moving it off the main actor is phase 8).
  func sceneDidBecomeActive() {
    storeMayHaveChanged()
    guard !launch.usesInMemoryStore else { return }
    backupTask?.cancel()
    backupTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(1))
      guard !Task.isCancelled, let self else { return }
      self.lastBackupOutcome = BackupService(
        context: self.context, clock: self.clock, calendar: self.calendar
      ).backupIfDue()
    }
  }

  @ObservationIgnored private var backupTask: Task<Void, Never>?

  /// The latest automatic backup result, for Settings to show. Nil until one was attempted.
  private(set) var lastBackupOutcome: BackupOutcome?

  // MARK: - Debug clock

  #if DEBUG
    /// Moves the clock by `offset` seconds from the base clock. Zero restores it.
    func setClockOffset(_ offset: TimeInterval) {
      clockOffset = offset
      clock = offset == 0 ? baseClock : OffsetClock(base: baseClock, offset: offset)
      logService = makeLogService()
      storeRevision &+= 1
    }

    /// Replaces the store's contents with a synthetic history ending yesterday (04 Debug tools).
    func loadPersona(_ persona: DebugPersona) throws {
      try SyntheticHistory.load(persona, into: context, today: today(), calendar: calendar)
      storeRevision &+= 1
    }
  #endif

  // MARK: - Helpers

  private func makeLogService() -> LogService {
    LogService(context: context, clock: clock, calendar: calendar, sink: self)
  }

  /// The App Group identifier from the Info.plist, or empty if missing or unexpanded, in
  /// which case `GainStore` falls back to Application Support (DECISIONS.md).
  static func appGroupID(in bundle: Bundle) -> String {
    appGroupID(from: bundle.infoDictionary ?? [:])
  }

  static func appGroupID(from info: [String: Any]) -> String {
    guard let value = info["AppGroupIdentifier"] as? String else { return "" }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.contains("$(") ? "" : trimmed
  }

  /// The oldest profile; duplicates are resolved by GainData's de-duplication pass.
  private func currentProfile() -> Profile? {
    var descriptor = FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.createdAt)])
    descriptor.fetchLimit = 1
    return (try? context.fetch(descriptor))?.first
  }

  private func insertProfile() -> Profile {
    let profile = Profile()
    context.insert(profile)
    return profile
  }

  private static let logger = Logger(subsystem: "MuscleTrack", category: "AppModel")
}

extension AppModel: StoreChangeSink {
  /// In-process writes from `LogService`. Phase 5 adds widget reloads, the Live Activity and
  /// the watch snapshot here; phase 3 adds notification rescheduling.
  func storeDidChange(_ change: StoreChange) {
    lastOwnWriteUptime = ProcessInfo.processInfo.systemUptime
    storeRevision &+= 1
  }
}

# Module contract

The shared API that parallel agents code against. Written by the lead in Phase 1 and kept
current. Signatures here are binding; internals are free. If you need a change to a public
signature or to `SchemaV1.swift`, do not make it: report it, and the lead decides.

Authority for behaviour is the spec in `../docs/ios/` (06, 02, 01, 04, 03, 05). This file only
fixes names and shapes so modules fit together.

## Already written by the lead (do not edit)

- `GainCore`: `Macros`, `DayKey`, `GainClock` / `SystemClock` / `FixedClock` / `OffsetClock`,
  and the enums in `Vocabulary.swift` (`FoodBasis`, `SexOption`, `ActivityLevel`,
  `TrainingExperience`, `UnitSystem`, `BandMode`, `TargetSource`, `WeighInSource`,
  `DayCompletion`, `DayTagKind`, `EntrySource`, `FoodOrigin`, `RangeStatus`,
  `ScreeningAnswer`, `Appetite`).
- `GainData`: `Models/SchemaV1.swift` (all `@Model` types, typealiases, `GainMigrationPlan`)
  and `Store/GainStore.swift` (`GainStore.makeContainer(_:cloudKit:)`).
- `ios/project.yml`, the three `Package.swift` files, `Config/*.xcconfig`, entitlements.

## GainCore (pure, Foundation only, Sendable values, no I/O, tests first)

```swift
public struct CoachConfig: Sendable, Hashable {   // every threshold in 02, with its default
  public static let `default`: CoachConfig
  // Phase 1-2 uses at least:
  var presumedCompleteMinEntries = 3, presumedCompleteMinFraction = 0.60
  var trendSmoothing = 0.1, outlierThresholdKg = 2.5
  var earlyWindowDays = 14, earlyMinWeighIns = 2, earlyMinSpanDays = 5
  var proteinPerKg = 1.8, proteinMinPerKg = 1.6, proteinMaxPerKg = 2.2
  var fatPerKg = 1.0, fatRangeGrams = 15, fatMaxPerKgWidened = 1.5
  var surplusNoviceIntermediate = 1.15, surplusAdvanced = 1.10, calorieRounding = 50
  var caloriesRangeBelow = 100, caloriesRangeAbove = 200, carbsSoftRangeFraction = 0.15
  var bandKgMin = 0.25, bandKgMax = 0.50, bandPercentMin = 0.25, bandPercentMax = 0.50
  var adultAge = 18, lowBMI = 18.5
  // ...plus every phase-3 threshold in 02 (windows, settle days, SE 0.15, 30 % disrupted,
  // 10/4 usable days, 35 % expenditure check, 7700 kcal/kg, 1100 factor, S 100...250 step 50,
  // option sizes 350/250, 21 days between changes, 56-day learning, 45-min cue, 70 %/6
  // permanence, 2 notifications a day, quiet hours 22-8).
}

public struct TargetValues: Sendable, Hashable, Codable {
  public var calories, caloriesMin, caloriesMax: Double
  public var protein, proteinMin, proteinMax: Double
  public var fat, fatMin, fatMax: Double
  public var carbs: Double { get }        // Nutrition.carbsTarget
  public var carbsMin: Double { get }     // carbs * (1 - 0.15)
  public var carbsMax: Double { get }     // carbs * (1 + 0.15)
  public static let prototypeDefaults: TargetValues   // 3200 (3100-3400), 155 (150-160), 95 (80-110)
}

public enum Nutrition {
  public enum Error: Swift.Error { case negativeQuantity, nonFinite }
  static func scaleFactor(basis: FoodBasis, quantity: Double) throws -> Double
  static func macros(perBasis: Macros, basis: FoodBasis, quantity: Double) throws -> Macros
  static func carbsTarget(calories: Double, protein: Double, fat: Double) -> Double  // max(0,(cal-4P-9F)/4)
  static func rangeStatus(value: Double, low: Double, high: Double) -> RangeStatus   // close = within 10 % of span outside
  static func atwaterKcal(_ m: Macros) -> Double                                     // 4P + 4C + 9F
}

public enum Rounding {
  static func halfUp(_ value: Double, toNearest step: Double) -> Double
}

public struct WeightPoint: Sendable, Hashable, Codable { public var day: DayKey; public var kg: Double }
public struct RateEstimate: Sendable, Hashable {
  public var kgPerWeek: Double; public var standardError: Double?
  public var windowStart: DayKey; public var windowEnd: DayKey
  public var pointCount: Int; public var spanDays: Int
}
public enum WeightMath {
  static func slope(xs: [Double], ys: [Double]) -> Double                // prototype linregress; 0 if undetermined
  static func slopeStandardError(xs: [Double], ys: [Double]) -> Double?  // nil when n < 3 or undetermined
  static func weeklyRate(_ points: [WeightPoint]) -> Double              // slope over day numbers * 7
  static func smoothedTrend(_ points: [WeightPoint], alpha: Double = 0.1) -> [WeightPoint]
      // trend starts at the first weight; per point: trend += (1 - (1-alpha)^gapDays) * (w - trend)
  static func suspiciousDays(_ points: [WeightPoint], thresholdKg: Double = 2.5) -> Set<DayKey>
      // > threshold from the median of up to 3 weigh-ins before and 3 after within 14 days;
      // needs at least 2 neighbours
  static func earlyEstimate(_ points: [WeightPoint], today: DayKey, config: CoachConfig = .default) -> RateEstimate?
      // prototype rule: points in today-13...today, >= 2 points, span >= 5 days
}

public struct BodyInputs: Sendable, Hashable {
  public var weightKg: Double; public var heightCm: Double; public var age: Int
  public var sex: SexOption; public var activity: ActivityLevel; public var experience: TrainingExperience
}
public struct TargetProposal: Sendable, Hashable, Codable {
  public var values: TargetValues
  public var bandMode: BandMode; public var bandMin: Double; public var bandMax: Double
  public var bmr: Double; public var maintenance: Double
  public var suggestPercentBand: Bool         // advanced: mention the percent band in one line
}
public enum StartingTargets {
  static func bmr(weightKg: Double, heightCm: Double, age: Int, sex: SexOption) -> Double
  static func maintenance(bmr: Double, activity: ActivityLevel) -> Double
  static func propose(_ inputs: BodyInputs, bandMode: BandMode = .kgPerWeek, config: CoachConfig = .default) -> TargetProposal
      // calories rounded half-up to 50; protein and fat rounded to whole grams
}
public enum Band {
  /// The band in kg/week for the current body weight (percent mode converts).
  static func kgPerWeek(mode: BandMode, min: Double, max: Double, bodyWeightKg: Double) -> ClosedRange<Double>
}

public struct FuelStatus: Sendable, Hashable {
  public var kcalToGo: Double          // max(0, target - eaten)
  public var progress: Double          // eaten / target, clamped 0...1
  public var reachedTarget: Bool       // eaten >= target calories
  public var overMax: Bool             // eaten > caloriesMax (stated neutrally)
  public var proteinToGo: Double       // max(0, protein target - eaten)
  public var calories: RangeStatus; public var protein: RangeStatus
  public var carbs: RangeStatus; public var fat: RangeStatus
}
public enum Fuel { static func status(eaten: Macros, targets: TargetValues) -> FuelStatus }

public struct DaySummary: Sendable, Hashable {
  public var day: DayKey; public var macros: Macros; public var entryCount: Int
  public var completion: DayCompletion; public var tags: Set<DayTagKind>
}
public enum DayRules {
  static func isPresumedComplete(_ s: DaySummary, caloriesTarget: Double, config: CoachConfig = .default) -> Bool
  static func isComplete(_ s: DaySummary, caloriesTarget: Double, config: CoachConfig = .default) -> Bool
      // confirmed complete, or presumed complete and not marked partial
  static func isNeutral(_ s: DaySummary) -> Bool   // sick or travelling tag
}

public enum RhythmDayState: String, Sendable { case counted, neutral, open, future }
public struct RhythmWeek: Sendable, Hashable {
  public var start: DayKey; public var end: DayKey
  public var days: [(day: DayKey, state: RhythmDayState)]   // 7 items (make it Hashable via a struct)
  public var countedDays: Int; public var goal: Int; public var effectiveGoal: Int; public var reached: Bool
}
public enum Rhythm {
  /// The 7-day week that ends on the check-in weekday and contains `day`.
  static func week(containing day: DayKey, checkInWeekday: Int) -> ClosedRange<DayKey>
  static func week(today: DayKey, summaries: [DayKey: DaySummary], caloriesTarget: (DayKey) -> Double,
                   goal: Int, checkInWeekday: Int, config: CoachConfig = .default) -> RhythmWeek
  static func weeksOnRhythm(through today: DayKey, summaries: [DayKey: DaySummary],
                            caloriesTarget: (DayKey) -> Double, goal: Int, checkInWeekday: Int,
                            config: CoachConfig = .default) -> Int
      // completed past weeks whose counted days reached the effective goal
}

public enum RecipeMath {
  static func total(_ items: [Macros]) -> Macros
  static func perHundredGrams(total: Macros, cookedGrams: Double) -> Macros
  static func perServing(total: Macros, servings: Double) -> Macros
}

public enum Units {
  static func pounds(fromKg kg: Double) -> Double
  static func kg(fromPounds lb: Double) -> Double
  static func feetInches(fromCm cm: Double) -> (feet: Int, inches: Double)
  static func cm(feet: Int, inches: Double) -> Double
}

public struct SafetyState: Sendable, Hashable {
  public var isAdult: Bool; public var screening: ScreeningAnswer; public var coachingPaused: Bool
  public var targetsVisible: Bool { get }          // adults only
  public var coachVisible: Bool { get }            // adults only (paused hides prompts, keeps logging)
  public var targetChangesAllowed: Bool { get }    // adult, screening != yes, not paused
  public var waistAllowed: Bool { get }            // adult, screening != yes
}
public enum DoctorPrompt: String, Sendable, CaseIterable { case lowBMI, medicalCondition, unplannedLoss, fastGain }
public enum Safety {
  /// Conservative: the youngest the person can be (birth year only). 0 = unknown -> 0.
  static func minimumAge(birthYear: Int, today: DayKey) -> Int    // today.year - birthYear - 1
  static func isAdult(birthYear: Int, today: DayKey, config: CoachConfig = .default) -> Bool
  static func bmi(weightKg: Double, heightCm: Double) -> Double?
  static func onboardingPrompts(bmi: Double?, medicalCondition: Bool, config: CoachConfig = .default) -> [DoctorPrompt]
}
```

## GainData (SwiftData, `@MainActor` services)

```swift
public enum StoreChange: Sendable, Hashable {
  case foodLog(DayKey), weighIn(DayKey), dayStatus(DayKey), dayTags(DayKey)
  case targets, library, profile, bulk
}
@MainActor public protocol StoreChangeSink: AnyObject { func storeDidChange(_ change: StoreChange) }

/// Cross-process "the store changed" signal (Darwin notification), for widget/intent writes.
public enum CrossProcessSignal {
  public static let name: String
  public static func post()
  @MainActor public static func observe(_ handler: @escaping @MainActor () -> Void) -> AnyObject  // token; release to stop
}

public enum LogError: Error, Equatable {
  case invalidQuantity, invalidMultiplier, invalidMacros, invalidWeight, sameDay, notFound
}
public struct LogEntrySnapshot: Sendable, Hashable, Codable { /* every LogEntry field + foodUUID */ }
public enum WeighInOutcome {
  case inserted(WeighIn)
  case replaced(WeighIn, previousKg: Double, previousMeasuredAt: Date)
  case keptExisting(WeighIn)         // e.g. a Health sample later than the day's earliest, or manual wins
}

@MainActor public final class LogService {
  public init(context: ModelContext, clock: any GainClock = SystemClock(), calendar: Calendar = .current,
              sink: (any StoreChangeSink)? = nil)
  public var context: ModelContext { get }
  public func today() -> DayKey                        // uses Profile.dayStartHour
  @discardableResult public func logFood(_ food: Food, quantity: Double, on day: DayKey, entryID: UUID = UUID(),
      meal: Meal? = nil, batchID: UUID? = nil, source: EntrySource = .app) throws -> LogEntry
  @discardableResult public func logMeal(_ meal: Meal, multiplier: Double = 1, quantityOverrides: [UUID: Double] = [:],
      on day: DayKey, batchID: UUID = UUID(), source: EntrySource = .app) throws -> [LogEntry]
      // overrides keyed by MealComponent.uuid are final quantities (not multiplied); 0 skips it
  @discardableResult public func quickAdd(name: String, macros: Macros, on day: DayKey, entryID: UUID = UUID(),
      source: EntrySource = .app) throws -> LogEntry   // isEstimate = true, no food
  public func updateQuantity(entryID: UUID, to quantity: Double) throws   // scales the snapshot proportionally
  public func updateEstimate(entryID: UUID, name: String, macros: Macros) throws
  @discardableResult public func deleteEntries(_ ids: [UUID]) throws -> [LogEntrySnapshot]
  public func restore(_ snapshots: [LogEntrySnapshot]) throws               // undo; idempotent by UUID
  @discardableResult public func undoBatch(_ batchID: UUID) throws -> [LogEntrySnapshot]
  @discardableResult public func copyDay(from: DayKey, to: DayKey, batchID: UUID = UUID()) throws -> [LogEntry]
  @discardableResult public func copyEntries(_ ids: [UUID], to day: DayKey, batchID: UUID = UUID()) throws -> [LogEntry]
  public func setCompletion(_ completion: DayCompletion, on day: DayKey) throws
  public func setTag(_ kind: DayTagKind, on day: DayKey, enabled: Bool) throws
  @discardableResult public func recordWeighIn(kg: Double, on day: DayKey, measuredAt: Date,
      source: WeighInSource = .manual, id: UUID = UUID()) throws -> WeighInOutcome
  public func deleteWeighIn(on day: DayKey) throws
}

@MainActor public struct ProfileRepository {
  public init(context: ModelContext)
  public func current() -> Profile?
  @discardableResult public func ensure() throws -> Profile   // creates if missing; keeps the oldest if duplicated
}
extension TargetSet { public var values: TargetValues { get } }
@MainActor public struct TargetRepository {
  public init(context: ModelContext)
  public func active(on day: DayKey) -> TargetSet?            // newest effectiveDayKey <= day, then newest createdAt
  public func history() -> [TargetSet]                        // newest first
  @discardableResult public func apply(_ values: TargetValues, bandMode: BandMode, bandMin: Double, bandMax: Double,
      effective day: DayKey, source: TargetSource, reason: String, importKey: String? = nil) throws -> TargetSet
}
@MainActor public struct FoodRepository {
  public init(context: ModelContext)
  public func all(includeArchived: Bool = false) -> [Food]    // by name
  public func search(_ query: String) -> [Food]               // case/diacritic-insensitive contains
  public func recents(limit: Int = 10) -> [Food]
  public func favourites() -> [Food]
  public func food(uuid: UUID) -> Food?
  @discardableResult public func create(name: String, macros: Macros, basis: FoodBasis, unitName: String,
      gramsPerUnit: Double? = nil, origin: FoodOrigin = .user) throws -> Food   // validates, trims, unique name
  public func save() throws
  public func remove(_ food: Food) throws   // archives if used by a meal or recipe, else deletes; history untouched
}
@MainActor public struct MealRepository {
  public init(context: ModelContext)
  public func all(includeArchived: Bool = false) -> [Meal]    // by sortOrder
  public func meal(uuid: UUID) -> Meal?
  @discardableResult public func create(name: String, components: [(Food, Double)]) throws -> Meal
  public func setComponents(_ meal: Meal, _ components: [(Food, Double)]) throws
  public func remove(_ meal: Meal) throws
  public func macros(of meal: Meal, multiplier: Double = 1) -> Macros
  public func loggedMealIDs(on day: DayKey) -> Set<UUID>
}
@MainActor public struct RecipeRepository {
  public init(context: ModelContext)
  @discardableResult public func save(name: String, ingredients: [(Food, Double)], cookedGrams: Double?,
      servings: Double?, existing: BatchRecipe? = nil) throws -> BatchRecipe   // creates/updates resultFood
  public func all() -> [BatchRecipe]
}
@MainActor public struct JournalRepository {
  public init(context: ModelContext)
  public func entries(on day: DayKey) -> [LogEntry]           // by loggedAt
  public func totals(on day: DayKey) -> Macros
  public func summaries(from: DayKey, through: DayKey) -> [DayKey: DaySummary]   // aggregates by day
  public func completion(on day: DayKey) -> DayCompletion
  public func tags(on day: DayKey) -> Set<DayTagKind>
}
@MainActor public struct WeighInRepository {
  public init(context: ModelContext)
  public func weighIn(on day: DayKey) -> WeighIn?
  public func all(from: DayKey, through: DayKey) -> [WeighIn]
  public func latest() -> WeighIn?
  public func points(from: DayKey, through: DayKey) -> [WeightPoint]
}
public struct SeedFood: Sendable { /* name, macros, basis, unitName, gramsPerUnit, isLiquid, isTopper, maxPortion, categories */ }
public enum Seeder {
  public static let foods: [SeedFood]
  public static let meals: [(name: String, components: [(food: String, quantity: Double)])]
  @MainActor @discardableResult public static func seedIfEmpty(_ context: ModelContext) throws -> Bool
  @MainActor public static func addStarterMeals(_ context: ModelContext) throws   // idempotent by name
}
public enum Deduplicator { @MainActor public static func run(_ context: ModelContext) throws -> Int }

// Import, export, backup
public struct CLIDatabase: Sendable { /* schemaVersion, foods, meals, components, logEntries, weights, settings */ }
public struct CLIImportPreview: Sendable, Hashable {
  public var schemaVersion: Int; public var foods: Int; public var newFoods: Int; public var meals: Int
  public var logEntries: Int; public var newLogEntries: Int; public var weighIns: Int; public var newWeighIns: Int
  public var firstDay: DayKey?; public var lastDay: DayKey?; public var targets: TargetValues?
}
public enum CLIImporter {
  public static func read(url: URL) throws -> CLIDatabase     // SQLite3, read-only, immutable: never writes
  @MainActor public static func preview(_ db: CLIDatabase, context: ModelContext) throws -> CLIImportPreview
  @MainActor public static func apply(_ db: CLIDatabase, context: ModelContext, calendar: Calendar,
      today: DayKey) throws -> CLIImportPreview                // counts actually written; idempotent
}
public struct ExportDocument: Codable, Sendable { public static let currentVersion: Int; public var version: Int /* ... */ }
public enum Exporter {
  @MainActor public static func document(_ context: ModelContext, exportedAt: Date) throws -> ExportDocument
  public static func json(_ document: ExportDocument) throws -> Data   // sorted keys, ISO 8601 dates
  @MainActor public static func logEntriesCSV(_ context: ModelContext) throws -> String
  @MainActor public static func weighInsCSV(_ context: ModelContext) throws -> String
}
public protocol BackupFolderAccess: Sendable {
  func bookmark(for url: URL) throws -> Data
  func resolve(_ bookmark: Data) throws -> (url: URL, isStale: Bool)
  func withAccess<T>(to url: URL, _ body: (URL) throws -> T) throws -> T
}
public enum BackupReason: String, Sendable { case weekly, beforeImport, beforeRestore, beforeTargetChange, manual }
public enum BackupOutcome: Sendable, Equatable { case written(fileName: String), notDue, noFolder, needsFolderAgain, failed(String) }
@MainActor public final class BackupService {
  public static let keepCount = 8
  public init(context: ModelContext, clock: any GainClock = SystemClock(), calendar: Calendar = .current,
              access: any BackupFolderAccess = SecurityScopedFolderAccess())
  public func setFolder(_ url: URL) throws
  public func state() -> BackupState?
  @discardableResult public func backupIfDue() -> BackupOutcome        // weekly
  @discardableResult public func backup(reason: BackupReason) -> BackupOutcome
}

#if DEBUG
public enum DebugPersona: String, CaseIterable, Sendable { /* phase 2 personas; phase 3 adds S1...S12 */ }
public enum SyntheticHistory {
  @MainActor public static func load(_ persona: DebugPersona, into context: ModelContext, today: DayKey,
      calendar: Calendar) throws
  @MainActor public static func eraseAll(_ context: ModelContext) throws
}
#endif
```

## Additions accepted after phase 1 implementation

- `LibraryError` (repository validation): `emptyName`, `duplicateName`, `invalidMacros`,
  `missingUnitName`, `invalidGramsPerUnit`, `invalidQuantity`, `noIngredients`, `invalidYield`,
  `invalidTargets`.
- `LogService.weightRangeKg`, `quickAddDefaultName`, `estimateUnitName`; `WeighInOutcome.weighIn`;
  `LogEntrySnapshot` initialisers and `macros`/`source`/`day`; `RecipeRepository.servingUnitName`;
  `public let context` on repositories; `DebugPersona.historyDays`.
- `CLIImportError` (`notADatabase`, `missingTables`, `unsupportedVersion`, `unreadable`, ...),
  `CLIDatabase.skippedRows`, `CLIImporter.unknownFoodName`, `CLIImporter.targetReason`,
  `ExportDocument.*Record`, `BackupService.intervalDays`. `CLIImportPreview.meals` counts meals
  the import creates.
- `SafetyState.coachPromptsAllowed`, `SafetyState.weightRateVerdictsVisible`;
  `Nutrition.rangeStatus(value:low:high:config:)`, `WeightMath.suspiciousDays(_:config:)`.
- GainUI: `GainColor`, `GainColor.onAccentFuel`, `GainFormat`, `FuelGauge`, `MacroLine`,
  `RangeStatusBadge`, `RhythmDots` with its own `RhythmDotState` (map from GainCore's
  `RhythmDayState`), `UndoToast`.
- App: `AppModel.logService`, `AppModel.storeRevision` (read it in views that compute from the
  store, so they recompute after any write), `AppModel.today()`, DEBUG
  `AppModel.loadPersona(_:)` and `setClockOffset(_:)`. `ToastCenter` from the environment:
  `toasts.showUndo(message) { ... }`.

## App (iOS target, `ios/App/`)

Shell (owned by the shell agent): `MuscleTrackApp`, `AppModel` (container, `LogService`,
clock, sink, cross-process refresh), `RootView` (onboarding gate, four tabs, Log accessory,
Settings sheet). Feature screens live in `App/Features/<Feature>/` with these entry points,
which the shell references and feature agents replace:

| Entry point | File |
|---|---|
| `OnboardingFlow(onFinish: () -> Void)` | `Features/Onboarding/OnboardingFlow.swift` |
| `TodayScreen()` | `Features/Today/TodayScreen.swift` |
| `LogSheet()` | `Features/Log/LogSheet.swift` |
| `ProgressScreen()` | `Features/Progress/ProgressScreen.swift` |
| `CoachScreen()` | `Features/Coach/CoachScreen.swift` (placeholder until phase 3) |
| `FoodScreen()` | `Features/Food/FoodScreen.swift` |
| `WeighInSheet()` | `Features/Weight/WeighInSheet.swift` |
| `SettingsScreen()` | `Features/Settings/SettingsScreen.swift` |
| `DebugMenu()` (DEBUG only) | `Features/Debug/DebugMenu.swift` |

`AppModel` is injected with `.environment(appModel)`; features read services from it.

UI-test launch arguments (handled by the shell): `-ui-testing` (in-memory store, no
animations), `-skip-onboarding` (adult profile and prototype targets), `-persona <raw>`
(DEBUG: load a synthetic history), `-today <yyyy-MM-dd>` (DEBUG: fixed clock at 12:00 local),
`-toast-seconds <n>` (DEBUG: how long Undo toasts stay),
`-tab <today|progress|coach|food>` and `-sheet <log|settings>` (DEBUG: initial tab and shell
sheet, for screenshots).

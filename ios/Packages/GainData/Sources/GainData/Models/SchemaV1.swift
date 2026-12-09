import Foundation
import GainCore
import SwiftData

// Data model, version 1.
//
// CloudKit-compatible from the first commit (04-architecture.md): no unique attributes, every
// property optional or defaulted, every relationship optional with an inverse, no `.deny`
// delete rules. Enums are stored as `String` raw values (see the `GainCore` vocabulary) with
// typed accessors. Every dated record carries a denormalised `dayKey` (`yyyy-MM-dd`).
// Uniqueness (one profile, one weigh-in per day, one status per day, idempotent UUIDs) is
// enforced in code by the services and a de-duplication pass.

public enum SchemaV1: VersionedSchema {
  public static let versionIdentifier = Schema.Version(1, 0, 0)

  public static var models: [any PersistentModel.Type] {
    [
      Profile.self, TargetSet.self, Food.self, Meal.self, MealComponent.self, BatchRecipe.self,
      RecipeIngredient.self, LogEntry.self, DayStatus.self, DayTag.self, WeighIn.self,
      BodyMeasurement.self, Lift.self, LiftSet.self, CheckIn.self, Plan.self, PlanOccasion.self,
      BackupState.self, ImportRecord.self,
    ]
  }

  // MARK: Profile

  @Model
  public final class Profile {
    public var uuid: UUID = UUID()
    public var createdAt: Date = Date.distantPast
    /// 0 means not answered.
    public var birthYear: Int = 0
    public var sexRaw: String = SexOption.preferNotToSay.rawValue
    public var heightCm: Double = 0
    public var activityRaw: String = ActivityLevel.light.rawValue
    public var experienceRaw: String = TrainingExperience.novice.rawValue
    public var unitSystemRaw: String = UnitSystem.metric.rawValue
    /// Weekly rhythm goal, 3...7 days (02 §9).
    public var rhythmGoal: Int = 5
    /// Calendar weekday of the check-in, 1 = Sunday.
    public var checkInWeekday: Int = 1
    /// Hour a day starts, 0...4, for late eaters.
    public var dayStartHour: Int = 0
    public var cycleMode: Bool = false
    /// Exclusion categories such as "dairy" ("never suggest").
    public var exclusions: [String] = []
    public var numbersLight: Bool = false
    public var hideLockScreenNumbers: Bool = false
    public var screeningRaw: String = ScreeningAnswer.unanswered.rawValue
    public var medicalConditionReported: Bool = false
    public var coachingPaused: Bool = false
    public var waistOptIn: Bool = false
    public var quietHoursStart: Int = 22
    public var quietHoursEnd: Int = 8
    /// The day coaching started: the first settle event (02 §3.2). Nil until targets exist.
    public var coachingStartDayKey: String? = nil
    public var onboardingCompletedAt: Date? = nil
    public var disclaimerSeenAt: Date? = nil
    /// Dismissed doctor prompts, by prompt identifier, so a dismissed prompt stays dismissed.
    public var dismissedPrompts: [String] = []
    /// Highest "weeks on rhythm" ever shown. The count only ever goes up (02 §9), even if
    /// entries are later deleted.
    public var rhythmWeeksHighWater: Int = 0

    public init() {
      self.createdAt = Date()
    }

    public var sex: SexOption {
      get { SexOption(rawValue: sexRaw) ?? .preferNotToSay }
      set { sexRaw = newValue.rawValue }
    }
    public var activity: ActivityLevel {
      get { ActivityLevel(rawValue: activityRaw) ?? .light }
      set { activityRaw = newValue.rawValue }
    }
    public var experience: TrainingExperience {
      get { TrainingExperience(rawValue: experienceRaw) ?? .novice }
      set { experienceRaw = newValue.rawValue }
    }
    public var unitSystem: UnitSystem {
      get { UnitSystem(rawValue: unitSystemRaw) ?? .metric }
      set { unitSystemRaw = newValue.rawValue }
    }
    public var screening: ScreeningAnswer {
      get { ScreeningAnswer(rawValue: screeningRaw) ?? .unanswered }
      set { screeningRaw = newValue.rawValue }
    }
  }

  // MARK: Targets

  /// A set of targets effective from a day. The newest effective set on or before a day applies.
  /// Target sets are never edited in place; a change inserts a new one (history).
  @Model
  public final class TargetSet {
    public var uuid: UUID = UUID()
    public var effectiveDayKey: String = ""
    public var createdAt: Date = Date.distantPast
    public var calories: Double = 0
    public var caloriesMin: Double = 0
    public var caloriesMax: Double = 0
    public var protein: Double = 0
    public var proteinMin: Double = 0
    public var proteinMax: Double = 0
    public var fat: Double = 0
    public var fatMin: Double = 0
    public var fatMax: Double = 0
    public var bandModeRaw: String = BandMode.kgPerWeek.rawValue
    public var bandMin: Double = 0.25
    public var bandMax: Double = 0.50
    public var sourceRaw: String = TargetSource.manual.rawValue
    public var reason: String = ""
    /// Coach verdict raw value when `source == .coach`.
    public var verdictRaw: String? = nil
    /// JSON snapshot of the inputs that produced this set (coach changes).
    public var inputsJSON: Data? = nil
    /// Stable key for imported records, so importing twice creates no duplicates.
    public var importKey: String? = nil

    public init(effectiveDayKey: String, createdAt: Date = Date()) {
      self.effectiveDayKey = effectiveDayKey
      self.createdAt = createdAt
    }

    public var bandMode: BandMode {
      get { BandMode(rawValue: bandModeRaw) ?? .kgPerWeek }
      set { bandModeRaw = newValue.rawValue }
    }
    public var source: TargetSource {
      get { TargetSource(rawValue: sourceRaw) ?? .manual }
      set { sourceRaw = newValue.rawValue }
    }
  }

  // MARK: Foods and meals

  @Model
  public final class Food {
    public var uuid: UUID = UUID()
    public var name: String = ""
    public var kcal: Double = 0
    public var protein: Double = 0
    public var carbs: Double = 0
    public var fat: Double = 0
    public var basisRaw: String = FoodBasis.per100g.rawValue
    /// "g" for per-100 g foods; "egg", "slice", "tbsp" for unit foods.
    public var unitName: String = "g"
    public var gramsPerUnit: Double? = nil
    public var barcode: String? = nil
    public var originRaw: String = FoodOrigin.user.rawValue
    public var isLiquid: Bool = false
    public var isTopper: Bool = false
    /// Largest practical single add-on portion, in the food's quantity unit.
    public var maxPortion: Double? = nil
    public var neverSuggest: Bool = false
    /// Exclusion categories this food belongs to, such as "dairy".
    public var categories: [String] = []
    public var price: Double? = nil
    /// Quantity (in the food's unit) that `price` buys.
    public var priceQuantity: Double? = nil
    public var archived: Bool = false
    public var favourite: Bool = false
    public var createdAt: Date = Date.distantPast
    public var lastUsedAt: Date? = nil
    /// Last logged quantity, used to preselect the amount (03 Log sheet).
    public var lastQuantity: Double? = nil
    public var importKey: String? = nil

    @Relationship(deleteRule: .nullify, inverse: \MealComponent.food)
    public var mealComponents: [MealComponent]? = []
    @Relationship(deleteRule: .nullify, inverse: \RecipeIngredient.food)
    public var recipeIngredients: [RecipeIngredient]? = []
    @Relationship(deleteRule: .nullify, inverse: \LogEntry.food)
    public var logEntries: [LogEntry]? = []
    @Relationship(deleteRule: .nullify, inverse: \BatchRecipe.resultFood)
    public var sourceRecipe: BatchRecipe? = nil

    public init(
      name: String, kcal: Double, protein: Double, carbs: Double, fat: Double,
      basis: FoodBasis, unitName: String, origin: FoodOrigin = .user
    ) {
      self.name = name
      self.kcal = kcal
      self.protein = protein
      self.carbs = carbs
      self.fat = fat
      self.basisRaw = basis.rawValue
      self.unitName = unitName
      self.originRaw = origin.rawValue
      self.createdAt = Date()
    }

    public var basis: FoodBasis {
      get { FoodBasis(rawValue: basisRaw) ?? .per100g }
      set { basisRaw = newValue.rawValue }
    }
    public var origin: FoodOrigin {
      get { FoodOrigin(rawValue: originRaw) ?? .user }
      set { originRaw = newValue.rawValue }
    }
    /// Macros per basis (per 100 g or per unit).
    public var macrosPerBasis: Macros {
      Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat)
    }
  }

  @Model
  public final class Meal {
    public var uuid: UUID = UUID()
    public var name: String = ""
    public var sortOrder: Int = 0
    public var archived: Bool = false
    public var isStarter: Bool = false
    public var createdAt: Date = Date.distantPast
    public var importKey: String? = nil
    @Relationship(deleteRule: .cascade, inverse: \MealComponent.meal)
    public var components: [MealComponent]? = []

    public init(name: String, sortOrder: Int = 0) {
      self.name = name
      self.sortOrder = sortOrder
      self.createdAt = Date()
    }

    /// Components in display order.
    public var orderedComponents: [MealComponent] {
      (components ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }
  }

  @Model
  public final class MealComponent {
    public var uuid: UUID = UUID()
    public var quantity: Double = 0
    public var sortOrder: Int = 0
    public var food: Food? = nil
    public var meal: Meal? = nil

    public init(food: Food?, quantity: Double, sortOrder: Int = 0) {
      self.food = food
      self.quantity = quantity
      self.sortOrder = sortOrder
    }
  }

  /// A batch-cooked recipe that produces a per-100 g or per-serving food (F07).
  @Model
  public final class BatchRecipe {
    public var uuid: UUID = UUID()
    public var name: String = ""
    /// Cooked total weight in grams; produces a per-100 g food.
    public var cookedGrams: Double? = nil
    /// Number of servings; produces a per-serving (unit) food. Used when `cookedGrams` is nil.
    public var servings: Double? = nil
    public var createdAt: Date = Date.distantPast
    public var updatedAt: Date = Date.distantPast
    @Relationship(deleteRule: .cascade, inverse: \RecipeIngredient.recipe)
    public var ingredients: [RecipeIngredient]? = []
    public var resultFood: Food? = nil

    public init(name: String) {
      self.name = name
      self.createdAt = Date()
      self.updatedAt = self.createdAt
    }
  }

  @Model
  public final class RecipeIngredient {
    public var uuid: UUID = UUID()
    public var quantity: Double = 0
    public var sortOrder: Int = 0
    public var food: Food? = nil
    public var recipe: BatchRecipe? = nil

    public init(food: Food?, quantity: Double, sortOrder: Int = 0) {
      self.food = food
      self.quantity = quantity
      self.sortOrder = sortOrder
    }
  }

  // MARK: Food log

  /// A logged food. Stores a snapshot of name, unit and macros, so editing or deleting the food
  /// later never rewrites history (F05, F06).
  @Model
  public final class LogEntry {
    public var uuid: UUID = UUID()
    public var dayKey: String = ""
    public var loggedAt: Date = Date.distantPast
    public var timeZoneID: String = ""
    public var food: Food? = nil
    public var foodName: String = ""
    public var unitName: String = "g"
    public var quantity: Double = 0
    public var kcal: Double = 0
    public var protein: Double = 0
    public var carbs: Double = 0
    public var fat: Double = 0
    /// The saved meal this entry was logged from, if any.
    public var mealID: UUID? = nil
    public var mealName: String? = nil
    /// Entries written by one action (a meal, a copied day) share a batch ID, for undo and
    /// idempotency.
    public var batchID: UUID? = nil
    /// Quick add and other approximate entries (F24).
    public var isEstimate: Bool = false
    public var sourceRaw: String = EntrySource.app.rawValue
    public var importKey: String? = nil

    public init(uuid: UUID = UUID(), dayKey: String, loggedAt: Date, timeZoneID: String) {
      self.uuid = uuid
      self.dayKey = dayKey
      self.loggedAt = loggedAt
      self.timeZoneID = timeZoneID
    }

    public var macros: Macros {
      get { Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat) }
      set {
        kcal = newValue.kcal
        protein = newValue.protein
        carbs = newValue.carbs
        fat = newValue.fat
      }
    }
    public var source: EntrySource {
      get { EntrySource(rawValue: sourceRaw) ?? .app }
      set { sourceRaw = newValue.rawValue }
    }
  }

  /// Whether a day's log is complete. At most one per day (enforced in code).
  @Model
  public final class DayStatus {
    public var dayKey: String = ""
    public var completionRaw: String = DayCompletion.unknown.rawValue
    public var updatedAt: Date = Date.distantPast

    public init(dayKey: String, completion: DayCompletion, updatedAt: Date = Date()) {
      self.dayKey = dayKey
      self.completionRaw = completion.rawValue
      self.updatedAt = updatedAt
    }

    public var completion: DayCompletion {
      get { DayCompletion(rawValue: completionRaw) ?? .unknown }
      set { completionRaw = newValue.rawValue }
    }
  }

  @Model
  public final class DayTag {
    public var uuid: UUID = UUID()
    public var dayKey: String = ""
    public var kindRaw: String = DayTagKind.sick.rawValue
    public var createdAt: Date = Date.distantPast

    public init(dayKey: String, kind: DayTagKind, createdAt: Date = Date()) {
      self.dayKey = dayKey
      self.kindRaw = kind.rawValue
      self.createdAt = createdAt
    }

    public var kind: DayTagKind {
      get { DayTagKind(rawValue: kindRaw) ?? .sick }
      set { kindRaw = newValue.rawValue }
    }
  }

  // MARK: Body

  /// One weigh-in per day (enforced in code; 02 §3.1).
  @Model
  public final class WeighIn {
    public var uuid: UUID = UUID()
    public var dayKey: String = ""
    public var measuredAt: Date = Date.distantPast
    public var kg: Double = 0
    public var sourceRaw: String = WeighInSource.manual.rawValue
    /// HealthKit sample UUID, when read from Health.
    public var healthSampleID: String? = nil
    public var importKey: String? = nil

    public init(
      uuid: UUID = UUID(), dayKey: String, measuredAt: Date, kg: Double, source: WeighInSource
    ) {
      self.uuid = uuid
      self.dayKey = dayKey
      self.measuredAt = measuredAt
      self.kg = kg
      self.sourceRaw = source.rawValue
    }

    public var source: WeighInSource {
      get { WeighInSource(rawValue: sourceRaw) ?? .manual }
      set { sourceRaw = newValue.rawValue }
    }
  }

  /// Opt-in waist measurement (F27, phase 4).
  @Model
  public final class BodyMeasurement {
    public var uuid: UUID = UUID()
    public var dayKey: String = ""
    public var waistCm: Double = 0
    public var measuredAt: Date = Date.distantPast

    public init(dayKey: String, waistCm: Double, measuredAt: Date = Date()) {
      self.dayKey = dayKey
      self.waistCm = waistCm
      self.measuredAt = measuredAt
    }
  }

  // MARK: Strength (phase 4)

  @Model
  public final class Lift {
    public var uuid: UUID = UUID()
    public var name: String = ""
    public var sortOrder: Int = 0
    public var archived: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \LiftSet.lift)
    public var sets: [LiftSet]? = []

    public init(name: String, sortOrder: Int = 0) {
      self.name = name
      self.sortOrder = sortOrder
    }
  }

  @Model
  public final class LiftSet {
    public var uuid: UUID = UUID()
    public var dayKey: String = ""
    public var loggedAt: Date = Date.distantPast
    public var kg: Double = 0
    public var reps: Int = 0
    public var lift: Lift? = nil

    public init(uuid: UUID = UUID(), dayKey: String, kg: Double, reps: Int, loggedAt: Date = Date())
    {
      self.uuid = uuid
      self.dayKey = dayKey
      self.kg = kg
      self.reps = reps
      self.loggedAt = loggedAt
    }
  }

  // MARK: Coach (phase 3)

  @Model
  public final class CheckIn {
    public var uuid: UUID = UUID()
    public var dayKey: String = ""
    public var createdAt: Date = Date.distantPast
    public var verdictRaw: String = ""
    public var pendingRaw: String? = nil
    public var appetiteRaw: String? = nil
    public var inputsJSON: Data? = nil
    public var optionsJSON: Data? = nil
    public var chosenJSON: Data? = nil

    public init(dayKey: String, createdAt: Date = Date()) {
      self.dayKey = dayKey
      self.createdAt = createdAt
    }
  }

  @Model
  public final class Plan {
    public var uuid: UUID = UUID()
    public var createdAt: Date = Date.distantPast
    public var strategyRaw: String = ""
    public var itemsJSON: Data? = nil
    public var cueKindRaw: String = ""
    public var cueMealID: UUID? = nil
    public var cueMinutes: Int? = nil
    public var latestMinutes: Int? = nil
    public var weekdays: [Int] = []
    public var stateRaw: String = "active"
    public var startDayKey: String = ""
    public var endDayKey: String? = nil
    @Relationship(deleteRule: .cascade, inverse: \PlanOccasion.plan)
    public var occasions: [PlanOccasion]? = []

    public init(startDayKey: String, createdAt: Date = Date()) {
      self.startDayKey = startDayKey
      self.createdAt = createdAt
    }
  }

  @Model
  public final class PlanOccasion {
    public var uuid: UUID = UUID()
    public var dayKey: String = ""
    public var outcomeRaw: String = ""
    public var plan: Plan? = nil

    public init(dayKey: String, outcomeRaw: String) {
      self.dayKey = dayKey
      self.outcomeRaw = outcomeRaw
    }
  }

  // MARK: Backup

  /// Automatic backup state (F25). At most one (enforced in code).
  @Model
  public final class BackupState {
    public var uuid: UUID = UUID()
    /// Security-scoped bookmark of the folder the user picked.
    public var folderBookmark: Data? = nil
    public var folderDisplayName: String? = nil
    public var lastBackupAt: Date? = nil
    public var lastAttemptAt: Date? = nil
    public var lastError: String? = nil

    public init() {}
  }

  // MARK: Import ledger

  /// One record per log entry or weigh-in a CLI import created (F22), keyed like the record's
  /// `importKey`. A later import skips these keys, so a record deleted in the app is not
  /// imported again.
  @Model
  public final class ImportRecord {
    public var key: String = ""
    public var importedAt: Date = Date.distantPast

    public init(key: String, importedAt: Date) {
      self.key = key
      self.importedAt = importedAt
    }
  }
}

// Unversioned names used throughout the app. Point these at the newest schema.
public typealias Profile = SchemaV1.Profile
public typealias TargetSet = SchemaV1.TargetSet
public typealias Food = SchemaV1.Food
public typealias Meal = SchemaV1.Meal
public typealias MealComponent = SchemaV1.MealComponent
public typealias BatchRecipe = SchemaV1.BatchRecipe
public typealias RecipeIngredient = SchemaV1.RecipeIngredient
public typealias LogEntry = SchemaV1.LogEntry
public typealias DayStatus = SchemaV1.DayStatus
public typealias DayTag = SchemaV1.DayTag
public typealias WeighIn = SchemaV1.WeighIn
public typealias BodyMeasurement = SchemaV1.BodyMeasurement
public typealias Lift = SchemaV1.Lift
public typealias LiftSet = SchemaV1.LiftSet
public typealias CheckIn = SchemaV1.CheckIn
public typealias ImportRecord = SchemaV1.ImportRecord
public typealias Plan = SchemaV1.Plan
public typealias PlanOccasion = SchemaV1.PlanOccasion
public typealias BackupState = SchemaV1.BackupState

public enum GainMigrationPlan: SchemaMigrationPlan {
  public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
  public static var stages: [MigrationStage] { [] }
}

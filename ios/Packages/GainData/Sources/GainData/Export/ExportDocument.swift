import Foundation

/// The complete, versioned JSON export (F12), also used for automatic backups (F25) and
/// restore (F23).
///
/// One array per SchemaV1 model. Record properties use the model's property names, so enums
/// appear as their stored raw strings (`basisRaw`); a to-one relationship `food` becomes the
/// related record's UUID, `foodID`; to-many relationships are implied by those IDs. `Data`
/// blobs are base64. Dates are ISO 8601 in UTC with milliseconds. `BackupState` is device
/// state (a folder bookmark) and is never exported.
public struct ExportDocument: Codable, Sendable, Hashable {
  public static let currentVersion = 1
  public static let appName = "MuscleTrack"

  public var version: Int
  public var exportedAt: Date
  public var app: String
  public var profiles: [ProfileRecord]
  public var targetSets: [TargetSetRecord]
  public var foods: [FoodRecord]
  public var meals: [MealRecord]
  public var mealComponents: [MealComponentRecord]
  public var batchRecipes: [BatchRecipeRecord]
  public var recipeIngredients: [RecipeIngredientRecord]
  public var logEntries: [LogEntryRecord]
  public var dayStatuses: [DayStatusRecord]
  public var dayTags: [DayTagRecord]
  public var weighIns: [WeighInRecord]
  public var bodyMeasurements: [BodyMeasurementRecord]
  public var lifts: [LiftRecord]
  public var liftSets: [LiftSetRecord]
  public var checkIns: [CheckInRecord]
  public var plans: [PlanRecord]
  public var planOccasions: [PlanOccasionRecord]

  public struct ProfileRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var createdAt: Date
    public var birthYear: Int
    public var sexRaw: String
    public var heightCm: Double
    public var activityRaw: String
    public var experienceRaw: String
    public var unitSystemRaw: String
    public var rhythmGoal: Int
    public var checkInWeekday: Int
    public var dayStartHour: Int
    public var cycleMode: Bool
    public var exclusions: [String]
    public var numbersLight: Bool
    public var hideLockScreenNumbers: Bool
    public var screeningRaw: String
    public var medicalConditionReported: Bool
    public var coachingPaused: Bool
    public var waistOptIn: Bool
    public var quietHoursStart: Int
    public var quietHoursEnd: Int
    public var coachingStartDayKey: String?
    public var onboardingCompletedAt: Date?
    public var disclaimerSeenAt: Date?
    public var dismissedPrompts: [String]
    public var rhythmWeeksHighWater: Int
  }

  public struct TargetSetRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var effectiveDayKey: String
    public var createdAt: Date
    public var calories: Double
    public var caloriesMin: Double
    public var caloriesMax: Double
    public var protein: Double
    public var proteinMin: Double
    public var proteinMax: Double
    public var fat: Double
    public var fatMin: Double
    public var fatMax: Double
    public var bandModeRaw: String
    public var bandMin: Double
    public var bandMax: Double
    public var sourceRaw: String
    public var reason: String
    public var verdictRaw: String?
    public var inputsJSON: Data?
    public var importKey: String?
  }

  public struct FoodRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var name: String
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var basisRaw: String
    public var unitName: String
    public var gramsPerUnit: Double?
    public var barcode: String?
    public var originRaw: String
    public var isLiquid: Bool
    public var isTopper: Bool
    public var maxPortion: Double?
    public var neverSuggest: Bool
    public var categories: [String]
    public var price: Double?
    public var priceQuantity: Double?
    public var archived: Bool
    public var favourite: Bool
    public var createdAt: Date
    public var lastUsedAt: Date?
    public var lastQuantity: Double?
    public var importKey: String?
  }

  public struct MealRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var name: String
    public var sortOrder: Int
    public var archived: Bool
    public var isStarter: Bool
    public var createdAt: Date
    public var importKey: String?
  }

  public struct MealComponentRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var quantity: Double
    public var sortOrder: Int
    public var foodID: UUID?
    public var mealID: UUID?
  }

  public struct BatchRecipeRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var name: String
    public var cookedGrams: Double?
    public var servings: Double?
    public var createdAt: Date
    public var updatedAt: Date
    public var resultFoodID: UUID?
  }

  public struct RecipeIngredientRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var quantity: Double
    public var sortOrder: Int
    public var foodID: UUID?
    public var recipeID: UUID?
  }

  public struct LogEntryRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var dayKey: String
    public var loggedAt: Date
    public var timeZoneID: String
    public var foodID: UUID?
    public var foodName: String
    public var unitName: String
    public var quantity: Double
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var mealID: UUID?
    public var mealName: String?
    public var batchID: UUID?
    public var isEstimate: Bool
    public var sourceRaw: String
    public var importKey: String?
  }

  public struct DayStatusRecord: Codable, Sendable, Hashable {
    public var dayKey: String
    public var completionRaw: String
    public var updatedAt: Date
  }

  public struct DayTagRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var dayKey: String
    public var kindRaw: String
    public var createdAt: Date
  }

  public struct WeighInRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var dayKey: String
    public var measuredAt: Date
    public var kg: Double
    public var sourceRaw: String
    public var healthSampleID: String?
    public var importKey: String?
  }

  public struct BodyMeasurementRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var dayKey: String
    public var waistCm: Double
    public var measuredAt: Date
  }

  public struct LiftRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var name: String
    public var sortOrder: Int
    public var archived: Bool
  }

  public struct LiftSetRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var dayKey: String
    public var loggedAt: Date
    public var kg: Double
    public var reps: Int
    public var liftID: UUID?
  }

  public struct CheckInRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var dayKey: String
    public var createdAt: Date
    public var verdictRaw: String
    public var pendingRaw: String?
    public var appetiteRaw: String?
    public var inputsJSON: Data?
    public var optionsJSON: Data?
    public var chosenJSON: Data?
  }

  public struct PlanRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var createdAt: Date
    public var strategyRaw: String
    public var itemsJSON: Data?
    public var cueKindRaw: String
    public var cueMealID: UUID?
    public var cueMinutes: Int?
    public var latestMinutes: Int?
    public var weekdays: [Int]
    public var stateRaw: String
    public var startDayKey: String
    public var endDayKey: String?
  }

  public struct PlanOccasionRecord: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var dayKey: String
    public var outcomeRaw: String
    public var planID: UUID?
  }
}

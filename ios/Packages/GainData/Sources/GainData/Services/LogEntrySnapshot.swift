import Foundation
import GainCore

/// A value copy of a `LogEntry`: every stored field plus the linked food's UUID. Returned by
/// deletes so they can be undone with `LogService.restore(_:)`.
public struct LogEntrySnapshot: Sendable, Hashable, Codable {
  public var uuid: UUID
  public var dayKey: String
  public var loggedAt: Date
  public var timeZoneID: String
  /// The linked food, relinked on restore if it still exists.
  public var foodUUID: UUID?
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

  public init(
    uuid: UUID, dayKey: String, loggedAt: Date, timeZoneID: String, foodUUID: UUID?,
    foodName: String, unitName: String, quantity: Double, kcal: Double, protein: Double,
    carbs: Double, fat: Double, mealID: UUID? = nil, mealName: String? = nil,
    batchID: UUID? = nil, isEstimate: Bool = false, sourceRaw: String = EntrySource.app.rawValue,
    importKey: String? = nil
  ) {
    self.uuid = uuid
    self.dayKey = dayKey
    self.loggedAt = loggedAt
    self.timeZoneID = timeZoneID
    self.foodUUID = foodUUID
    self.foodName = foodName
    self.unitName = unitName
    self.quantity = quantity
    self.kcal = kcal
    self.protein = protein
    self.carbs = carbs
    self.fat = fat
    self.mealID = mealID
    self.mealName = mealName
    self.batchID = batchID
    self.isEstimate = isEstimate
    self.sourceRaw = sourceRaw
    self.importKey = importKey
  }

  @MainActor
  public init(_ entry: LogEntry) {
    self.init(
      uuid: entry.uuid, dayKey: entry.dayKey, loggedAt: entry.loggedAt,
      timeZoneID: entry.timeZoneID, foodUUID: entry.food?.uuid, foodName: entry.foodName,
      unitName: entry.unitName, quantity: entry.quantity, kcal: entry.kcal,
      protein: entry.protein, carbs: entry.carbs, fat: entry.fat, mealID: entry.mealID,
      mealName: entry.mealName, batchID: entry.batchID, isEstimate: entry.isEstimate,
      sourceRaw: entry.sourceRaw, importKey: entry.importKey)
  }

  public var macros: Macros {
    Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat)
  }

  public var source: EntrySource {
    EntrySource(rawValue: sourceRaw) ?? .app
  }

  public var day: DayKey? {
    DayKey(dayKey)
  }
}

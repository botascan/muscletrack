import Foundation
import GainCore
import SwiftData

extension TargetSet {
  /// The nine stored target values (carbs are derived).
  public var values: TargetValues {
    TargetValues(
      calories: calories, caloriesMin: caloriesMin, caloriesMax: caloriesMax,
      protein: protein, proteinMin: proteinMin, proteinMax: proteinMax,
      fat: fat, fatMin: fatMin, fatMax: fatMax)
  }
}

/// Target history. A change inserts a new `TargetSet`; old sets are never edited, so Progress
/// can show every change with its reason.
@MainActor
public struct TargetRepository {
  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  /// The targets in force on `day`: the newest effective day on or before it, then the most
  /// recently created.
  public func active(on day: DayKey) -> TargetSet? {
    let key = day.rawValue
    var descriptor = FetchDescriptor<TargetSet>(
      predicate: #Predicate { $0.effectiveDayKey <= key },
      sortBy: [
        SortDescriptor(\.effectiveDayKey, order: .reverse),
        SortDescriptor(\.createdAt, order: .reverse),
      ])
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  /// Every target set, newest first (by effective day, then creation).
  public func history() -> [TargetSet] {
    let descriptor = FetchDescriptor<TargetSet>(sortBy: [
      SortDescriptor(\.effectiveDayKey, order: .reverse),
      SortDescriptor(\.createdAt, order: .reverse),
    ])
    return (try? context.fetch(descriptor)) ?? []
  }

  /// Inserts a new target set effective from `day`. With an `importKey` that already exists,
  /// returns that set and writes nothing.
  @discardableResult
  public func apply(
    _ values: TargetValues, bandMode: BandMode, bandMin: Double, bandMax: Double,
    effective day: DayKey, source: TargetSource, reason: String, importKey: String? = nil
  ) throws -> TargetSet {
    if let importKey {
      var descriptor = FetchDescriptor<TargetSet>(
        predicate: #Predicate { $0.importKey == importKey })
      descriptor.fetchLimit = 1
      if let existing = try context.fetch(descriptor).first { return existing }
    }
    let numbers = [
      values.calories, values.caloriesMin, values.caloriesMax, values.protein, values.proteinMin,
      values.proteinMax, values.fat, values.fatMin, values.fatMax, bandMin, bandMax,
    ]
    guard numbers.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
      throw LibraryError.invalidTargets
    }
    let set = TargetSet(effectiveDayKey: day.rawValue, createdAt: nextCreatedAt())
    set.calories = values.calories
    set.caloriesMin = values.caloriesMin
    set.caloriesMax = values.caloriesMax
    set.protein = values.protein
    set.proteinMin = values.proteinMin
    set.proteinMax = values.proteinMax
    set.fat = values.fat
    set.fatMin = values.fatMin
    set.fatMax = values.fatMax
    set.bandMode = bandMode
    set.bandMin = bandMin
    set.bandMax = bandMax
    set.source = source
    set.reason = reason
    set.importKey = importKey
    try DataWrite.perform(context) { context.insert(set) }
    return set
  }

  /// Now, or just after the newest existing set, so creation order is strict even when two
  /// sets are applied within the clock's resolution.
  private func nextCreatedAt() -> Date {
    var descriptor = FetchDescriptor<TargetSet>(
      sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
    descriptor.fetchLimit = 1
    let now = Date()
    guard let newest = try? context.fetch(descriptor).first?.createdAt, newest >= now else {
      return now
    }
    return newest.addingTimeInterval(0.001)
  }
}

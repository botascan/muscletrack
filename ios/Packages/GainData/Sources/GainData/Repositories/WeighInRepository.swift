import Foundation
import GainCore
import SwiftData

/// Reads weigh-ins, one per day. If a day has several (before de-duplication), the one the
/// weigh-in rules keep is returned.
@MainActor
public struct WeighInRepository {
  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  public func weighIn(on day: DayKey) -> WeighIn? {
    let key = day.rawValue
    let descriptor = FetchDescriptor<WeighIn>(predicate: #Predicate { $0.dayKey == key })
    return WeighInRules.preferred((try? context.fetch(descriptor)) ?? [])
  }

  /// One weigh-in per day from `from` through `through`, by day.
  public func all(from: DayKey, through: DayKey) -> [WeighIn] {
    guard through >= from else { return [] }
    let low = from.rawValue
    let high = through.rawValue
    let descriptor = FetchDescriptor<WeighIn>(
      predicate: #Predicate { $0.dayKey >= low && $0.dayKey <= high },
      sortBy: [SortDescriptor(\.dayKey)])
    let records = (try? context.fetch(descriptor)) ?? []
    return Dictionary(grouping: records, by: \.dayKey)
      .compactMap { WeighInRules.preferred($0.value) }
      .sorted { $0.dayKey < $1.dayKey }
  }

  /// The weigh-in of the most recent day that has one.
  public func latest() -> WeighIn? {
    var descriptor = FetchDescriptor<WeighIn>(sortBy: [SortDescriptor(\.dayKey, order: .reverse)])
    descriptor.fetchLimit = 1
    guard let newest = try? context.fetch(descriptor).first, let day = DayKey(newest.dayKey) else {
      return nil
    }
    return weighIn(on: day)
  }

  /// Weight points for trend and rate maths, one per day, by day.
  public func points(from: DayKey, through: DayKey) -> [WeightPoint] {
    all(from: from, through: through).compactMap { record in
      DayKey(record.dayKey).map { WeightPoint(day: $0, kg: record.kg) }
    }
  }
}

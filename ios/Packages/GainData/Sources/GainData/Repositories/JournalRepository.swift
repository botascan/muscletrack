import Foundation
import GainCore
import SwiftData

/// Reads the food log by day. Totals, trends and coach inputs come from here, aggregated by
/// day, never from loading all history (04 "Performance").
@MainActor
public struct JournalRepository {
  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  /// The day's entries by time logged.
  public func entries(on day: DayKey) -> [LogEntry] {
    let key = day.rawValue
    let descriptor = FetchDescriptor<LogEntry>(
      predicate: #Predicate { $0.dayKey == key }, sortBy: [SortDescriptor(\.loggedAt)])
    return (try? context.fetch(descriptor)) ?? []
  }

  /// The day's summed macros.
  public func totals(on day: DayKey) -> Macros {
    let key = day.rawValue
    var descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate { $0.dayKey == key })
    descriptor.propertiesToFetch = [\.kcal, \.protein, \.carbs, \.fat]
    return Self.canonicalSum(((try? context.fetch(descriptor)) ?? []).map(\.macros))
  }

  /// One summary per day from `from` through `through` that has entries, a completion status
  /// or a tag. Days with none of these are absent; treat them as empty. Queries use the
  /// `dayKey` string range (`yyyy-MM-dd` sorts by date).
  public func summaries(from: DayKey, through: DayKey) -> [DayKey: DaySummary] {
    guard through >= from else { return [:] }
    let low = from.rawValue
    let high = through.rawValue

    var entryDescriptor = FetchDescriptor<LogEntry>(
      predicate: #Predicate { $0.dayKey >= low && $0.dayKey <= high })
    entryDescriptor.propertiesToFetch = [\.dayKey, \.kcal, \.protein, \.carbs, \.fat]
    var byDay: [String: [Macros]] = [:]
    for entry in (try? context.fetch(entryDescriptor)) ?? [] {
      byDay[entry.dayKey, default: []].append(entry.macros)
    }
    let totals = byDay.mapValues { (macros: Self.canonicalSum($0), count: $0.count) }

    let statusDescriptor = FetchDescriptor<DayStatus>(
      predicate: #Predicate { $0.dayKey >= low && $0.dayKey <= high },
      sortBy: [SortDescriptor(\.updatedAt)])
    var completions: [String: DayCompletion] = [:]
    for status in (try? context.fetch(statusDescriptor)) ?? [] {
      completions[status.dayKey] = status.completion  // newest last, so it wins
    }

    let tagDescriptor = FetchDescriptor<DayTag>(
      predicate: #Predicate { $0.dayKey >= low && $0.dayKey <= high })
    var tags: [String: Set<DayTagKind>] = [:]
    for tag in (try? context.fetch(tagDescriptor)) ?? [] {
      tags[tag.dayKey, default: []].insert(tag.kind)
    }

    var result: [DayKey: DaySummary] = [:]
    let keys = Set(totals.keys).union(completions.keys).union(tags.keys)
    for key in keys {
      guard let day = DayKey(key) else { continue }
      let total = totals[key]
      result[day] = DaySummary(
        day: day, macros: total?.macros ?? .zero, entryCount: total?.count ?? 0,
        completion: completions[key] ?? .unknown, tags: tags[key] ?? [])
    }
    return result
  }

  /// Sums in a canonical order (by value), so the same entries always give bit-identical totals
  /// whatever order the store returns them in. Coach inputs must be deterministic (02).
  static func canonicalSum(_ items: [Macros]) -> Macros {
    items.sorted { a, b in
      (a.kcal, a.protein, a.carbs, a.fat) < (b.kcal, b.protein, b.carbs, b.fat)
    }.sum()
  }

  /// The day's completion status (the most recently updated if there are several).
  public func completion(on day: DayKey) -> DayCompletion {
    let key = day.rawValue
    var descriptor = FetchDescriptor<DayStatus>(
      predicate: #Predicate { $0.dayKey == key },
      sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
    descriptor.fetchLimit = 1
    return (try? context.fetch(descriptor).first?.completion) ?? .unknown
  }

  /// The day's tags.
  public func tags(on day: DayKey) -> Set<DayTagKind> {
    let key = day.rawValue
    let descriptor = FetchDescriptor<DayTag>(predicate: #Predicate { $0.dayKey == key })
    return Set(((try? context.fetch(descriptor)) ?? []).map(\.kind))
  }
}

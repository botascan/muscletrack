import Foundation
import SwiftData

/// Removes duplicates that uniqueness-in-code cannot prevent: two processes writing at once, a
/// sync merge, or an interrupted import. The schema has no unique attributes (CloudKit), so
/// this pass enforces them (04 "Data model").
///
/// - Profiles: keep the oldest.
/// - Backup state: keep one (with a folder, then the most recent backup).
/// - Day status: one per day, the most recently updated.
/// - Day tags: one per day and kind.
/// - Weigh-ins: one per day, the one the weigh-in rules keep (`WeighInRules`).
/// - Log entries, foods and meals: one per UUID. References to a removed duplicate food move
///   to the kept one, so meals, recipes and history keep their links.
public enum Deduplicator {
  /// Runs every pass and saves once. Returns how many records were removed.
  @MainActor
  public static func run(_ context: ModelContext) throws -> Int {
    var removed = 0
    do {
      removed += try profiles(context)
      removed += try backupStates(context)
      removed += try dayStatuses(context)
      removed += try dayTags(context)
      removed += try weighIns(context)
      removed += try logEntries(context)
      removed += try foods(context)
      removed += try meals(context)
    } catch {
      context.rollback()
      throw error
    }
    if removed > 0 { try DataWrite.save(context) }
    return removed
  }

  // MARK: Passes

  @MainActor
  private static func profiles(_ context: ModelContext) throws -> Int {
    let all = try context.fetch(FetchDescriptor<Profile>())
    guard all.count > 1 else { return 0 }
    let keep = all.min { ($0.createdAt, $0.uuid.uuidString) < ($1.createdAt, $1.uuid.uuidString) }
    return deleteAll(except: keep, in: all, context)
  }

  @MainActor
  private static func backupStates(_ context: ModelContext) throws -> Int {
    let all = try context.fetch(FetchDescriptor<BackupState>())
    guard all.count > 1 else { return 0 }
    func score(_ s: BackupState) -> (Int, Date, Date, String) {
      (
        s.folderBookmark == nil ? 0 : 1, s.lastBackupAt ?? .distantPast,
        s.lastAttemptAt ?? .distantPast, s.uuid.uuidString
      )
    }
    let keep = all.max { score($0) < score($1) }
    return deleteAll(except: keep, in: all, context)
  }

  @MainActor
  private static func dayStatuses(_ context: ModelContext) throws -> Int {
    let all = try context.fetch(FetchDescriptor<DayStatus>())
    var removed = 0
    for group in Dictionary(grouping: all, by: \.dayKey).values where group.count > 1 {
      let keep = group.max { $0.updatedAt < $1.updatedAt }
      removed += deleteAll(except: keep, in: group, context)
    }
    return removed
  }

  @MainActor
  private static func dayTags(_ context: ModelContext) throws -> Int {
    let all = try context.fetch(FetchDescriptor<DayTag>())
    var removed = 0
    let groups = Dictionary(grouping: all) { "\($0.dayKey)|\($0.kindRaw)" }
    for group in groups.values where group.count > 1 {
      let keep = group.min { $0.createdAt < $1.createdAt }
      removed += deleteAll(except: keep, in: group, context)
    }
    return removed
  }

  @MainActor
  private static func weighIns(_ context: ModelContext) throws -> Int {
    let all = try context.fetch(FetchDescriptor<WeighIn>())
    var removed = 0
    for group in Dictionary(grouping: all, by: \.dayKey).values where group.count > 1 {
      removed += deleteAll(except: WeighInRules.preferred(group), in: group, context)
    }
    return removed
  }

  @MainActor
  private static func logEntries(_ context: ModelContext) throws -> Int {
    // Find duplicate UUIDs from the UUID column only, then load just those entries.
    var descriptor = FetchDescriptor<LogEntry>()
    descriptor.propertiesToFetch = [\.uuid]
    let ids = try context.fetch(descriptor).map(\.uuid)
    var counts: [UUID: Int] = [:]
    for id in ids { counts[id, default: 0] += 1 }
    let duplicated = counts.filter { $0.value > 1 }.map(\.key)
    guard !duplicated.isEmpty else { return 0 }
    let entries = try context.fetch(
      FetchDescriptor<LogEntry>(predicate: #Predicate { duplicated.contains($0.uuid) }))
    var removed = 0
    for group in Dictionary(grouping: entries, by: \.uuid).values where group.count > 1 {
      let keep = group.first { $0.food != nil } ?? group.first
      removed += deleteAll(except: keep, in: group, context)
    }
    return removed
  }

  @MainActor
  private static func foods(_ context: ModelContext) throws -> Int {
    let all = try context.fetch(FetchDescriptor<Food>())
    var removed = 0
    for group in Dictionary(grouping: all, by: \.uuid).values where group.count > 1 {
      func references(_ f: Food) -> Int {
        (f.mealComponents?.count ?? 0) + (f.recipeIngredients?.count ?? 0)
          + (f.logEntries?.count ?? 0) + (f.sourceRecipe == nil ? 0 : 1)
      }
      guard let keep = group.max(by: { references($0) < references($1) }) else { continue }
      for duplicate in group where duplicate.persistentModelID != keep.persistentModelID {
        for component in duplicate.mealComponents ?? [] { component.food = keep }
        for ingredient in duplicate.recipeIngredients ?? [] { ingredient.food = keep }
        for entry in duplicate.logEntries ?? [] { entry.food = keep }
        if let recipe = duplicate.sourceRecipe, keep.sourceRecipe == nil {
          recipe.resultFood = keep
        }
        context.delete(duplicate)
        removed += 1
      }
    }
    return removed
  }

  @MainActor
  private static func meals(_ context: ModelContext) throws -> Int {
    let all = try context.fetch(FetchDescriptor<Meal>())
    var removed = 0
    for group in Dictionary(grouping: all, by: \.uuid).values where group.count > 1 {
      let keep = group.max {
        ($0.components?.count ?? 0, $1.createdAt) < ($1.components?.count ?? 0, $0.createdAt)
      }
      removed += deleteAll(except: keep, in: group, context)
    }
    return removed
  }

  @MainActor
  private static func deleteAll<T: PersistentModel>(
    except keep: T?, in group: [T], _ context: ModelContext
  ) -> Int {
    var removed = 0
    for model in group where model.persistentModelID != keep?.persistentModelID {
      context.delete(model)
      removed += 1
    }
    return removed
  }
}

import Foundation
import GainCore
import SwiftData

/// Builds the JSON export and the CSV files (F12). The same JSON is the backup format (F25).
public enum Exporter {
  /// Every model in the store as one versioned document. Arrays are in a stable order and dates
  /// are rounded to milliseconds, so the document survives a JSON round trip unchanged.
  @MainActor public static func document(_ context: ModelContext, exportedAt: Date) throws
    -> ExportDocument
  {
    let ms = ExportDateCoding.normalized
    func all<T: PersistentModel>(_: T.Type) throws -> [T] {
      try context.fetch(FetchDescriptor<T>())
    }

    let profiles = try all(Profile.self).map { p in
      ExportDocument.ProfileRecord(
        uuid: p.uuid, createdAt: ms(p.createdAt), birthYear: p.birthYear, sexRaw: p.sexRaw,
        heightCm: p.heightCm, activityRaw: p.activityRaw, experienceRaw: p.experienceRaw,
        unitSystemRaw: p.unitSystemRaw, rhythmGoal: p.rhythmGoal,
        checkInWeekday: p.checkInWeekday, dayStartHour: p.dayStartHour, cycleMode: p.cycleMode,
        exclusions: p.exclusions, numbersLight: p.numbersLight,
        hideLockScreenNumbers: p.hideLockScreenNumbers, screeningRaw: p.screeningRaw,
        medicalConditionReported: p.medicalConditionReported, coachingPaused: p.coachingPaused,
        waistOptIn: p.waistOptIn, quietHoursStart: p.quietHoursStart,
        quietHoursEnd: p.quietHoursEnd, coachingStartDayKey: p.coachingStartDayKey,
        onboardingCompletedAt: p.onboardingCompletedAt.map(ms),
        disclaimerSeenAt: p.disclaimerSeenAt.map(ms), dismissedPrompts: p.dismissedPrompts,
        rhythmWeeksHighWater: p.rhythmWeeksHighWater)
    }
    let targetSets = try all(TargetSet.self).map { t in
      ExportDocument.TargetSetRecord(
        uuid: t.uuid, effectiveDayKey: t.effectiveDayKey, createdAt: ms(t.createdAt),
        calories: t.calories, caloriesMin: t.caloriesMin, caloriesMax: t.caloriesMax,
        protein: t.protein, proteinMin: t.proteinMin, proteinMax: t.proteinMax, fat: t.fat,
        fatMin: t.fatMin, fatMax: t.fatMax, bandModeRaw: t.bandModeRaw, bandMin: t.bandMin,
        bandMax: t.bandMax, sourceRaw: t.sourceRaw, reason: t.reason, verdictRaw: t.verdictRaw,
        inputsJSON: t.inputsJSON, importKey: t.importKey)
    }
    let foods = try all(Food.self).map { f in
      ExportDocument.FoodRecord(
        uuid: f.uuid, name: f.name, kcal: f.kcal, protein: f.protein, carbs: f.carbs, fat: f.fat,
        basisRaw: f.basisRaw, unitName: f.unitName, gramsPerUnit: f.gramsPerUnit,
        barcode: f.barcode, originRaw: f.originRaw, isLiquid: f.isLiquid, isTopper: f.isTopper,
        maxPortion: f.maxPortion, neverSuggest: f.neverSuggest, categories: f.categories,
        price: f.price, priceQuantity: f.priceQuantity, archived: f.archived,
        favourite: f.favourite, createdAt: ms(f.createdAt), lastUsedAt: f.lastUsedAt.map(ms),
        lastQuantity: f.lastQuantity, importKey: f.importKey)
    }
    let meals = try all(Meal.self).map { m in
      ExportDocument.MealRecord(
        uuid: m.uuid, name: m.name, sortOrder: m.sortOrder, archived: m.archived,
        isStarter: m.isStarter, createdAt: ms(m.createdAt), importKey: m.importKey)
    }
    let mealComponents = try all(MealComponent.self).map { c in
      ExportDocument.MealComponentRecord(
        uuid: c.uuid, quantity: c.quantity, sortOrder: c.sortOrder, foodID: c.food?.uuid,
        mealID: c.meal?.uuid)
    }
    let batchRecipes = try all(BatchRecipe.self).map { r in
      ExportDocument.BatchRecipeRecord(
        uuid: r.uuid, name: r.name, cookedGrams: r.cookedGrams, servings: r.servings,
        createdAt: ms(r.createdAt), updatedAt: ms(r.updatedAt), resultFoodID: r.resultFood?.uuid)
    }
    let recipeIngredients = try all(RecipeIngredient.self).map { i in
      ExportDocument.RecipeIngredientRecord(
        uuid: i.uuid, quantity: i.quantity, sortOrder: i.sortOrder, foodID: i.food?.uuid,
        recipeID: i.recipe?.uuid)
    }
    let logEntries = try all(LogEntry.self).map { e in
      ExportDocument.LogEntryRecord(
        uuid: e.uuid, dayKey: e.dayKey, loggedAt: ms(e.loggedAt), timeZoneID: e.timeZoneID,
        foodID: e.food?.uuid, foodName: e.foodName, unitName: e.unitName, quantity: e.quantity,
        kcal: e.kcal, protein: e.protein, carbs: e.carbs, fat: e.fat, mealID: e.mealID,
        mealName: e.mealName, batchID: e.batchID, isEstimate: e.isEstimate,
        sourceRaw: e.sourceRaw, importKey: e.importKey)
    }
    let dayStatuses = try all(DayStatus.self).map { s in
      ExportDocument.DayStatusRecord(
        dayKey: s.dayKey, completionRaw: s.completionRaw, updatedAt: ms(s.updatedAt))
    }
    let dayTags = try all(DayTag.self).map { t in
      ExportDocument.DayTagRecord(
        uuid: t.uuid, dayKey: t.dayKey, kindRaw: t.kindRaw, createdAt: ms(t.createdAt))
    }
    let weighIns = try all(WeighIn.self).map { w in
      ExportDocument.WeighInRecord(
        uuid: w.uuid, dayKey: w.dayKey, measuredAt: ms(w.measuredAt), kg: w.kg,
        sourceRaw: w.sourceRaw, healthSampleID: w.healthSampleID, importKey: w.importKey)
    }
    let bodyMeasurements = try all(BodyMeasurement.self).map { b in
      ExportDocument.BodyMeasurementRecord(
        uuid: b.uuid, dayKey: b.dayKey, waistCm: b.waistCm, measuredAt: ms(b.measuredAt))
    }
    let lifts = try all(Lift.self).map { l in
      ExportDocument.LiftRecord(
        uuid: l.uuid, name: l.name, sortOrder: l.sortOrder, archived: l.archived)
    }
    let liftSets = try all(LiftSet.self).map { s in
      ExportDocument.LiftSetRecord(
        uuid: s.uuid, dayKey: s.dayKey, loggedAt: ms(s.loggedAt), kg: s.kg, reps: s.reps,
        liftID: s.lift?.uuid)
    }
    let checkIns = try all(CheckIn.self).map { c in
      ExportDocument.CheckInRecord(
        uuid: c.uuid, dayKey: c.dayKey, createdAt: ms(c.createdAt), verdictRaw: c.verdictRaw,
        pendingRaw: c.pendingRaw, appetiteRaw: c.appetiteRaw, inputsJSON: c.inputsJSON,
        optionsJSON: c.optionsJSON, chosenJSON: c.chosenJSON)
    }
    let plans = try all(Plan.self).map { p in
      ExportDocument.PlanRecord(
        uuid: p.uuid, createdAt: ms(p.createdAt), strategyRaw: p.strategyRaw,
        itemsJSON: p.itemsJSON, cueKindRaw: p.cueKindRaw, cueMealID: p.cueMealID,
        cueMinutes: p.cueMinutes, latestMinutes: p.latestMinutes, weekdays: p.weekdays,
        stateRaw: p.stateRaw, startDayKey: p.startDayKey, endDayKey: p.endDayKey)
    }
    let planOccasions = try all(PlanOccasion.self).map { o in
      ExportDocument.PlanOccasionRecord(
        uuid: o.uuid, dayKey: o.dayKey, outcomeRaw: o.outcomeRaw, planID: o.plan?.uuid)
    }

    func id(_ uuid: UUID?) -> String { uuid?.uuidString ?? "" }
    return ExportDocument(
      version: ExportDocument.currentVersion, exportedAt: ms(exportedAt),
      app: ExportDocument.appName,
      profiles: profiles.sorted { ($0.createdAt, id($0.uuid)) < ($1.createdAt, id($1.uuid)) },
      targetSets: targetSets.sorted {
        ($0.effectiveDayKey, $0.createdAt, id($0.uuid))
          < ($1.effectiveDayKey, $1.createdAt, id($1.uuid))
      },
      foods: foods.sorted { ($0.name, id($0.uuid)) < ($1.name, id($1.uuid)) },
      meals: meals.sorted {
        ($0.sortOrder, $0.name, id($0.uuid)) < ($1.sortOrder, $1.name, id($1.uuid))
      },
      mealComponents: mealComponents.sorted {
        (id($0.mealID), $0.sortOrder, id($0.uuid)) < (id($1.mealID), $1.sortOrder, id($1.uuid))
      },
      batchRecipes: batchRecipes.sorted { ($0.name, id($0.uuid)) < ($1.name, id($1.uuid)) },
      recipeIngredients: recipeIngredients.sorted {
        (id($0.recipeID), $0.sortOrder, id($0.uuid))
          < (id($1.recipeID), $1.sortOrder, id($1.uuid))
      },
      logEntries: logEntries.sorted {
        ($0.dayKey, $0.loggedAt, id($0.uuid)) < ($1.dayKey, $1.loggedAt, id($1.uuid))
      },
      dayStatuses: dayStatuses.sorted {
        ($0.dayKey, $0.updatedAt, $0.completionRaw) < ($1.dayKey, $1.updatedAt, $1.completionRaw)
      },
      dayTags: dayTags.sorted {
        ($0.dayKey, $0.kindRaw, id($0.uuid)) < ($1.dayKey, $1.kindRaw, id($1.uuid))
      },
      weighIns: weighIns.sorted {
        ($0.dayKey, $0.measuredAt, id($0.uuid)) < ($1.dayKey, $1.measuredAt, id($1.uuid))
      },
      bodyMeasurements: bodyMeasurements.sorted {
        ($0.dayKey, id($0.uuid)) < ($1.dayKey, id($1.uuid))
      },
      lifts: lifts.sorted {
        ($0.sortOrder, $0.name, id($0.uuid)) < ($1.sortOrder, $1.name, id($1.uuid))
      },
      liftSets: liftSets.sorted {
        ($0.dayKey, $0.loggedAt, id($0.uuid)) < ($1.dayKey, $1.loggedAt, id($1.uuid))
      },
      checkIns: checkIns.sorted {
        ($0.dayKey, $0.createdAt, id($0.uuid)) < ($1.dayKey, $1.createdAt, id($1.uuid))
      },
      plans: plans.sorted {
        ($0.startDayKey, $0.createdAt, id($0.uuid)) < ($1.startDayKey, $1.createdAt, id($1.uuid))
      },
      planOccasions: planOccasions.sorted {
        (id($0.planID), $0.dayKey, id($0.uuid)) < (id($1.planID), $1.dayKey, id($1.uuid))
      })
  }

  /// Pretty-printed JSON with sorted keys and ISO 8601 dates (UTC, milliseconds).
  public static func json(_ document: ExportDocument) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .custom(ExportDateCoding.encode)
    // A value that is not finite must never make every export and backup fail (K2).
    encoder.nonConformingFloatEncodingStrategy = .convertToString(
      positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
    return try encoder.encode(document)
  }

  /// Reads a document written by `json(_:)`. Used by restore (F23).
  static func decode(_ data: Data) throws -> ExportDocument {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom(ExportDateCoding.decode)
    decoder.nonConformingFloatDecodingStrategy = .convertFromString(
      positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
    return try decoder.decode(ExportDocument.self, from: data)
  }

  // MARK: CSV

  static let logEntriesHeader = [
    "date", "time", "food", "quantity", "unit", "kcal", "protein", "carbs", "fat", "meal",
    "estimate", "source",
  ]
  static let weighInsHeader = ["date", "time", "kg", "source"]

  /// Log entries as RFC 4180 CSV, oldest first. Times are local to where each entry was logged.
  @MainActor public static func logEntriesCSV(_ context: ModelContext) throws -> String {
    try logEntriesCSV(context, fallbackTimeZone: .current)
  }

  /// Weigh-ins as RFC 4180 CSV, oldest first, with times in the current time zone.
  @MainActor public static func weighInsCSV(_ context: ModelContext) throws -> String {
    try weighInsCSV(context, timeZone: .current)
  }

  @MainActor static func logEntriesCSV(_ context: ModelContext, fallbackTimeZone: TimeZone) throws
    -> String
  {
    let entries = try context.fetch(FetchDescriptor<LogEntry>()).sorted {
      ($0.dayKey, $0.loggedAt, $0.uuid.uuidString) < ($1.dayKey, $1.loggedAt, $1.uuid.uuidString)
    }
    var csv = ExportCSV.row(logEntriesHeader)
    for e in entries {
      let zone = TimeZone(identifier: e.timeZoneID) ?? fallbackTimeZone
      csv += ExportCSV.row([
        e.dayKey, ExportCSV.time(e.loggedAt, in: zone), ExportCSV.text(e.foodName),
        ExportCSV.number(e.quantity), ExportCSV.text(e.unitName), ExportCSV.number(e.kcal),
        ExportCSV.number(e.protein), ExportCSV.number(e.carbs), ExportCSV.number(e.fat),
        ExportCSV.text(e.mealName ?? ""),
        e.isEstimate ? "true" : "false", e.sourceRaw,
      ])
    }
    return csv
  }

  @MainActor static func weighInsCSV(_ context: ModelContext, timeZone: TimeZone) throws -> String {
    let weighIns = try context.fetch(FetchDescriptor<WeighIn>()).sorted {
      ($0.dayKey, $0.measuredAt, $0.uuid.uuidString)
        < ($1.dayKey, $1.measuredAt, $1.uuid.uuidString)
    }
    var csv = ExportCSV.row(weighInsHeader)
    for w in weighIns {
      csv += ExportCSV.row([
        w.dayKey, ExportCSV.time(w.measuredAt, in: timeZone), ExportCSV.number(w.kg), w.sourceRaw,
      ])
    }
    return csv
  }
}

/// RFC 4180 CSV: CRLF line ends; fields with a comma, quote, CR or LF are quoted and quotes are
/// doubled. Numbers always use "." and never a grouping separator, whatever the locale.
enum ExportCSV {
  static func row(_ fields: [String]) -> String {
    fields.map(field).joined(separator: ",") + "\r\n"
  }

  /// Free text (names, units): a leading = + - @, tab or CR gets an apostrophe so a
  /// spreadsheet shows it as text instead of running it as a formula (D8).
  static func text(_ value: String) -> String {
    guard let first = value.unicodeScalars.first, "=+-@\t\r".unicodeScalars.contains(first)
    else { return value }
    return "'" + value
  }

  static func field(_ text: String) -> String {
    // Bytes, not Characters: "\r\n" is a single Character that equals neither "\r" nor "\n".
    let needsQuotes = text.utf8.contains { byte in
      byte == UInt8(ascii: ",") || byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "\n")
        || byte == UInt8(ascii: "\r")
    }
    guard needsQuotes else { return text }
    return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
  }

  /// At most three decimals, trailing zeros dropped: 312.5, 3000, 0.125.
  static func number(_ value: Double) -> String {
    guard value.isFinite else { return "" }
    let rounded = (value * 1000).rounded() / 1000
    if rounded == 0 { return "0" }
    if rounded == rounded.rounded(), abs(rounded) < 1e15 { return String(Int64(rounded)) }
    // `description` is locale-independent and, for values rounded to 0.001, never exponential.
    return rounded.description
  }

  /// `HH:mm`, 24-hour, in `zone`.
  static func time(_ date: Date, in zone: TimeZone) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let parts = calendar.dateComponents([.hour, .minute], from: date)
    return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
  }
}

/// ISO 8601 dates in UTC with milliseconds (`2026-10-01T10:00:00.000Z`), written and read
/// without a calendar or formatter so they are exact and identical on every device.
enum ExportDateCoding {
  private static let secondsPerDay: Int64 = 86_400

  /// The date rounded to whole milliseconds, which is what the JSON can hold.
  @Sendable static func normalized(_ date: Date) -> Date {
    Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded() / 1000)
  }

  static func string(_ date: Date) -> String {
    let totalMs = Int64((date.timeIntervalSince1970 * 1000).rounded())
    let seconds = floorDiv(totalMs, 1000)
    let ms = totalMs - seconds * 1000
    let dayNumber = floorDiv(seconds, secondsPerDay)
    let secondOfDay = seconds - dayNumber * secondsPerDay
    let (year, month, day) = civil(fromDays: dayNumber)
    return String(
      format: "%04lld-%02lld-%02lldT%02lld:%02lld:%02lld.%03lldZ", year, month, day,
      secondOfDay / 3600, secondOfDay % 3600 / 60, secondOfDay % 60, ms)
  }

  /// Parses `yyyy-MM-ddTHH:mm:ss[.fraction](Z|±HH:mm)`.
  static func date(_ text: String) -> Date? {
    let chars = Array(text.utf8)
    guard chars.count >= 20, chars[4] == UInt8(ascii: "-"), chars[7] == UInt8(ascii: "-"),
      chars[10] == UInt8(ascii: "T"), chars[13] == UInt8(ascii: ":"),
      chars[16] == UInt8(ascii: ":"),
      let year = digits(chars[0..<4]), let month = digits(chars[5..<7]),
      let day = digits(chars[8..<10]), let dayNumber = days(fromCivil: year, month, day),
      let hour = digits(chars[11..<13]), let minute = digits(chars[14..<16]),
      let second = digits(chars[17..<19]), hour < 24, minute < 60, second < 61
    else { return nil }
    var index = 19
    var fraction = 0.0
    if chars[index] == UInt8(ascii: ".") {
      let start = index + 1
      index = start
      while index < chars.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(chars[index]) {
        index += 1
      }
      guard index > start,
        let value = Double("0." + String(decoding: chars[start..<index], as: UTF8.self))
      else { return nil }
      fraction = value
    }
    guard index < chars.count else { return nil }
    var offset: Int64 = 0
    let zone = chars[index...]
    if zone.elementsEqual("Z".utf8) {
      offset = 0
    } else if zone.count == 6, zone[zone.startIndex + 3] == UInt8(ascii: ":"),
      let sign = zone.first, sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-"),
      let h = digits(zone[(zone.startIndex + 1)..<(zone.startIndex + 3)]),
      let m = digits(zone[(zone.startIndex + 4)..<(zone.startIndex + 6)])
    {
      offset = (h * 3600 + m * 60) * (sign == UInt8(ascii: "+") ? 1 : -1)
    } else {
      return nil
    }
    let seconds = dayNumber * secondsPerDay + hour * 3600 + minute * 60 + second - offset
    return normalized(Date(timeIntervalSince1970: Double(seconds) + fraction))
  }

  @Sendable static func encode(_ date: Date, to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(string(date))
  }

  @Sendable static func decode(from decoder: any Decoder) throws -> Date {
    let container = try decoder.singleValueContainer()
    let text = try container.decode(String.self)
    guard let date = date(text) else {
      throw DecodingError.dataCorruptedError(
        in: container, debugDescription: "Expected an ISO 8601 date")
    }
    return date
  }

  private static func digits(_ bytes: ArraySlice<UInt8>) -> Int64? {
    var value: Int64 = 0
    for byte in bytes {
      guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) else { return nil }
      value = value * 10 + Int64(byte - UInt8(ascii: "0"))
    }
    return value
  }

  // Proleptic Gregorian day numbers (days since 1970-01-01), Howard Hinnant's algorithms. Own
  // copy rather than `DayKey`, because `Date.distantPast` (a model default) falls in year 0.

  private static func civil(fromDays z0: Int64) -> (year: Int64, month: Int64, day: Int64) {
    let z = z0 + 719_468
    let era = floorDiv(z, 146_097)
    let doe = z - era * 146_097
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let day = doy - (153 * mp + 2) / 5 + 1
    let month = mp < 10 ? mp + 3 : mp - 9
    return (yoe + era * 400 + (month <= 2 ? 1 : 0), month, day)
  }

  private static func days(fromCivil year: Int64, _ month: Int64, _ day: Int64) -> Int64? {
    let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    let lengths: [Int64] = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    guard (1...12).contains(month), day >= 1, day <= lengths[Int(month - 1)] else { return nil }
    let y = month <= 2 ? year - 1 : year
    let era = floorDiv(y, 400)
    let yoe = y - era * 400
    let doy = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146_097 + doe - 719_468
  }

  private static func floorDiv(_ a: Int64, _ b: Int64) -> Int64 {
    let q = a / b
    return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
  }
}

import Foundation

/// A local calendar day stored as `yyyy-MM-dd`, as in the prototype.
///
/// Day arithmetic uses a proleptic Gregorian day number, so it is independent of time zones
/// and daylight-saving changes. Only `containing(_:calendar:dayStartHour:)` and the date
/// conversions consult a `Calendar`.
public struct DayKey: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
  public let year: Int
  public let month: Int
  public let day: Int

  /// Valid day-start hours: midnight through 04:00 (03-design.md, Settings).
  public static let dayStartHourRange = 0...4

  public init(year: Int, month: Int, day: Int) {
    precondition(Self.isValid(year: year, month: month, day: day), "invalid date")
    self.year = year
    self.month = month
    self.day = day
  }

  /// Parses exactly `yyyy-MM-dd`. Returns nil for anything else or an impossible date.
  public init?(_ text: String) {
    let parts = text.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
      parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
      let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
      Self.isValid(year: y, month: m, day: d)
    else { return nil }
    self.year = y
    self.month = m
    self.day = d
  }

  public var rawValue: String {
    String(format: "%04d-%02d-%02d", year, month, day)
  }

  public var description: String { rawValue }

  /// The Gregorian calendar in `calendar`'s time zone. Day keys are always Gregorian: the
  /// person's own calendar (Hebrew, Persian, Japanese…) supplies only the time zone, and is
  /// used for display elsewhere.
  public static func gregorian(_ calendar: Calendar) -> Calendar {
    guard calendar.identifier != .gregorian else { return calendar }
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = calendar.timeZone
    return gregorian
  }

  /// The day that contains `date`, in `calendar`'s time zone, where a day begins at
  /// `dayStartHour` (clamped to 0...4) instead of midnight.
  public static func containing(_ date: Date, calendar: Calendar, dayStartHour: Int) -> DayKey {
    let hour = min(max(dayStartHour, dayStartHourRange.lowerBound), dayStartHourRange.upperBound)
    let parts = gregorian(calendar).dateComponents([.year, .month, .day, .hour], from: date)
    var key = DayKey(year: parts.year!, month: parts.month!, day: parts.day!)
    if let h = parts.hour, h < hour {
      key = key.adding(days: -1)
    }
    return key
  }

  public func adding(days: Int) -> DayKey {
    DayKey(dayNumber: dayNumber + days)
  }

  /// Whole days from `other` to `self` (positive when `self` is later).
  public func days(since other: DayKey) -> Int {
    dayNumber - other.dayNumber
  }

  /// Calendar weekday, 1 = Sunday ... 7 = Saturday, matching `Calendar.component(.weekday)`.
  public var weekday: Int {
    // Day number 0 (1970-01-01) was a Thursday (weekday 5).
    let offset = (dayNumber % 7 + 7) % 7
    return (offset + 4) % 7 + 1
  }

  /// The moment this day begins: local midnight plus `dayStartHour`.
  public func startDate(calendar: Calendar, dayStartHour: Int) -> Date {
    let hour = min(
      max(dayStartHour, Self.dayStartHourRange.lowerBound), Self.dayStartHourRange.upperBound)
    let gregorian = Self.gregorian(calendar)
    let midnight = gregorian.date(from: DateComponents(year: year, month: month, day: day))!
    return gregorian.date(byAdding: .hour, value: hour, to: midnight) ?? midnight
  }

  /// Local noon of this day. Used for imported entries that carry only a date.
  public func noon(calendar: Calendar) -> Date {
    date(hour: 12, calendar: calendar)
  }

  /// This day at a local wall-clock time, in `calendar`'s time zone.
  public func date(hour: Int, minute: Int = 0, calendar: Calendar) -> Date {
    let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    return Self.gregorian(calendar).date(from: components)!
  }

  /// Every day from `start` through `end`, inclusive. Empty if `end` is before `start`.
  public static func range(from start: DayKey, through end: DayKey) -> [DayKey] {
    guard end >= start else { return [] }
    return (start.dayNumber...end.dayNumber).map(DayKey.init(dayNumber:))
  }

  public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
    lhs.dayNumber < rhs.dayNumber
  }

  // MARK: Codable as a plain string

  public init(from decoder: Decoder) throws {
    let text = try decoder.singleValueContainer().decode(String.self)
    guard let key = DayKey(text) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Not a yyyy-MM-dd day: \(text)"))
    }
    self = key
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }

  // MARK: Day numbers (days since 1970-01-01, proleptic Gregorian)

  /// Days since 1970-01-01. Algorithm from Howard Hinnant's `days_from_civil`.
  public var dayNumber: Int {
    let y = month <= 2 ? year - 1 : year
    let era = (y >= 0 ? y : y - 399) / 400
    let yoe = y - era * 400
    let mp = (month + 9) % 12
    let doy = (153 * mp + 2) / 5 + day - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146_097 + doe - 719_468
  }

  public init(dayNumber z0: Int) {
    let z = z0 + 719_468
    let era = (z >= 0 ? z : z - 146_096) / 146_097
    let doe = z - era * 146_097
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let d = doy - (153 * mp + 2) / 5 + 1
    let m = mp < 10 ? mp + 3 : mp - 9
    self.year = yoe + era * 400 + (m <= 2 ? 1 : 0)
    self.month = m
    self.day = d
  }

  private static func isValid(year: Int, month: Int, day: Int) -> Bool {
    guard (1...9999).contains(year), (1...12).contains(month), day >= 1 else { return false }
    return day <= daysInMonth(year: year, month: month)
  }

  private static func daysInMonth(year: Int, month: Int) -> Int {
    switch month {
    case 2:
      let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
      return leap ? 29 : 28
    case 4, 6, 9, 11: return 30
    default: return 31
    }
  }
}

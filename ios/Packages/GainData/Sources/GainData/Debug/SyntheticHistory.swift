#if DEBUG
  import Foundation
  import GainCore
  import SwiftData

  /// Loads deterministic synthetic histories for the debug menu, UI tests and simulations
  /// (04 "Debug tools"). Everything is relative to `today` and drawn from a seeded SplitMix64,
  /// so the same persona and day always produce the same store. Debug builds only.
  public enum SyntheticHistory {
    /// Erases the store, then writes the persona: an adult profile with onboarding complete and
    /// `coachingStartDayKey` at the history start, the prototype targets effective that day,
    /// the seed foods and starter meals, log entries (snapshots, source `.debug`) and weigh-ins
    /// at about 07:00. History covers the `persona.historyDays` days before `today`.
    @MainActor
    public static func load(
      _ persona: DebugPersona, into context: ModelContext, today: DayKey, calendar: Calendar
    ) throws {
      try eraseAll(context)
      try Seeder.seedIfEmpty(context)
      try Seeder.addStarterMeals(context)
      var writer = HistoryWriter(
        context: context, calendar: calendar, today: today, persona: persona)
      do {
        try writer.write()
      } catch {
        context.rollback()
        throw error
      }
      try DataWrite.save(context)
    }

    /// Deletes every record of every model.
    @MainActor
    public static func eraseAll(_ context: ModelContext) throws {
      do {
        for type in SchemaV1.models {
          try deleteAll(type, in: context)
        }
      } catch {
        context.rollback()
        throw error
      }
      try DataWrite.save(context)
    }

    @MainActor
    private static func deleteAll<T: PersistentModel>(_ type: T.Type, in context: ModelContext)
      throws
    {
      for model in try context.fetch(FetchDescriptor<T>()) {
        context.delete(model)
      }
    }
  }

  /// Deterministic pseudo-random numbers (SplitMix64). Never `random()`.
  private struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
      state = seed
    }

    mutating func next() -> UInt64 {
      state &+= 0x9E37_79B9_7F4A_7C15
      var z = state
      z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
      z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
      return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func unit() -> Double {
      Double(next() >> 11) * 0x1.0p-53
    }

    mutating func uniform(_ range: ClosedRange<Double>) -> Double {
      range.lowerBound + unit() * (range.upperBound - range.lowerBound)
    }

    mutating func int(in range: ClosedRange<Int>) -> Int {
      range.lowerBound + Int(next() % UInt64(range.count))
    }

    mutating func chance(_ probability: Double) -> Bool {
      unit() < probability
    }

    /// `count` distinct values from `range`, ascending.
    mutating func pick(_ count: Int, from range: ClosedRange<Int>) -> [Int] {
      var pool = Array(range)
      for i in stride(from: pool.count - 1, to: 0, by: -1) {
        pool.swapAt(i, int(in: 0...i))
      }
      return Array(pool.prefix(count)).sorted()
    }
  }

  @MainActor
  private struct HistoryWriter {
    let context: ModelContext
    let calendar: Calendar
    let today: DayKey
    let persona: DebugPersona
    let start: DayKey
    var rng: SplitMix64
    let foods: [String: Food]
    let meals: [String: Meal]

    init(context: ModelContext, calendar: Calendar, today: DayKey, persona: DebugPersona) {
      self.context = context
      self.calendar = calendar
      self.today = today
      self.persona = persona
      self.start = today.adding(days: -persona.historyDays)
      self.rng = SplitMix64(seed: Self.seed(persona))
      let allFoods = FoodRepository(context: context).all()
      self.foods = Dictionary(allFoods.map { ($0.name, $0) }) { first, _ in first }
      let allMeals = MealRepository(context: context).all()
      self.meals = Dictionary(allMeals.map { ($0.name, $0) }) { first, _ in first }
    }

    private static func seed(_ persona: DebugPersona) -> UInt64 {
      switch persona {
      case .freshStart: 0x5EED_0000
      case .seedMealsFourWeeks: 0x5EED_0001
      case .steadyGainer: 0x5EED_0002
      case .sparseLogger: 0x5EED_0003
      case .noisyScale: 0x5EED_0004
      case .taggedWeeks: 0x5EED_0005
      }
    }

    private static let mealTimes: [String: (hour: Int, minute: Int)] = [
      "Breakfast": (7, 30), "Lunch": (12, 30), "Snack": (15, 30), "Dinner": (19, 0),
      "Evening Snack": (21, 30),
    ]
    private static let allMeals = ["Breakfast", "Lunch", "Snack", "Dinner", "Evening Snack"]

    mutating func write() throws {
      writeProfileAndTargets()
      let days = persona.historyDays
      switch persona {
      case .freshStart:
        break
      case .seedMealsFourWeeks:
        for i in 0..<days {
          let day = start.adding(days: i)
          try logMeals(Self.allMeals, on: day)
          markComplete(day)
          weighIn(day, kg: 70 + 0.10 * Double(i) / 7 + rng.uniform(-0.3...0.3))
        }
      case .steadyGainer:
        for i in 0..<days {
          let day = start.adding(days: i)
          try logMeals(Self.allMeals, on: day)
          try logShake(on: day)
          try logRice(grams: 10 * Double(rng.int(in: 0...14)), on: day)
          if !rng.chance(0.15) {
            weighIn(day, kg: 68 + 0.35 * Double(i) / 7 + rng.uniform(-0.3...0.3))
          }
        }
      case .sparseLogger:
        for week in 0..<(days / 7) {
          let loggedCount = rng.int(in: 2...3)
          let logged = rng.pick(loggedCount, from: 0...6)
          let weighedCount = rng.int(in: 0...2)
          let weighed = rng.pick(weighedCount, from: 0...6)
          for offset in 0...6 {
            let i = week * 7 + offset
            let day = start.adding(days: i)
            if logged.contains(offset) {
              var names = ["Breakfast", "Lunch", "Dinner"]
              if rng.chance(0.5) { names.append("Snack") }
              if rng.chance(0.5) { names.append("Evening Snack") }
              try logMeals(names, on: day)
            }
            if weighed.contains(offset) {
              weighIn(day, kg: 72 + 0.10 * Double(i) / 7 + rng.uniform(-0.3...0.3))
            }
          }
        }
      case .noisyScale:
        for i in 0..<days {
          let day = start.adding(days: i)
          try logMeals(Self.allMeals, on: day)
          try logShake(on: day)
          try logRice(grams: 10 * Double(rng.int(in: 0...6)), on: day)
          weighIn(day, kg: 75 + 0.35 * Double(i) / 7 + rng.uniform(-1.0...1.0))
        }
      case .taggedWeeks:
        let sick: Set<Int> = [9, 10, 11]
        let travelling: Set<Int> = [19, 20]
        for i in 0..<days {
          let day = start.adding(days: i)
          let noise = rng.uniform(-0.3...0.3)
          if sick.contains(i) {
            tag(day, .sick)
            try logMeals(["Breakfast", "Snack"], on: day)
            weighIn(day, kg: 70 + 0.30 * Double(i) / 7 - 0.6 + noise)
          } else if travelling.contains(i) {
            tag(day, .travelling)
            try logMeals(["Breakfast", "Lunch"], on: day)
            estimate(
              "Restaurant", Macros(kcal: 900, protein: 40, carbs: 90, fat: 35), on: day,
              hour: 20)
          } else {
            try logMeals(Self.allMeals, on: day)
            try logShake(on: day)
            try logRice(grams: 10 * Double(rng.int(in: 0...6)), on: day)
            weighIn(day, kg: 70 + 0.30 * Double(i) / 7 + noise)
          }
        }
      }
    }

    // MARK: Records

    private func writeProfileAndTargets() {
      let onboarded = date(start, hour: 9, minute: 0)
      let profile = Profile()
      profile.createdAt = onboarded
      profile.birthYear = today.year - 30
      profile.sex = .male
      profile.heightCm = 178
      profile.activity = .moderate
      profile.experience = .novice
      profile.screening = .no
      profile.coachingStartDayKey = start.rawValue
      profile.onboardingCompletedAt = onboarded
      profile.disclaimerSeenAt = onboarded
      context.insert(profile)

      let values = TargetValues.prototypeDefaults
      let targets = TargetSet(effectiveDayKey: start.rawValue, createdAt: onboarded)
      targets.calories = values.calories
      targets.caloriesMin = values.caloriesMin
      targets.caloriesMax = values.caloriesMax
      targets.protein = values.protein
      targets.proteinMin = values.proteinMin
      targets.proteinMax = values.proteinMax
      targets.fat = values.fat
      targets.fatMin = values.fatMin
      targets.fatMax = values.fatMax
      targets.bandMode = .kgPerWeek
      targets.bandMin = 0.25
      targets.bandMax = 0.50
      targets.source = .onboarding
      targets.reason = "Synthetic history (\(persona.rawValue))"
      context.insert(targets)
    }

    private func logMeals(_ names: [String], on day: DayKey) throws {
      for name in names {
        guard let meal = meals[name], let time = Self.mealTimes[name] else { continue }
        let loggedAt = date(day, hour: time.hour, minute: time.minute)
        let batchID = UUID()
        for (index, component) in meal.orderedComponents.enumerated() {
          guard let food = component.food else { continue }
          let entry = try LogService.makeEntry(
            food: food, quantity: component.quantity, day: day,
            loggedAt: loggedAt.addingTimeInterval(Double(index) * LogService.batchSpacing),
            timeZoneID: calendar.timeZone.identifier, mealID: meal.uuid, mealName: meal.name,
            batchID: batchID, source: .debug)
          context.insert(entry)
        }
      }
    }

    /// 500 g milk, a banana and 32 g peanut butter in the afternoon (613.18 kcal).
    private func logShake(on day: DayKey) throws {
      try logFood("Milk (full fat)", 500, on: day, hour: 17, minute: 0)
      try logFood("Banana", 118, on: day, hour: 17, minute: 1)
      try logFood("Peanut butter", 32, on: day, hour: 17, minute: 2)
    }

    private func logRice(grams: Double, on day: DayKey) throws {
      guard grams > 0 else { return }
      try logFood("Rice (cooked)", grams, on: day, hour: 19, minute: 5)
    }

    private func logFood(
      _ name: String, _ quantity: Double, on day: DayKey, hour: Int, minute: Int
    ) throws {
      guard let food = foods[name] else { return }
      let entry = try LogService.makeEntry(
        food: food, quantity: quantity, day: day,
        loggedAt: date(day, hour: hour, minute: minute),
        timeZoneID: calendar.timeZone.identifier, source: .debug)
      context.insert(entry)
    }

    private func estimate(_ name: String, _ macros: Macros, on day: DayKey, hour: Int) {
      let entry = LogEntry(
        dayKey: day.rawValue, loggedAt: date(day, hour: hour, minute: 0),
        timeZoneID: calendar.timeZone.identifier)
      entry.foodName = name
      entry.unitName = LogService.estimateUnitName
      entry.quantity = 1
      entry.macros = macros
      entry.isEstimate = true
      entry.source = .debug
      context.insert(entry)
    }

    private mutating func weighIn(_ day: DayKey, kg: Double) {
      let measuredAt = date(day, hour: 7, minute: rng.int(in: 0...20))
      let rounded = (kg * 10).rounded() / 10
      context.insert(
        WeighIn(dayKey: day.rawValue, measuredAt: measuredAt, kg: rounded, source: .manual))
    }

    private func markComplete(_ day: DayKey) {
      context.insert(
        DayStatus(
          dayKey: day.rawValue, completion: .complete, updatedAt: date(day, hour: 22, minute: 0)))
    }

    private func tag(_ day: DayKey, _ kind: DayTagKind) {
      context.insert(
        DayTag(dayKey: day.rawValue, kind: kind, createdAt: date(day, hour: 9, minute: 0)))
    }

    private func date(_ day: DayKey, hour: Int, minute: Int) -> Date {
      day.date(hour: hour, minute: minute, calendar: calendar)
    }
  }
#endif

import Foundation
import GainCore
import SwiftData

/// Rebuilds a store from an export document. Restore (F23) builds on this; it expects an empty
/// store and keeps every UUID, raw value and relationship from the document.
enum ExportRestorer {
  enum RestoreError: Error, Equatable {
    case unsupportedVersion(Int)
  }

  @MainActor static func restore(_ doc: ExportDocument, into context: ModelContext) throws {
    guard (1...ExportDocument.currentVersion).contains(doc.version) else {
      throw RestoreError.unsupportedVersion(doc.version)
    }

    for r in doc.profiles {
      let p = Profile()
      context.insert(p)
      p.uuid = r.uuid
      p.createdAt = r.createdAt
      p.birthYear = r.birthYear
      p.sexRaw = r.sexRaw
      p.heightCm = r.heightCm
      p.activityRaw = r.activityRaw
      p.experienceRaw = r.experienceRaw
      p.unitSystemRaw = r.unitSystemRaw
      p.rhythmGoal = r.rhythmGoal
      p.checkInWeekday = r.checkInWeekday
      p.dayStartHour = r.dayStartHour
      p.cycleMode = r.cycleMode
      p.exclusions = r.exclusions
      p.numbersLight = r.numbersLight
      p.hideLockScreenNumbers = r.hideLockScreenNumbers
      p.screeningRaw = r.screeningRaw
      p.medicalConditionReported = r.medicalConditionReported
      p.coachingPaused = r.coachingPaused
      p.waistOptIn = r.waistOptIn
      p.quietHoursStart = r.quietHoursStart
      p.quietHoursEnd = r.quietHoursEnd
      p.coachingStartDayKey = r.coachingStartDayKey
      p.onboardingCompletedAt = r.onboardingCompletedAt
      p.disclaimerSeenAt = r.disclaimerSeenAt
      p.dismissedPrompts = r.dismissedPrompts
      p.rhythmWeeksHighWater = r.rhythmWeeksHighWater
    }

    for r in doc.targetSets {
      let t = TargetSet(effectiveDayKey: r.effectiveDayKey, createdAt: r.createdAt)
      context.insert(t)
      t.uuid = r.uuid
      t.calories = r.calories
      t.caloriesMin = r.caloriesMin
      t.caloriesMax = r.caloriesMax
      t.protein = r.protein
      t.proteinMin = r.proteinMin
      t.proteinMax = r.proteinMax
      t.fat = r.fat
      t.fatMin = r.fatMin
      t.fatMax = r.fatMax
      t.bandModeRaw = r.bandModeRaw
      t.bandMin = r.bandMin
      t.bandMax = r.bandMax
      t.sourceRaw = r.sourceRaw
      t.reason = r.reason
      t.verdictRaw = r.verdictRaw
      t.inputsJSON = r.inputsJSON
      t.importKey = r.importKey
    }

    var foods: [UUID: Food] = [:]
    for r in doc.foods {
      let f = Food(
        name: r.name, kcal: r.kcal, protein: r.protein, carbs: r.carbs, fat: r.fat,
        basis: .per100g, unitName: r.unitName)
      context.insert(f)
      f.uuid = r.uuid
      f.basisRaw = r.basisRaw
      f.gramsPerUnit = r.gramsPerUnit
      f.barcode = r.barcode
      f.originRaw = r.originRaw
      f.isLiquid = r.isLiquid
      f.isTopper = r.isTopper
      f.maxPortion = r.maxPortion
      f.neverSuggest = r.neverSuggest
      f.categories = r.categories
      f.price = r.price
      f.priceQuantity = r.priceQuantity
      f.archived = r.archived
      f.favourite = r.favourite
      f.createdAt = r.createdAt
      f.lastUsedAt = r.lastUsedAt
      f.lastQuantity = r.lastQuantity
      f.importKey = r.importKey
      foods[r.uuid] = f
    }
    func food(_ id: UUID?) -> Food? { id.flatMap { foods[$0] } }

    var meals: [UUID: Meal] = [:]
    for r in doc.meals {
      let m = Meal(name: r.name, sortOrder: r.sortOrder)
      context.insert(m)
      m.uuid = r.uuid
      m.archived = r.archived
      m.isStarter = r.isStarter
      m.createdAt = r.createdAt
      m.importKey = r.importKey
      meals[r.uuid] = m
    }
    for r in doc.mealComponents {
      let c = MealComponent(food: nil, quantity: r.quantity, sortOrder: r.sortOrder)
      context.insert(c)
      c.uuid = r.uuid
      c.food = food(r.foodID)
      c.meal = r.mealID.flatMap { meals[$0] }
    }

    var recipes: [UUID: BatchRecipe] = [:]
    for r in doc.batchRecipes {
      let b = BatchRecipe(name: r.name)
      context.insert(b)
      b.uuid = r.uuid
      b.cookedGrams = r.cookedGrams
      b.servings = r.servings
      b.createdAt = r.createdAt
      b.updatedAt = r.updatedAt
      b.resultFood = food(r.resultFoodID)
      recipes[r.uuid] = b
    }
    for r in doc.recipeIngredients {
      let i = RecipeIngredient(food: nil, quantity: r.quantity, sortOrder: r.sortOrder)
      context.insert(i)
      i.uuid = r.uuid
      i.food = food(r.foodID)
      i.recipe = r.recipeID.flatMap { recipes[$0] }
    }

    for r in doc.logEntries {
      let e = LogEntry(
        uuid: r.uuid, dayKey: r.dayKey, loggedAt: r.loggedAt, timeZoneID: r.timeZoneID)
      context.insert(e)
      e.food = food(r.foodID)
      e.foodName = r.foodName
      e.unitName = r.unitName
      e.quantity = r.quantity
      e.kcal = r.kcal
      e.protein = r.protein
      e.carbs = r.carbs
      e.fat = r.fat
      e.mealID = r.mealID
      e.mealName = r.mealName
      e.batchID = r.batchID
      e.isEstimate = r.isEstimate
      e.sourceRaw = r.sourceRaw
      e.importKey = r.importKey
    }

    for r in doc.dayStatuses {
      let s = DayStatus(dayKey: r.dayKey, completion: .unknown, updatedAt: r.updatedAt)
      context.insert(s)
      s.completionRaw = r.completionRaw
    }
    for r in doc.dayTags {
      let t = DayTag(dayKey: r.dayKey, kind: .sick, createdAt: r.createdAt)
      context.insert(t)
      t.uuid = r.uuid
      t.kindRaw = r.kindRaw
    }
    for r in doc.weighIns {
      let w = WeighIn(
        uuid: r.uuid, dayKey: r.dayKey, measuredAt: r.measuredAt, kg: r.kg, source: .manual)
      context.insert(w)
      w.sourceRaw = r.sourceRaw
      w.healthSampleID = r.healthSampleID
      w.importKey = r.importKey
    }
    for r in doc.bodyMeasurements {
      let b = BodyMeasurement(dayKey: r.dayKey, waistCm: r.waistCm, measuredAt: r.measuredAt)
      context.insert(b)
      b.uuid = r.uuid
    }

    var lifts: [UUID: Lift] = [:]
    for r in doc.lifts {
      let l = Lift(name: r.name, sortOrder: r.sortOrder)
      context.insert(l)
      l.uuid = r.uuid
      l.archived = r.archived
      lifts[r.uuid] = l
    }
    for r in doc.liftSets {
      let s = LiftSet(uuid: r.uuid, dayKey: r.dayKey, kg: r.kg, reps: r.reps, loggedAt: r.loggedAt)
      context.insert(s)
      s.lift = r.liftID.flatMap { lifts[$0] }
    }

    for r in doc.checkIns {
      let c = CheckIn(dayKey: r.dayKey, createdAt: r.createdAt)
      context.insert(c)
      c.uuid = r.uuid
      c.verdictRaw = r.verdictRaw
      c.pendingRaw = r.pendingRaw
      c.appetiteRaw = r.appetiteRaw
      c.inputsJSON = r.inputsJSON
      c.optionsJSON = r.optionsJSON
      c.chosenJSON = r.chosenJSON
    }

    var plans: [UUID: Plan] = [:]
    for r in doc.plans {
      let p = Plan(startDayKey: r.startDayKey, createdAt: r.createdAt)
      context.insert(p)
      p.uuid = r.uuid
      p.strategyRaw = r.strategyRaw
      p.itemsJSON = r.itemsJSON
      p.cueKindRaw = r.cueKindRaw
      p.cueMealID = r.cueMealID
      p.cueMinutes = r.cueMinutes
      p.latestMinutes = r.latestMinutes
      p.weekdays = r.weekdays
      p.stateRaw = r.stateRaw
      p.endDayKey = r.endDayKey
      plans[r.uuid] = p
    }
    for r in doc.planOccasions {
      let o = PlanOccasion(dayKey: r.dayKey, outcomeRaw: r.outcomeRaw)
      context.insert(o)
      o.uuid = r.uuid
      o.plan = r.planID.flatMap { plans[$0] }
    }

    try context.save()
  }
}

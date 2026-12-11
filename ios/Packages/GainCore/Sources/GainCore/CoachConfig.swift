import Foundation

/// Every threshold in 02-coach.md and 06-safety-privacy.md, with its default, in one value so
/// it can be tuned (02 intro). Logic never hard-codes a threshold that is listed here.
///
/// Units: kcal and grams are `Double`; counts, days, minutes and hours are `Int`; fractions
/// are `0...1` (`0.60` means 60 %). Percent-of-body-weight band values are percents
/// (`0.25` means 0.25 % per week).
///
/// Phase 1 and 2 use the starting-target, nutrition, weight-display, intake-day, rhythm and
/// safety values. The verdict, option, plan, strength and waist values are read by phase 3
/// and later; they live here now so the whole configuration is reviewed once.
public struct CoachConfig: Sendable, Hashable {
  public static let `default` = CoachConfig()

  public init() {}

  // MARK: Nutrition display (prototype `status_symbol`)

  /// A value outside a range by at most this fraction of the range's span is `close`.
  public var rangeCloseFraction = 0.10

  // MARK: Starting targets (02 §2)

  /// Calorie surplus over maintenance for novice and intermediate lifters.
  public var surplusNoviceIntermediate = 1.15
  /// Calorie surplus over maintenance for advanced lifters.
  public var surplusAdvanced = 1.10
  /// Calorie targets are rounded half-up to this step (kcal).
  public var calorieRounding = 50.0
  /// Calorie range: target minus this (kcal).
  public var caloriesRangeBelow = 100.0
  /// Calorie range: target plus this (kcal).
  public var caloriesRangeAbove = 200.0
  /// Protein target (g per kg body weight). A range to reach, not a number to maximise.
  public var proteinPerKg = 1.8
  public var proteinMinPerKg = 1.6
  public var proteinMaxPerKg = 2.2
  /// Fat target (g per kg body weight).
  public var fatPerKg = 1.0
  /// Fat range: target minus and plus this (g).
  public var fatRangeGrams = 15.0
  /// Settings may widen the fat range up to this (g per kg).
  public var fatMaxPerKgWidened = 1.5
  /// Carbs are derived; their soft range is the target plus or minus this fraction.
  public var carbsSoftRangeFraction = 0.15
  /// Gain band in kg per week (the prototype's band).
  public var bandKgMin = 0.25
  public var bandKgMax = 0.50
  /// Gain band in percent of body weight per week (settings option).
  public var bandPercentMin = 0.25
  public var bandPercentMax = 0.50

  // MARK: Weigh-ins (02 §3.1)

  /// Display trend smoothing per day: `trend += alpha * (weight - trend)`.
  public var trendSmoothing = 0.1
  /// A weigh-in further than this from the median of its neighbours is queried (kg).
  public var outlierThresholdKg = 2.5
  /// Neighbours used for the outlier median: up to this many before and this many after.
  public var outlierNeighboursEachSide = 3
  /// Neighbours must be within this many days of the weigh-in.
  public var outlierNeighbourWindowDays = 14
  /// The outlier query needs at least this many neighbours. Three, not two: with two, one bad
  /// reading drags the median and good days next to it get queried too (DECISIONS.md).
  public var outlierMinNeighbours = 3

  // MARK: Weight state (02 §3.2)

  /// Early estimate (the prototype rule): weigh-ins in the last N days.
  public var earlyWindowDays = 14
  public var earlyMinWeighIns = 2
  public var earlyMinSpanDays = 5
  /// Evaluation window (days), and in cycle mode.
  public var evaluationWindowDays = 21
  public var cycleEvaluationWindowDays = 28
  /// The window starts no earlier than this many days after the latest settle event.
  public var settleDays = 7
  /// Ready: at least this many weigh-ins spanning at least this many days.
  public var readyMinWeighIns = 6
  public var readyMinSpanDays = 14
  public var cycleReadyMinWeighIns = 8
  public var cycleReadyMinSpanDays = 21
  /// `noisy` when the slope's standard error exceeds this (kg per week) and a band edge lies
  /// within one standard error of the rate.
  public var noisyStandardErrorKgPerWeek = 0.15

  // MARK: Intake (02 §3.3, §3.4)

  /// A day is presumed complete with at least this many entries...
  public var presumedCompleteMinEntries = 3
  /// ...and at least this fraction of the calorie target, unless marked partial.
  public var presumedCompleteMinFraction = 0.60
  /// Question B needs this many usable days in the evaluation window.
  public var questionBMinUsableDays = 10
  /// Question A looks at the last N days and needs this many usable days there.
  public var questionAWindowDays = 7
  public var questionAMinUsableDays = 4
  /// `disrupted` when sick or travelling days cover more than this fraction of the window.
  public var disruptedFraction = 0.30

  // MARK: Expenditure estimate (02 §3.6)

  /// Convention for the energy in a kilogram gained (kcal per kg). Not a measurement.
  public var energyPerKg = 7700.0
  /// The observed estimate's weight rises from 0 at this many usable days...
  public var expenditureBlendStartDays = 10
  /// ...to 1 at this many usable days.
  public var expenditureBlendFullDays = 21
  /// The observed weight is multiplied by this when the rate is noisy.
  public var expenditureNoisyWeight = 0.5
  /// Ignore the observed estimate if it differs from the formula by more than this fraction.
  public var expenditureMaxDeviationFraction = 0.35

  // MARK: Verdicts and target changes (02 §4)

  /// Step size: `abs(mid - r) * stepFactor`, rounded half-up to `stepRounding`, clamped.
  public var stepFactor = 1100.0
  public var stepRounding = 50.0
  public var stepMin = 100.0
  public var stepMax = 250.0
  /// Food option size cap (kcal), and when eating felt hard.
  public var optionSizeDefault = 350.0
  public var optionSizeHardAppetite = 250.0
  /// At least this many days between target changes.
  public var minDaysBetweenChanges = 21
  /// Calories never above the expenditure estimate plus this (kcal).
  public var upperLimitAboveExpenditure = 800.0

  // MARK: Options and ranking (02 §6)

  /// An option's total must be within these fractions of the option size.
  public var optionTotalMinFraction = 0.80
  public var optionTotalMaxFraction = 1.20
  /// Practical amounts: grams in steps of this.
  public var optionGramStep = 5.0
  /// A unit food without `gramsPerUnit` counts as this many grams for volume.
  public var unitFoodAssumedGrams = 50.0
  /// Protein-aware: when protein is at or above its minimum prefer candidates with protein
  /// under this share of kcal; when below, prefer this share or more.
  public var lowProteinShareMax = 0.20
  public var highProteinShareMin = 0.25
  /// Learning counts occasions from the last N days only.
  public var learningWindowDays = 56
  public var neverTriedBonus = 0.15
  /// Bonus for liquid and topper options when eating felt hard.
  public var appetiteBonus = 0.10
  /// "You tend to follow this kind" needs this many planned occasions at this rate or better.
  public var tendToFollowMinOccasions = 6
  public var tendToFollowMinRate = 0.70
  /// Commitment framing: lead with what has been accumulated in the first N weeks.
  public var accumulatedFramingWeeks = 6

  // MARK: Plans and reminders (02 §7)

  /// The user picks at least this many plan days; default this many.
  public var planMinDays = 3
  public var planDefaultDays = 4
  /// A meal cue fires this many minutes after the meal is logged.
  public var cueDelayMinutes = 45
  /// An occasion is followed if matching food reaches this fraction of each quantity.
  public var followThroughMatchFraction = 0.80
  /// After this many planned occasions in a row not followed, ask once.
  public var missesBeforeAsk = 2
  /// Offer "make it permanent" at this follow rate over at least this many occasions.
  public var permanenceMinRate = 0.70
  public var permanenceMinOccasions = 6
  /// At most this many coach notifications a day.
  public var maxCoachNotificationsPerDay = 2
  /// No coach notifications from this hour until this hour (local, 24 h).
  public var quietHoursStart = 22
  public var quietHoursEnd = 8

  // MARK: Strength signal (02 §8)

  /// Epley is used for this rep range only.
  public var epleyMinReps = 1
  public var epleyMaxReps = 12
  /// Key lifts the user picks.
  public var keyLiftsMin = 3
  public var keyLiftsMax = 5
  /// Per lift: at least this many sessions across this many weeks within the lookback.
  public var strengthMinSessions = 3
  public var strengthMinWeeks = 3
  public var strengthLookbackWeeks = 6
  /// The best of the last N weeks is compared with the best of the earlier weeks.
  public var strengthRecentWeeks = 2
  /// Median change across lifts: up at or above +this, down at or below -this.
  public var strengthChangeFraction = 0.02
  /// In the first N weeks of lift logging a rising signal is phrased cautiously.
  public var strengthCautiousWeeks = 8

  // MARK: Waist (02 §8, 06)

  /// Waist note when waist rose by more than this many cm per kg gained...
  public var waistCmPerKg = 2.0
  /// ...over the last N weeks.
  public var waistLookbackWeeks = 8
  /// Waist measurement at most once per this many days ("monthly at most").
  public var waistMinDaysBetween = 28

  // MARK: Weekly rhythm (02 §9)

  public var rhythmGoalDefault = 5
  public var rhythmGoalMin = 3
  public var rhythmGoalMax = 7
  /// Check-in weekday, `Calendar` numbering (1 = Sunday).
  public var checkInWeekdayDefault = 1

  // MARK: Preset library (food questionnaire)

  /// Meals offered for each slot (breakfast, lunch, snack, dinner, evening snack).
  public var presetMealsPerSlot = 3
  /// Meals the person picked as favourites are always offered, up to this many in all.
  public var presetMaxMeals = 24
  /// Batch recipes offered.
  public var presetBatchCount = 4
  /// Ranking weights: a picked favourite meal, each picked favourite ingredient in a meal, and
  /// how close a meal's energy is to its slot's share of the calorie target (0 to 1 of this).
  public var presetFavouriteMealWeight = 10.0
  public var presetIngredientWeight = 2.0
  public var presetEnergyFitWeight = 1.0
  /// The share of the day's calories a meal in each slot is compared with, in `MealSlot`
  /// order: breakfast, lunch, snack, dinner, evening snack.
  public var presetSlotShares = [0.25, 0.30, 0.10, 0.28, 0.07]

  // MARK: Safety (06)

  /// Targets, coach, check-ins, waist and rate verdicts need at least this age.
  public var adultAge = 18
  /// Doctor prompt below this BMI.
  public var lowBMI = 18.5
  /// Doctor prompt for unplanned loss: trend below this (kg per week)...
  public var unplannedLossKgPerWeek = -0.5
  /// Doctor prompt for fast gain: trend above this (kg per week)...
  public var fastGainKgPerWeek = 1.0
  /// ...sustained over this many days.
  public var doctorPromptTrendDays = 21
}

import Foundation
import GainCore
import GainUI

// The words and numbers of the Method screen ("How the numbers work"). Every threshold shown is
// read from `CoachConfig` and every worked example is computed by the same GainCore code the
// app runs, so this page cannot drift from the app. docs/ios/08-method.md is its specification.

/// How firmly a topic stands on published work, in one phrase.
enum MethodBasis {
  case publishedMethod, publishedEquation, plainArithmetic, appDesign, mixed

  var label: String {
    switch self {
    case .publishedMethod:
      String(localized: "Published method", comment: "Method screen: what a topic rests on.")
    case .publishedEquation:
      String(
        localized: "Published equation and conventions",
        comment: "Method screen: what a topic rests on.")
    case .plainArithmetic:
      String(localized: "Plain arithmetic", comment: "Method screen: what a topic rests on.")
    case .appDesign:
      String(localized: "This app's own design", comment: "Method screen: what a topic rests on.")
    case .mixed:
      String(
        localized: "Published ideas, this app's thresholds",
        comment: "Method screen: what a topic rests on.")
    }
  }
}

enum MethodTopicID: String, CaseIterable, Identifiable {
  case targets, trend, rate, oddWeighIns, foodMath, presets, coachPlanned, limits
  var id: String { rawValue }
}

/// One equation: a title, the lines of the formula, what its symbols mean, and a plain-language
/// reading for VoiceOver.
struct MethodEquation {
  var title: String
  var lines: [String]
  var legend: [String] = []
  var spoken: String
}

/// A worked example. `showsEnergy` marks figures in calories, which numbers-light mode hides
/// until the person asks (06).
struct MethodExample {
  var title: String
  var lines: [String]
  var showsEnergy = false
}

struct MethodContent {
  var plain: [String]
  var equations: [MethodEquation] = []
  var example: MethodExample?
  var limits: [String] = []
}

struct MethodTopic: Identifiable {
  let id: MethodTopicID
  let title: String
  let summary: String
  let systemImage: String
  let basis: MethodBasis
  let isActive: Bool
  let sourceIDs: [String]

  var sources: [MethodSource] { sourceIDs.compactMap(MethodSources.source) }
}

enum MethodCatalog {
  static var topics: [MethodTopic] {
    [
      MethodTopic(
        id: .targets,
        title: String(localized: "Your starting targets", comment: "Method topic."),
        summary: String(
          localized: "Where your calories, protein and fat come from.",
          comment: "Method topic summary."),
        systemImage: "target", basis: .publishedEquation, isActive: true,
        sourceIDs: ["mifflin1990", "activity", "merrillwatt1973", "iraki2019", "morton2018"]),
      MethodTopic(
        id: .trend,
        title: String(localized: "The trend line", comment: "Method topic."),
        summary: String(
          localized: "Why the line is smoother than your scale.", comment: "Method topic summary."),
        systemImage: "chart.line.uptrend.xyaxis", basis: .publishedMethod, isActive: true,
        sourceIDs: ["brown1959", "holt2004", "muth1960", "fpp3", "hackersdiet"]),
      MethodTopic(
        id: .rate,
        title: String(localized: "Your rate of change", comment: "Method topic."),
        summary: String(
          localized: "How kilograms per week are worked out, and how sure we are.",
          comment: "Method topic summary."),
        systemImage: "speedometer", basis: .publishedMethod, isActive: true,
        sourceIDs: ["leastsquares", "drapersmith"]),
      MethodTopic(
        id: .oddWeighIns,
        title: String(localized: "Odd weigh-ins", comment: "Method topic."),
        summary: String(
          localized: "How a mistyped weight is noticed, and why nothing is deleted.",
          comment: "Method topic summary."),
        systemImage: "questionmark.circle", basis: .mixed, isActive: true,
        sourceIDs: ["tukey1977", "hampel1974"]),
      MethodTopic(
        id: .foodMath,
        title: String(localized: "Foods, meals and batch recipes", comment: "Method topic."),
        summary: String(
          localized: "The arithmetic behind every food and recipe figure.",
          comment: "Method topic summary."),
        systemImage: "fork.knife", basis: .plainArithmetic, isActive: true,
        sourceIDs: ["merrillwatt1973"]),
      MethodTopic(
        id: .presets,
        title: String(localized: "The preset meals", comment: "Method topic."),
        summary: String(
          localized: "Where they come from and how yours are chosen.",
          comment: "Method topic summary."),
        systemImage: "list.bullet.rectangle", basis: .appDesign, isActive: true,
        sourceIDs: ["fdc", "merrillwatt1973"]),
      MethodTopic(
        id: .limits,
        title: String(localized: "What these numbers can't do", comment: "Method topic."),
        summary: String(
          localized: "Honest limits, and what stays your call.", comment: "Method topic summary."),
        systemImage: "exclamationmark.bubble", basis: .plainArithmetic, isActive: true,
        sourceIDs: []),
      MethodTopic(
        id: .coachPlanned,
        title: String(localized: "Coming with the coach", comment: "Method topic."),
        summary: String(
          localized: "Rules planned for weekly check-ins. Not active yet.",
          comment: "Method topic summary."),
        systemImage: "clock", basis: .mixed, isActive: false,
        sourceIDs: ["wishnofsky1958", "hall2008", "epley1985", "lesuer1997"]),
    ]
  }

  static func topic(_ id: MethodTopicID) -> MethodTopic? {
    topics.first { $0.id == id }
  }
}

// MARK: - Content

enum MethodContentBuilder {
  static func content(for id: MethodTopicID, config: CoachConfig = .default) -> MethodContent {
    switch id {
    case .targets: targets(config)
    case .trend: trend(config)
    case .rate: rate(config)
    case .oddWeighIns: oddWeighIns(config)
    case .foodMath: foodMath(config)
    case .presets: presets(config)
    case .coachPlanned: coachPlanned(config)
    case .limits: limits()
    }
  }

  // MARK: Formatting

  static func decimal(_ value: Double, _ digits: Int = 1) -> String {
    value.formatted(.number.precision(.fractionLength(digits)).locale(.autoupdatingCurrent))
  }

  static func signed(_ value: Double, _ digits: Int = 2) -> String {
    value.formatted(
      .number.precision(.fractionLength(digits)).sign(strategy: .always())
        .locale(.autoupdatingCurrent))
  }

  /// A trimmed number such as 0.1, 1.15 or 7,700 for formulas.
  static func plain(_ value: Double) -> String {
    value.formatted(
      .number.precision(.fractionLength(0...3)).grouping(.never).locale(.autoupdatingCurrent))
  }

  static func whole(_ value: Double) -> String { GainFormat.number(value) }

  // MARK: Targets

  private static func targets(_ c: CoachConfig) -> MethodContent {
    let novice = (c.surplusNoviceIntermediate - 1) * 100
    let advanced = (c.surplusAdvanced - 1) * 100
    let inputs = BodyInputs(
      weightKg: 70, heightCm: 175, age: 25, sex: .male, activity: .moderate, experience: .novice)
    let proposal = StartingTargets.propose(inputs, config: c)
    let values = proposal.values
    let carbs = Nutrition.carbsTarget(
      calories: values.calories, protein: values.protein, fat: values.fat)
    return MethodContent(
      plain: [
        String(
          localized:
            "Your resting energy use, called BMR, is estimated with the Mifflin–St Jeor equation: a published formula fitted to measurements of healthy adults.",
          comment: "Method: targets."),
        String(
          localized:
            "That is multiplied by an activity factor from \(plain(ActivityLevel.sedentary.multiplier)) to \(plain(ActivityLevel.high.multiplier)) to estimate maintenance: the calories that would keep your weight steady. The factors are a long-standing convention, not a measurement of you.",
          comment: "Method: targets. Arguments: lowest and highest activity factor."),
        String(
          localized:
            "Your calorie target is maintenance plus a surplus of \(plain(novice)) % (\(plain(advanced)) % if you are an advanced lifter), rounded to the nearest \(whole(c.calorieRounding)) kcal. Protein is \(plain(c.proteinPerKg)) g per kg of body weight (range \(plain(c.proteinMinPerKg)) to \(plain(c.proteinMaxPerKg))), fat is \(plain(c.fatPerKg)) g per kg, and carbs are whatever energy is left.",
          comment:
            "Method: targets. Arguments: surplus percentages, rounding step, protein and fat grams per kg."
        ),
        String(
          localized:
            "The weekly gain band is \(plain(c.bandKgMin)) to \(plain(c.bandKgMax)) kg a week, or the same figures as a percent of body weight if you choose that. The percent version follows published guidance for lifters in a building phase, which suggests gaining about 0.25 to 0.5 % of body weight a week and more slowly the more advanced you are. The kilogram version is this app's original default.",
          comment: "Method: targets, the gain band."),
      ],
      equations: [
        MethodEquation(
          title: String(localized: "Resting energy (BMR)", comment: "Method equation."),
          lines: ["BMR = 10 × kg + 6.25 × cm − 5 × age + s"],
          legend: [
            String(
              localized: "s is +5 for the male formula and −161 for the female formula.",
              comment: "Method legend."),
            String(
              localized: "If you chose not to say, s is the midpoint, −78.",
              comment: "Method legend."),
          ],
          spoken: String(
            localized:
              "BMR equals ten times weight in kilograms, plus six point two five times height in centimetres, minus five times age, plus a constant that depends on the formula.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "Maintenance and target", comment: "Method equation."),
          lines: [
            "maintenance = BMR × activity factor",
            "target = maintenance × \(plain(c.surplusNoviceIntermediate))   (advanced: × \(plain(c.surplusAdvanced)))",
          ],
          spoken: String(
            localized:
              "Maintenance equals BMR times an activity factor. The target is maintenance times the surplus.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "Protein, fat and carbs", comment: "Method equation."),
          lines: [
            "protein = \(plain(c.proteinPerKg)) g × kg",
            "fat = \(plain(c.fatPerKg)) g × kg",
            "carbs = (target − 4 × protein − 9 × fat) ÷ 4",
          ],
          legend: [
            String(
              localized: "4, 4 and 9 are the kilocalories in a gram of protein, carbs and fat.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "Carbs are the calories left after protein at four calories a gram and fat at nine, divided by four.",
            comment: "Method equation read aloud.")),
      ],
      example: MethodExample(
        title: String(
          localized:
            "Example: 70 kg, 175 cm, age 25, male formula, moderately active, novice lifter",
          comment: "Method example heading."),
        lines: [
          "BMR = 10 × 70 + 6.25 × 175 − 5 × 25 + 5 = \(whole(proposal.bmr))",
          "maintenance = \(whole(proposal.bmr)) × \(plain(ActivityLevel.moderate.multiplier)) = \(whole(proposal.maintenance))",
          "target = \(whole(proposal.maintenance)) × \(plain(c.surplusNoviceIntermediate)) → \(whole(values.calories)) kcal",
          "protein = \(plain(c.proteinPerKg)) × 70 = \(whole(values.protein)) g",
          "fat = \(plain(c.fatPerKg)) × 70 = \(whole(values.fat)) g",
          "carbs = (\(whole(values.calories)) − 4 × \(whole(values.protein)) − 9 × \(whole(values.fat))) ÷ 4 = \(whole(carbs)) g",
        ], showsEnergy: true),
      limits: [
        String(
          localized:
            "Formulas describe averages across many people. Your own resting energy can be higher or lower, so the app compares the target with what your weight actually does and lets you edit every number.",
          comment: "Method limit."),
        String(
          localized:
            "Targets are never set below a floor tied to your BMR, and never far above your maintenance estimate.",
          comment: "Method limit."),
      ])
  }

  // MARK: Trend

  private static func trend(_ c: CoachConfig) -> MethodContent {
    let alpha = c.trendSmoothing
    let halfLife = log(0.5) / log(1 - alpha)
    let lag = (1 - alpha) / alpha
    let base = DayKey(year: 2026, month: 3, day: 1)
    let kg: [Double] = [70.0, 70.4, 69.8, 71.2, 70.5, 70.3, 70.9]
    let points = kg.enumerated().map {
      WeightPoint(day: base.adding(days: $0.offset), kg: $0.element)
    }
    let trend = WeightMath.smoothedTrend(points, alpha: alpha)
    let lines = zip(kg, trend).enumerated().map { index, pair in
      "day \(index + 1):  weigh-in \(decimal(pair.0))  →  trend \(decimal(pair.1.kg, 2))"
    }
    return MethodContent(
      plain: [
        String(
          localized:
            "Your weight moves a kilo or more from day to day with water, salt and food still being digested. The trend line smooths that out with an exponentially weighted moving average: each weigh-in moves the line \(plain(alpha * 100)) % of the way towards it.",
          comment: "Method: trend. Argument: smoothing percent."),
        String(
          localized:
            "Older weigh-ins fade gradually. A reading from \(decimal(halfLife)) days ago counts half as much as today's. The price of a smooth line is delay: it trails a steady change by about \(decimal(lag, 0)) days.",
          comment: "Method: trend. Arguments: half-life in days, lag in days."),
        String(
          localized:
            "If you skip days, the line takes one step for each missing day, so a gap never makes it jump.",
          comment: "Method: trend, gaps."),
      ],
      equations: [
        MethodEquation(
          title: String(localized: "Each weigh-in", comment: "Method equation."),
          lines: ["trend = trend + α × (weigh-in − trend)", "α = \(plain(alpha))"],
          legend: [
            String(
              localized: "α, called alpha, is the share of the gap closed by each new weigh-in.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "The new trend equals the old trend plus alpha times the difference between the weigh-in and the old trend. Alpha is \(plain(alpha)).",
            comment: "Method equation read aloud. Argument: alpha.")),
        MethodEquation(
          title: String(localized: "After a gap of g days", comment: "Method equation."),
          lines: ["trend = trend + (1 − (1 − α)^g) × (weigh-in − trend)"],
          legend: [
            String(
              localized: "This equals taking g ordinary daily steps towards the same weight.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "After a gap of g days the trend moves by one minus one minus alpha to the power g, times the difference.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "Memory", comment: "Method equation."),
          lines: [
            "half-life = ln 0.5 ÷ ln(1 − α) = \(decimal(halfLife)) days",
            "lag behind a steady change = (1 − α) ÷ α = \(decimal(lag, 0)) days",
          ],
          spoken: String(
            localized:
              "The half-life is \(decimal(halfLife)) days and the line lags a steady change by about \(decimal(lag, 0)) days.",
            comment: "Method equation read aloud. Arguments: half-life and lag.")),
      ],
      example: MethodExample(
        title: String(
          localized: "Example: seven daily weigh-ins in kg", comment: "Method example heading."),
        lines: lines),
      limits: [
        String(
          localized:
            "The value \(plain(alpha)) is a common, practical choice, not a result from a study. A smaller value would be smoother and slower.",
          comment: "Method limit. Argument: alpha."),
        String(
          localized:
            "The line shows direction. It follows water as well as tissue, and cannot tell them apart.",
          comment: "Method limit."),
      ])
  }

  // MARK: Rate

  private static func rate(_ c: CoachConfig) -> MethodContent {
    let base = DayKey(year: 2026, month: 3, day: 1)
    let offsets = [0, 2, 4, 7, 9, 11, 14]
    let kg: [Double] = [70.0, 70.1, 70.5, 70.4, 70.9, 71.0, 71.3]
    let points = zip(offsets, kg).map { WeightPoint(day: base.adding(days: $0), kg: $1) }
    let weekly = WeightMath.weeklyRate(points)
    let xs = offsets.map(Double.init)
    let error = (WeightMath.slopeStandardError(xs: xs, ys: kg) ?? 0) * 7
    return MethodContent(
      plain: [
        String(
          localized:
            "The rate is the slope of a straight line fitted through your weigh-ins by least squares, the method published by Legendre in 1805 and Gauss in 1809. The slope is kilograms per day, so it is multiplied by 7.",
          comment: "Method: rate."),
        String(
          localized:
            "It uses your raw weigh-ins, not the smoothed line, because smoothing would delay and blur the answer.",
          comment: "Method: rate."),
        String(
          localized:
            "Next to the rate sits its standard error: roughly how far the true rate could be from the estimate, given how much your weigh-ins scatter. It shrinks with more weigh-ins and a longer span.",
          comment: "Method: rate, standard error."),
        String(
          localized:
            "A rate is shown, labelled as an early estimate, only when there are at least \(c.earlyMinWeighIns) weigh-ins in the last \(c.earlyWindowDays) days spanning at least \(c.earlyMinSpanDays) days. Before that, you see no rate rather than a shaky one.",
          comment: "Method: rate. Arguments: minimum weigh-ins, window days, minimum span days."),
      ],
      equations: [
        MethodEquation(
          title: String(localized: "The rate", comment: "Method equation."),
          lines: [
            "b = Σ (x − x̄)(y − ȳ) ÷ Σ (x − x̄)²",
            "rate = 7 × b   (kg per week)",
          ],
          legend: [
            String(
              localized: "x is the day number, y is the weight, and x̄ and ȳ are their averages.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "The slope is the sum of day differences times weight differences, divided by the sum of squared day differences. The weekly rate is seven times the slope.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "How sure", comment: "Method equation."),
          lines: ["SE = √( Σ residual² ÷ (n − 2) ÷ Σ (x − x̄)² ) × 7"],
          legend: [
            String(
              localized:
                "n is the number of weigh-ins. A residual is how far a weigh-in sits from the line.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "The standard error is the square root of the summed squared residuals divided by n minus two and by the summed squared day differences, times seven.",
            comment: "Method equation read aloud.")),
      ],
      example: MethodExample(
        title: String(
          localized: "Example: seven weigh-ins over 14 days", comment: "Method example heading."),
        lines: [
          "days: 0, 2, 4, 7, 9, 11, 14",
          "kg: \(kg.map { decimal($0) }.joined(separator: ", "))",
          "rate = \(signed(weekly)) kg per week",
          "standard error = ±\(decimal(error, 2)) kg per week",
        ]),
      limits: [
        String(
          localized:
            "Day-to-day weight changes are not fully independent, because water lingers for a few days. The true uncertainty is therefore probably somewhat larger than the standard error says. Treat the rate as a guide, not a verdict.",
          comment: "Method limit."),
        String(
          localized:
            "A rate over two weeks can be moved by one salty meal. Longer windows are steadier and slower.",
          comment: "Method limit."),
      ])
  }

  // MARK: Odd weigh-ins

  private static func oddWeighIns(_ c: CoachConfig) -> MethodContent {
    MethodContent(
      plain: [
        String(
          localized:
            "When you log a weight, the app compares it with the median of the weigh-ins around it: up to \(c.outlierNeighboursEachSide) before and \(c.outlierNeighboursEachSide) after, each within \(c.outlierNeighbourWindowDays) days, and at least \(c.outlierMinNeighbours) of them. If it is more than \(decimal(c.outlierThresholdKg)) kg away, the app asks whether it is right.",
          comment:
            "Method: odd weigh-ins. Arguments: neighbours each side, window days, minimum neighbours, threshold."
        ),
        String(
          localized:
            "The median is used instead of the average because one wrong reading barely moves it. That is the idea behind robust statistics.",
          comment: "Method: odd weigh-ins."),
        String(
          localized:
            "A flagged weigh-in is only ever a question. It is never deleted or changed without you.",
          comment: "Method: odd weigh-ins."),
      ],
      equations: [
        MethodEquation(
          title: String(localized: "The check", comment: "Method equation."),
          lines: ["ask if |weigh-in − median(neighbours)| > \(decimal(c.outlierThresholdKg)) kg"],
          spoken: String(
            localized:
              "The app asks when the weigh-in differs from the median of its neighbours by more than \(decimal(c.outlierThresholdKg)) kilograms.",
            comment: "Method equation read aloud. Argument: threshold.")
        )
      ],
      limits: [
        String(
          localized:
            "The median idea is established. The \(decimal(c.outlierThresholdKg)) kg line and the neighbour counts are this app's choices, picked to catch typing slips without nagging.",
          comment: "Method limit. Argument: threshold.")
      ])
  }

  // MARK: Food math

  private static func foodMath(_ c: CoachConfig) -> MethodContent {
    MethodContent(
      plain: [
        String(
          localized:
            "A food stores its energy and macros per 100 g, or per unit for things like an egg or a slice of bread. Logging an amount scales those values. A meal is the sum of its foods.",
          comment: "Method: food math."),
        String(
          localized:
            "A batch recipe adds up its ingredients and divides by the cooked weight, to give a food per 100 g, or by the number of servings, to give a food per serving.",
          comment: "Method: food math, recipes."),
        String(
          localized:
            "A daily figure outside its range by up to \(percentText(c.rangeCloseFraction)) of the range's width counts as close, not as off.",
          comment: "Method: food math, close status. Argument: percent."),
      ],
      equations: [
        MethodEquation(
          title: String(localized: "Logging an amount", comment: "Method equation."),
          lines: [
            "per-100 g food:  value × grams ÷ 100",
            "per-unit food:  value × count",
          ],
          spoken: String(
            localized:
              "For a food per hundred grams, the value times the grams divided by one hundred. For a food per unit, the value times the count.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "Batch recipes", comment: "Method equation."),
          lines: [
            "per 100 g = Σ ingredients × 100 ÷ cooked grams",
            "per serving = Σ ingredients ÷ servings",
          ],
          spoken: String(
            localized:
              "Per hundred grams is the summed ingredients times one hundred divided by the cooked grams. Per serving is the summed ingredients divided by the servings.",
            comment: "Method equation read aloud.")),
      ],
      limits: [
        String(
          localized:
            "Cooked weight changes with how you cook, so a recipe is only as exact as the weight you enter.",
          comment: "Method limit.")
      ])
  }

  private static func percentText(_ fraction: Double) -> String {
    GainFormat.percent(fraction)
  }

  // MARK: Presets

  private static func presets(_ c: CoachConfig) -> MethodContent {
    let shares = c.presetSlotShares.map { GainFormat.percent($0) }
    let slotShares = zip(MealSlot.allCases, shares).map { slot, share in
      "\(slot.rawValue) \(share)"
    }.joined(separator: " · ")
    return MethodContent(
      plain: [
        String(
          localized:
            "The preset foods use rounded, typical values for plain ingredients. Most are close to a USDA FoodData Central entry, and a few starter foods differ more. They are not brand values, none come from a recipe website, and they are not measured for your food. Edit any food to match what you buy.",
          comment: "Method: presets."),
        String(
          localized:
            "Each preset meal is a list of foods and amounts. Whether a meal suits a diet is never typed by hand: it is worked out from the foods inside it, so a vegan or gluten-free filter cannot miss an ingredient that is tagged on a food.",
          comment: "Method: presets."),
        String(
          localized:
            "From your answers, the app keeps only meals that pass every restriction, ranks them by your favourites and by how well each meal's energy fits its part of the day, and offers the top \(c.presetMealsPerSlot) for each part of the day. Meals you picked as favourites are always included.",
          comment: "Method: presets. Argument: meals per part of the day."),
      ],
      equations: [
        MethodEquation(
          title: String(localized: "Ranking", comment: "Method equation."),
          lines: [
            "score = \(plain(c.presetFavouriteMealWeight)) × favourite meal + \(plain(c.presetIngredientWeight)) × favourite ingredients in it + \(plain(c.presetEnergyFitWeight)) × energy fit",
            "energy fit = max(0, 1 − |meal kcal ÷ (daily target × share) − 1|)",
            slotShares,
          ],
          legend: [
            String(
              localized:
                "Share is the part of your daily calories a meal in that slot is compared with. Without a target, energy fit is left out.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "A meal scores ten for being a favourite, two for each favourite ingredient, and up to one for how well its energy fits its part of the day.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "Checking the data", comment: "Method equation."),
          lines: ["kcal ≈ 4 × protein + 4 × carbs + 9 × fat   (within 15 %)"],
          legend: [
            String(
              localized:
                "Every preset food is tested to agree with its own macros using these factors.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "Calories should be close to four times protein plus four times carbs plus nine times fat.",
            comment: "Method equation read aloud.")),
      ],
      limits: [
        String(
          localized:
            "Diet matching follows the ingredients in each meal. Packaged food can contain more, so please keep reading labels if you have an allergy.",
          comment: "Method limit."),
        String(
          localized:
            "Gluten-free leaves out oats as well as wheat, because oats are often not certified. Vegan leaves out honey.",
          comment: "Method limit."),
      ])
  }

  // MARK: Planned

  private static func coachPlanned(_ c: CoachConfig) -> MethodContent {
    let band = "\(plain(c.bandKgMin))–\(plain(c.bandKgMax))"
    return MethodContent(
      plain: [
        String(
          localized:
            "The Coach tab is still being built. These are the rules planned for it, written down now so you can read them before they ever act on your numbers.",
          comment: "Method: planned coach."),
        String(
          localized:
            "Nothing below changes your targets today. When it does, you will see why, with these numbers, and you decide whether to accept.",
          comment: "Method: planned coach."),
      ],
      equations: [
        MethodEquation(
          title: String(localized: "Weekly look", comment: "Method equation."),
          lines: [
            "compare rate r with the band \(band) kg a week",
            "wait \(c.settleDays) days after a change, then use up to \(c.evaluationWindowDays) days of weigh-ins",
            "needs ≥ \(c.readyMinWeighIns) weigh-ins over ≥ \(c.readyMinSpanDays) days",
          ],
          spoken: String(
            localized:
              "The weekly look compares your rate with the band, after a settling period, and only with enough weigh-ins.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "Size of a step", comment: "Method equation."),
          lines: [
            "S = clamp( round\(whole(c.stepRounding))( |mid − r| × \(whole(c.stepFactor)) ), \(whole(c.stepMin)), \(whole(c.stepMax)) ) kcal",
            "mid = (band low + band high) ÷ 2",
          ],
          legend: [
            String(
              localized:
                "1,100 is roughly 7,700 ÷ 7: kilocalories per kilogram, spread over a week.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "A step is the distance from the middle of the band times \(whole(c.stepFactor)), rounded to \(whole(c.stepRounding)) and kept between \(whole(c.stepMin)) and \(whole(c.stepMax)) calories.",
            comment: "Method equation read aloud. Arguments: factor, rounding, minimum, maximum.")),
        MethodEquation(
          title: String(localized: "Energy balance", comment: "Method equation."),
          lines: [
            "observed use = intake − r × \(whole(c.energyPerKg)) ÷ 7",
            "estimate = w × observed + (1 − w) × formula",
          ],
          legend: [
            String(
              localized:
                "\(whole(c.energyPerKg)) kcal per kg is a convention, not a measurement. w grows from 0 to 1 as you log more usable days.",
              comment: "Method legend. Argument: kcal per kg.")
          ],
          spoken: String(
            localized:
              "Observed energy use is intake minus the rate times the energy per kilogram, divided by seven. The estimate blends it with the formula.",
            comment: "Method equation read aloud.")),
        MethodEquation(
          title: String(localized: "Strength estimate", comment: "Method equation."),
          lines: [
            "1RM ≈ weight × (1 + reps ÷ 30)   for \(c.epleyMinReps) to \(c.epleyMaxReps) reps"
          ],
          legend: [
            String(
              localized: "1RM is the heaviest weight you could lift once. The Epley formula.",
              comment: "Method legend.")
          ],
          spoken: String(
            localized:
              "Estimated one-rep max is the weight times one plus the repetitions divided by thirty.",
            comment: "Method equation read aloud.")),
      ],
      limits: [
        String(
          localized:
            "The energy in a kilogram of weight change is not a constant. It depends on how much of the change is fat and how much is lean tissue, so the figure is only used for estimates and never for large steps.",
          comment: "Method limit."),
        String(
          localized:
            "Step sizes are capped at \(whole(c.stepMax)) kcal on purpose, and a target only changes if you say yes.",
          comment: "Method limit."),
      ])
  }

  // MARK: Limits

  private static func limits() -> MethodContent {
    MethodContent(
      plain: [
        String(
          localized:
            "These are estimates. Each formula describes an average over many people, and you are one person.",
          comment: "Method: limits."),
        String(
          localized:
            "A scale measures total weight. The app never claims to measure muscle or fat.",
          comment: "Method: limits."),
        String(
          localized:
            "Water, salt, sleep and training move your weight from day to day. A few weeks of weigh-ins say far more than any single morning.",
          comment: "Method: limits."),
        String(
          localized:
            "Nothing here is medical advice. If your weight changes faster than you expected, or anything about eating worries you, please talk with a doctor.",
          comment: "Method: limits."),
        String(
          localized:
            "The app proposes and shows its reasons. You decide, and you can edit every number.",
          comment: "Method: limits."),
      ])
  }
}

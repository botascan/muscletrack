import Foundation
import Testing

@testable import GainCore

@Suite("Starting targets (02 §2)")
struct StartingTargetsTests {
  private func inputs(
    _ kg: Double, _ cm: Double, _ age: Int, _ sex: SexOption, _ activity: ActivityLevel,
    _ experience: TrainingExperience
  ) -> BodyInputs {
    BodyInputs(
      weightKg: kg, heightCm: cm, age: age, sex: sex, activity: activity, experience: experience)
  }

  // MARK: BMR and maintenance

  @Test func mifflinStJeorWithSexOffsets() {
    // Male: 10*70 + 6.25*175 - 5*25 + 5 = 700 + 1093.75 - 125 + 5 = 1673.75.
    #expect(StartingTargets.bmr(weightKg: 70, heightCm: 175, age: 25, sex: .male) == 1673.75)
    // Female: 10*60 + 6.25*165 - 5*30 - 161 = 600 + 1031.25 - 150 - 161 = 1320.25.
    #expect(StartingTargets.bmr(weightKg: 60, heightCm: 165, age: 30, sex: .female) == 1320.25)
    // Prefer not to say: 10*80 + 6.25*180 - 5*40 - 78 = 800 + 1125 - 200 - 78 = 1647.
    #expect(StartingTargets.bmr(weightKg: 80, heightCm: 180, age: 40, sex: .preferNotToSay) == 1647)
  }

  @Test func sexOffsetsDifferByTheFormulaConstants() {
    let male = StartingTargets.bmr(weightKg: 70, heightCm: 175, age: 25, sex: .male)
    let female = StartingTargets.bmr(weightKg: 70, heightCm: 175, age: 25, sex: .female)
    let unspecified = StartingTargets.bmr(
      weightKg: 70, heightCm: 175, age: 25, sex: .preferNotToSay)
    #expect(male - female == 166)  // +5 - (-161)
    #expect(male - unspecified == 83)  // +5 - (-78)
  }

  @Test(arguments: [
    (ActivityLevel.sedentary, 1200.0), (.light, 1375), (.moderate, 1550), (.high, 1725),
  ])
  func maintenanceUsesActivityMultiplier(activity: ActivityLevel, expected: Double) {
    #expect(StartingTargets.maintenance(bmr: 1000, activity: activity) == expected)
  }

  // MARK: Worked examples (computed by hand)

  @Test func maleModerateNovice() {
    // BMR 1673.75. Maintenance 1673.75 * 1.55 = 2594.3125.
    // Calories 2594.3125 * 1.15 = 2983.459375 -> /50 = 59.67 -> 60 -> 3000. Range 2900-3200.
    // Protein 1.8*70 = 126 (1.6*70 = 112 to 2.2*70 = 154). Fat 70 (55 to 85).
    // Carbs (3000 - 4*126 - 9*70) / 4 = (3000 - 504 - 630) / 4 = 466.5.
    let p = StartingTargets.propose(inputs(70, 175, 25, .male, .moderate, .novice))
    #expect(p.bmr == 1673.75)
    #expect(p.maintenance == 1673.75 * 1.55)
    #expect([p.values.calories, p.values.caloriesMin, p.values.caloriesMax] == [3000, 2900, 3200])
    #expect([p.values.protein, p.values.proteinMin, p.values.proteinMax] == [126, 112, 154])
    #expect([p.values.fat, p.values.fatMin, p.values.fatMax] == [70, 55, 85])
    #expect(p.values.carbs == 466.5)
    #expect(p.bandMode == .kgPerWeek)
    #expect([p.bandMin, p.bandMax] == [0.25, 0.50])
    #expect(!p.suggestPercentBand)
  }

  @Test func femaleSedentaryIntermediate() {
    // BMR 1320.25. Maintenance 1320.25 * 1.2 = 1584.3.
    // Calories 1584.3 * 1.15 = 1821.945 -> /50 = 36.44 -> 36 -> 1800. Range 1700-2000.
    // Protein 108 (96 to 132). Fat 60 (45 to 75). Carbs (1800 - 432 - 540) / 4 = 207.
    let p = StartingTargets.propose(inputs(60, 165, 30, .female, .sedentary, .intermediate))
    #expect([p.values.calories, p.values.caloriesMin, p.values.caloriesMax] == [1800, 1700, 2000])
    #expect([p.values.protein, p.values.proteinMin, p.values.proteinMax] == [108, 96, 132])
    #expect([p.values.fat, p.values.fatMin, p.values.fatMax] == [60, 45, 75])
    #expect(p.values.carbs == 207)
    #expect(!p.suggestPercentBand)
  }

  @Test func preferNotToSayHighAdvanced() {
    // BMR 1647. Maintenance 1647 * 1.725 = 2841.075.
    // Calories 2841.075 * 1.10 = 3125.1825 -> /50 = 62.50365 -> 63 -> 3150. Range 3050-3350.
    // Protein 144 (128 to 176). Fat 80 (65 to 95). Carbs (3150 - 576 - 720) / 4 = 463.5.
    let p = StartingTargets.propose(inputs(80, 180, 40, .preferNotToSay, .high, .advanced))
    #expect([p.values.calories, p.values.caloriesMin, p.values.caloriesMax] == [3150, 3050, 3350])
    #expect([p.values.protein, p.values.proteinMin, p.values.proteinMax] == [144, 128, 176])
    #expect([p.values.fat, p.values.fatMin, p.values.fatMax] == [80, 65, 95])
    #expect(p.values.carbs == 463.5)
    #expect(p.suggestPercentBand)
  }

  @Test func maleLightNovice() {
    // BMR 10*65 + 6.25*170 - 5*20 + 5 = 650 + 1062.5 - 100 + 5 = 1617.5.
    // Maintenance 1617.5 * 1.375 = 2224.0625. Calories 2224.0625 * 1.15 = 2557.671875
    // -> /50 = 51.15 -> 51 -> 2550. Range 2450-2750. Protein 117 (104 to 143). Fat 65 (50 to 80).
    // Carbs (2550 - 468 - 585) / 4 = 374.25.
    let p = StartingTargets.propose(inputs(65, 170, 20, .male, .light, .novice))
    #expect([p.values.calories, p.values.caloriesMin, p.values.caloriesMax] == [2550, 2450, 2750])
    #expect([p.values.protein, p.values.proteinMin, p.values.proteinMax] == [117, 104, 143])
    #expect([p.values.fat, p.values.fatMin, p.values.fatMax] == [65, 50, 80])
    #expect(p.values.carbs == 374.25)
  }

  @Test func caloriesRoundHalfUpAtExactlyHalfway() {
    // BMR 10*100 + 6.25*180 - 5*26 + 5 = 1000 + 1125 - 130 + 5 = 2000.
    // Maintenance 2000 * 1.375 = 2750. Calories 2750 * 1.10 = 3025 -> exactly halfway -> 3050
    // (banker's rounding would give 3000).
    let p = StartingTargets.propose(inputs(100, 180, 26, .male, .light, .advanced))
    #expect(p.bmr == 2000)
    #expect(p.maintenance == 2750)
    #expect(p.values.calories == 3050)
    #expect([p.values.caloriesMin, p.values.caloriesMax] == [2950, 3250])
    // Protein 180 (160 to 220), fat 100 (85 to 115), carbs (3050 - 720 - 900) / 4 = 357.5.
    #expect([p.values.protein, p.values.proteinMin, p.values.proteinMax] == [180, 160, 220])
    #expect([p.values.fat, p.values.fatMin, p.values.fatMax] == [100, 85, 115])
    #expect(p.values.carbs == 357.5)
  }

  @Test func advancedSurplusIsTenPercentOthersFifteen() {
    // Same body (BMR 2000, maintenance 2750): x1.15 = 3162.5 -> 3150; x1.10 = 3025 -> 3050.
    let novice = StartingTargets.propose(inputs(100, 180, 26, .male, .light, .novice))
    let intermediate = StartingTargets.propose(inputs(100, 180, 26, .male, .light, .intermediate))
    let advanced = StartingTargets.propose(inputs(100, 180, 26, .male, .light, .advanced))
    #expect(novice.values.calories == 3150)
    #expect(intermediate.values.calories == 3150)
    #expect(advanced.values.calories == 3050)
  }

  @Test func proteinAndFatRoundHalfUpToWholeGrams() {
    // 72.5 kg: protein 130.5 -> 131, min 116, max 159.5 -> 160; fat 72.5 -> 73 (58 to 88).
    let p = StartingTargets.propose(inputs(72.5, 178, 22, .male, .moderate, .novice))
    #expect([p.values.protein, p.values.proteinMin, p.values.proteinMax] == [131, 116, 160])
    #expect([p.values.fat, p.values.fatMin, p.values.fatMax] == [73, 58, 88])
  }

  @Test func carbsAreDerivedWithSoftRange() {
    let p = StartingTargets.propose(inputs(70, 175, 25, .male, .moderate, .novice))
    // 466.5 * 0.85 = 396.525; 466.5 * 1.15 = 536.475.
    #expect(abs(p.values.carbsMin - 396.525) < 1e-9)
    #expect(abs(p.values.carbsMax - 536.475) < 1e-9)
  }

  @Test func fatMinimumNeverNegative() {
    let p = StartingTargets.propose(inputs(10, 100, 30, .female, .sedentary, .novice))
    #expect(p.values.fat == 10)
    #expect(p.values.fatMin == 0)
    #expect(p.values.fatMax == 25)
  }

  // MARK: Band

  @Test func percentBandModeUsesPercentDefaults() {
    let p = StartingTargets.propose(
      inputs(60, 165, 30, .female, .sedentary, .intermediate), bandMode: .percentPerWeek)
    #expect(p.bandMode == .percentPerWeek)
    #expect([p.bandMin, p.bandMax] == [0.25, 0.50])
  }

  @Test func suggestPercentBandOnlyForAdvanced() {
    for experience in TrainingExperience.allCases {
      let p = StartingTargets.propose(inputs(70, 175, 25, .male, .moderate, experience))
      #expect(p.suggestPercentBand == (experience == .advanced))
    }
  }

  @Test func noPercentSuggestionWhenPercentBandAlreadyChosen() {
    let p = StartingTargets.propose(
      inputs(70, 175, 25, .male, .moderate, .advanced), bandMode: .percentPerWeek)
    #expect(!p.suggestPercentBand)
  }

  @Test func proposalUsesConfig() {
    var config = CoachConfig.default
    config.surplusNoviceIntermediate = 1.20
    config.calorieRounding = 100
    config.caloriesRangeBelow = 50
    config.caloriesRangeAbove = 150
    config.proteinPerKg = 2.0
    config.fatRangeGrams = 10
    config.bandKgMin = 0.2
    config.bandKgMax = 0.4
    // Maintenance 2750 * 1.20 = 3300 -> 3300. Range 3250-3450. Protein 200. Fat 100 (90-110).
    let p = StartingTargets.propose(inputs(100, 180, 26, .male, .light, .novice), config: config)
    #expect([p.values.calories, p.values.caloriesMin, p.values.caloriesMax] == [3300, 3250, 3450])
    #expect(p.values.protein == 200)
    #expect([p.values.fatMin, p.values.fatMax] == [90, 110])
    #expect([p.bandMin, p.bandMax] == [0.2, 0.4])
  }

  @Test func proposalIsCodable() throws {
    let p = StartingTargets.propose(inputs(70, 175, 25, .male, .moderate, .novice))
    let data = try JSONEncoder().encode(p)
    #expect(try JSONDecoder().decode(TargetProposal.self, from: data) == p)
  }
}

@Suite("Band")
struct BandTests {
  @Test func kgModeIsUnchanged() {
    #expect(Band.kgPerWeek(mode: .kgPerWeek, min: 0.25, max: 0.5, bodyWeightKg: 60) == 0.25...0.5)
  }

  @Test func percentModeConvertsWithBodyWeight() {
    // 60 kg: 0.25 % = 0.15 kg, 0.50 % = 0.30 kg. 80 kg: 0.20 to 0.40.
    let light = Band.kgPerWeek(mode: .percentPerWeek, min: 0.25, max: 0.5, bodyWeightKg: 60)
    #expect(abs(light.lowerBound - 0.15) < 1e-12)
    #expect(abs(light.upperBound - 0.30) < 1e-12)
    let heavier = Band.kgPerWeek(mode: .percentPerWeek, min: 0.25, max: 0.5, bodyWeightKg: 80)
    #expect(abs(heavier.lowerBound - 0.20) < 1e-12)
    #expect(abs(heavier.upperBound - 0.40) < 1e-12)
  }

  @Test func reversedBoundsStillFormAValidRange() {
    #expect(Band.kgPerWeek(mode: .kgPerWeek, min: 0.5, max: 0.25, bodyWeightKg: 70) == 0.25...0.5)
  }

  @Test func zeroBodyWeightInPercentModeIsZero() {
    #expect(Band.kgPerWeek(mode: .percentPerWeek, min: 0.25, max: 0.5, bodyWeightKg: 0) == 0...0)
  }
}

@Suite("CoachConfig defaults (02, 06)")
struct CoachConfigTests {
  @Test func phaseOneAndTwoDefaults() {
    let c = CoachConfig.default
    #expect(c.presumedCompleteMinEntries == 3)
    #expect(c.presumedCompleteMinFraction == 0.60)
    #expect(c.trendSmoothing == 0.1)
    #expect(c.outlierThresholdKg == 2.5)
    #expect(c.outlierNeighboursEachSide == 3)
    #expect(c.outlierNeighbourWindowDays == 14)
    #expect(c.outlierMinNeighbours == 3)
    #expect([c.earlyWindowDays, c.earlyMinWeighIns, c.earlyMinSpanDays] == [14, 2, 5] as [Int])
    #expect([c.proteinPerKg, c.proteinMinPerKg, c.proteinMaxPerKg] == [1.8, 1.6, 2.2])
    #expect([c.fatPerKg, c.fatRangeGrams, c.fatMaxPerKgWidened] == [1.0, 15, 1.5])
    #expect(
      [c.surplusNoviceIntermediate, c.surplusAdvanced, c.calorieRounding] == [1.15, 1.10, 50])
    #expect(
      [c.caloriesRangeBelow, c.caloriesRangeAbove, c.carbsSoftRangeFraction] == [100, 200, 0.15])
    #expect(
      [c.bandKgMin, c.bandKgMax, c.bandPercentMin, c.bandPercentMax] == [0.25, 0.5, 0.25, 0.5])
    #expect(c.rangeCloseFraction == 0.10)
    #expect([c.rhythmGoalDefault, c.rhythmGoalMin, c.rhythmGoalMax] == [5, 3, 7] as [Int])
    #expect(c.checkInWeekdayDefault == 1)
    #expect(c.adultAge == 18)
    #expect(c.lowBMI == 18.5)
    #expect([c.unplannedLossKgPerWeek, c.fastGainKgPerWeek] == [-0.5, 1.0])
    #expect(c.doctorPromptTrendDays == 21)
  }

  @Test func phaseThreeDefaults() {
    let c = CoachConfig.default
    #expect(
      [c.evaluationWindowDays, c.cycleEvaluationWindowDays, c.settleDays] == [21, 28, 7] as [Int])
    #expect([c.readyMinWeighIns, c.readyMinSpanDays] == [6, 14] as [Int])
    #expect([c.cycleReadyMinWeighIns, c.cycleReadyMinSpanDays] == [8, 21] as [Int])
    #expect(c.noisyStandardErrorKgPerWeek == 0.15)
    #expect(c.disruptedFraction == 0.30)
    #expect(
      [c.questionBMinUsableDays, c.questionAWindowDays, c.questionAMinUsableDays] == [10, 7, 4]
        as [Int])
    #expect(c.energyPerKg == 7700)
    #expect([c.expenditureBlendStartDays, c.expenditureBlendFullDays] == [10, 21] as [Int])
    #expect(c.expenditureNoisyWeight == 0.5)
    #expect(c.expenditureMaxDeviationFraction == 0.35)
    #expect([c.stepFactor, c.stepRounding, c.stepMin, c.stepMax] == [1100, 50, 100, 250])
    #expect([c.optionSizeDefault, c.optionSizeHardAppetite] == [350, 250])
    #expect([c.optionTotalMinFraction, c.optionTotalMaxFraction] == [0.80, 1.20])
    #expect([c.optionGramStep, c.unitFoodAssumedGrams] == [5, 50])
    #expect([c.lowProteinShareMax, c.highProteinShareMin] == [0.20, 0.25])
    #expect(c.minDaysBetweenChanges == 21)
    #expect(c.upperLimitAboveExpenditure == 800)
    #expect(c.learningWindowDays == 56)
    #expect([c.neverTriedBonus, c.appetiteBonus] == [0.15, 0.10])
    #expect(c.tendToFollowMinOccasions == 6)
    #expect(c.tendToFollowMinRate == 0.70)
    #expect(c.accumulatedFramingWeeks == 6)
    #expect([c.planMinDays, c.planDefaultDays] == [3, 4] as [Int])
    #expect(c.cueDelayMinutes == 45)
    #expect(c.followThroughMatchFraction == 0.80)
    #expect(c.missesBeforeAsk == 2)
    #expect(c.permanenceMinRate == 0.70)
    #expect(c.permanenceMinOccasions == 6)
    #expect(c.maxCoachNotificationsPerDay == 2)
    #expect([c.quietHoursStart, c.quietHoursEnd] == [22, 8] as [Int])
    #expect(
      [c.epleyMinReps, c.epleyMaxReps, c.keyLiftsMin, c.keyLiftsMax] == [1, 12, 3, 5] as [Int])
    #expect(
      [c.strengthMinSessions, c.strengthMinWeeks, c.strengthLookbackWeeks] == [3, 3, 6] as [Int])
    #expect(c.strengthRecentWeeks == 2)
    #expect(c.strengthChangeFraction == 0.02)
    #expect(c.strengthCautiousWeeks == 8)
    #expect(c.waistCmPerKg == 2.0)
    #expect([c.waistLookbackWeeks, c.waistMinDaysBetween] == [8, 28] as [Int])
  }

  @Test func defaultEqualsFreshValueAndIsTunable() {
    #expect(CoachConfig() == .default)
    var tuned = CoachConfig.default
    tuned.stepMax = 200
    #expect(tuned != .default)
  }
}

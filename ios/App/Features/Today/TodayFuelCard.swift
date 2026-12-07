import GainCore
import GainUI
import SwiftUI

/// The fuel card at the top of Today (03 Today): what is still to eat, in one glance.
///
/// Content, not glass: it sits in a list row on the solid grouped background. Nothing turns
/// red for eating; going past the maximum is stated neutrally.
struct TodayFuelCard: View {
  let fuel: FuelCardModel
  let isToday: Bool
  /// Bumped when the target is reached; drives the one small animation.
  let celebration: Int

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      switch fuel.mode {
      case .targets(let targets, let status):
        targetsContent(targets: targets, status: status)
      case .words(let targets, let status, let words):
        wordsContent(targets: targets, status: status, words: words)
      case .totals:
        totalsContent
      case .count:
        countContent
      }
    }
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("fuel-card")
  }

  // MARK: Adult with targets

  @ViewBuilder
  private func targetsContent(targets: TargetValues, status: FuelStatus) -> some View {
    if status.reachedTarget {
      fuelledHeadline
      Text(reachedDetail(targets: targets, status: status))
        .font(.subheadline)
        .foregroundStyle(TodayColor.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    } else {
      VStack(alignment: .leading, spacing: 2) {
        Text(GainFormat.number(status.kcalToGo))
          .font(.gainNumber(.largeTitle))
          .foregroundStyle(.primary)
        Text("kcal of fuel to go", comment: "Under the big number on the fuel card.")
          .font(.subheadline)
          .foregroundStyle(TodayColor.secondaryText)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("Fuel to go", comment: "VoiceOver label of the big number."))
      .accessibilityValue(GainFormat.kcalSpoken(status.kcalToGo))
      .accessibilityIdentifier("fuel-to-go")
    }
    FuelGauge(eaten: fuel.eaten.kcal, target: targets.calories)
    ProteinLine(eaten: fuel.eaten.protein, toGo: status.proteinToGo, status: status.protein)
    MacroLine(
      String(localized: "Carbs", comment: "Nutrient name."), eaten: fuel.eaten.carbs,
      target: targets.carbs, status: status.carbs, color: GainColor.macroCarbs)
    MacroLine(
      String(localized: "Fat", comment: "Nutrient name."), eaten: fuel.eaten.fat,
      target: targets.fat, status: status.fat, color: GainColor.macroFat)
  }

  private func reachedDetail(targets: TargetValues, status: FuelStatus) -> String {
    let eaten = GainFormat.kcal(fuel.eaten.kcal)
    if status.overMax {
      let top = GainFormat.kcal(targets.caloriesMax)
      return String(
        localized: "\(eaten) so far, above the top of the range (\(top)).",
        comment: "Fuel card past the calorie maximum. Neutral, never a warning. Args: kcal values."
      )
    }
    let target = GainFormat.kcal(targets.calories)
    return String(
      localized: "\(eaten) of \(target).",
      comment: "Fuel card once the target is reached, like 3,250 kcal of 3,200 kcal.")
  }

  private var fuelledHeadline: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "checkmark.seal.fill")
        .foregroundStyle(GainColor.accentFuel)
        .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : celebration)
        .accessibilityHidden(true)
      Text(MealsToGo.fuelled.text)
        .font(.title2.weight(.bold))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
    .accessibilityIdentifier("fuelled-for-today")
  }

  // MARK: Numbers-light

  @ViewBuilder
  private func wordsContent(targets: TargetValues, status: FuelStatus, words: MealsToGo)
    -> some View
  {
    if status.reachedTarget {
      fuelledHeadline
      if status.overMax {
        Text(
          "Past the top of today's range.",
          comment: "Numbers-light fuel card past the calorie maximum. Neutral."
        )
        .font(.subheadline)
        .foregroundStyle(TodayColor.secondaryText)
      }
    } else {
      Text(words.text)
        .font(.title2.weight(.bold))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("fuel-words")
    }
    FuelGauge(eaten: fuel.eaten.kcal, target: targets.calories, showsFigures: false)
  }

  // MARK: Without targets

  @ViewBuilder
  private var totalsContent: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(GainFormat.number(fuel.eaten.kcal))
        .font(.gainNumber(.largeTitle))
      Text(
        isToday
          ? String(localized: "kcal logged today", comment: "Under the total when no target.")
          : String(
            localized: "kcal logged on this day", comment: "Under the total on a past day.")
      )
      .font(.subheadline)
      .foregroundStyle(TodayColor.secondaryText)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Logged", comment: "VoiceOver label of the day's total."))
    .accessibilityValue(GainFormat.kcalSpoken(fuel.eaten.kcal))
    .accessibilityIdentifier("fuel-total")
    TotalsLine(macros: fuel.eaten)
  }

  private var countContent: some View {
    Text(TodayText.entryCount(fuel.entryCount))
      .font(.title2.weight(.bold))
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("fuel-count")
  }
}

/// "Protein  75 g · 80 g to go  ↓ Below range" (03 Today).
private struct ProteinLine: View {
  let eaten: Double
  let toGo: Double
  let status: RangeStatus

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .subheadline) private var swatchHeight: CGFloat = 16

  var body: some View {
    let stacked = dynamicTypeSize.isAccessibilitySize
    let layout =
      stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    layout {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Capsule()
          .fill(GainColor.macroProtein)
          .frame(width: 4, height: swatchHeight)
          .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
        Text("Protein", comment: "Nutrient name.")
          .font(.subheadline.weight(.medium))
      }
      if !stacked {
        Spacer(minLength: 8)
      }
      Text(amount)
        .font(.gainNumber(.subheadline))
      RangeStatusBadge(status)
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Protein", comment: "Nutrient name."))
    .accessibilityValue(spoken)
    .accessibilityIdentifier("protein-line")
  }

  private var amount: String {
    let eatenText = GainFormat.grams(eaten)
    guard toGo > 0 else { return eatenText }
    let toGoText = GainFormat.grams(toGo)
    return String(
      localized: "\(eatenText) · \(toGoText) to go",
      comment: "Protein on the fuel card, like 75 g · 80 g to go.")
  }

  private var spoken: String {
    let eatenText = GainFormat.gramsSpoken(eaten)
    let amount: String
    if toGo > 0 {
      let toGoText = GainFormat.gramsSpoken(toGo)
      amount = String(
        localized: "\(eatenText), \(toGoText) to go",
        comment: "VoiceOver: protein eaten, then protein to go.")
    } else {
      amount = eatenText
    }
    return String(
      localized: "\(amount), \(status.gainTitle)",
      comment: "VoiceOver: an amount, then its range status.")
  }
}

/// "Protein 75 g · Carbs 144 g · Fat 64 g" without targets or verdicts (06: under 18).
private struct TotalsLine: View {
  let macros: Macros

  var body: some View {
    let protein = GainFormat.grams(macros.protein)
    let carbs = GainFormat.grams(macros.carbs)
    let fat = GainFormat.grams(macros.fat)
    Text(
      "Protein \(protein) · Carbs \(carbs) · Fat \(fat)",
      comment: "Day totals without targets. Arguments are gram amounts."
    )
    .font(.gainNumber(.subheadline))
    .foregroundStyle(TodayColor.secondaryText)
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityLabel(
      Text(
        "Protein \(GainFormat.gramsSpoken(macros.protein)), carbs \(GainFormat.gramsSpoken(macros.carbs)), fat \(GainFormat.gramsSpoken(macros.fat))",
        comment: "VoiceOver: day totals without targets."))
  }
}

/// Short counted phrases used on Today.
enum TodayText {
  /// "Nothing logged yet", "1 entry logged", "4 entries logged".
  static func entryCount(_ count: Int) -> String {
    switch count {
    case ...0:
      String(localized: "Nothing logged yet", comment: "Fuel card without figures, no entries.")
    case 1:
      String(localized: "1 entry logged", comment: "Fuel card without figures, one entry.")
    default:
      String(
        localized: "\(count) entries logged",
        comment: "Fuel card without figures (numbers-light, no target), like 4 entries logged.")
    }
  }
}

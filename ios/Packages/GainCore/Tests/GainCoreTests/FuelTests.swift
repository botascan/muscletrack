import Foundation
import Testing

@testable import GainCore

@Suite("Fuel status")
struct FuelTests {
  private let targets = TargetValues.prototypeDefaults

  private func eaten(_ kcal: Double, p: Double = 0, c: Double = 0, f: Double = 0) -> Macros {
    Macros(kcal: kcal, protein: p, carbs: c, fat: f)
  }

  @Test func nothingEatenYet() {
    let s = Fuel.status(eaten: .zero, targets: targets)
    #expect(s.kcalToGo == 3200)
    #expect(s.progress == 0)
    #expect(!s.reachedTarget)
    #expect(!s.overMax)
    #expect(s.proteinToGo == 155)
    #expect([s.calories, s.protein, s.carbs, s.fat] == [.below, .below, .below, .below])
  }

  @Test func allFiveSeedMeals() {
    // The seed day: 2545.64 kcal, 172.76 P, 251.56 C, 93.60 F against 3200 (3100-3400).
    let s = Fuel.status(eaten: eaten(2545.64, p: 172.76, c: 251.56, f: 93.60), targets: targets)
    #expect(abs(s.kcalToGo - 654.36) < 1e-9)
    #expect(abs(s.progress - 2545.64 / 3200) < 1e-12)
    #expect(!s.reachedTarget)
    #expect(s.proteinToGo == 0)
    // Calories 554 below the minimum (> 30): below. Protein 12.76 over 160 (> 1): above.
    // Carbs 251.56 against 366.56-495.94: below. Fat 93.6 in 80-110.
    #expect([s.calories, s.protein, s.carbs, s.fat] == [.below, .above, .below, .inRange])
  }

  @Test func reachedExactlyAtTarget() {
    let at = Fuel.status(eaten: eaten(3200), targets: targets)
    #expect(at.reachedTarget)
    #expect(at.kcalToGo == 0)
    #expect(at.progress == 1)
    let under = Fuel.status(eaten: eaten(3199.99), targets: targets)
    #expect(!under.reachedTarget)
    #expect(abs(under.kcalToGo - 0.01) < 1e-9)
  }

  @Test func overMaxIsStrictlyAboveMaximum() {
    let atMax = Fuel.status(eaten: eaten(3400), targets: targets)
    #expect(!atMax.overMax)
    #expect(atMax.calories == .inRange)
    let over = Fuel.status(eaten: eaten(3401), targets: targets)
    #expect(over.overMax)
    #expect(over.progress == 1)
    #expect(over.kcalToGo == 0)
    #expect(over.calories == .close)
  }

  @Test func closeCaloriesBelowMinimum() {
    #expect(Fuel.status(eaten: eaten(3070), targets: targets).calories == .close)
    #expect(Fuel.status(eaten: eaten(3069), targets: targets).calories == .below)
  }

  @Test func proteinToGoNeverNegative() {
    #expect(Fuel.status(eaten: eaten(0, p: 100), targets: targets).proteinToGo == 55)
    #expect(Fuel.status(eaten: eaten(0, p: 155), targets: targets).proteinToGo == 0)
    #expect(Fuel.status(eaten: eaten(0, p: 200), targets: targets).proteinToGo == 0)
  }

  @Test func carbsAndFatUseTheirRanges() {
    let s = Fuel.status(eaten: eaten(0, c: 431.25, f: 79.9), targets: targets)
    #expect(s.carbs == .inRange)
    // Fat range 80-110, span 30, close within 3 g.
    #expect(s.fat == .close)
  }

  @Test func zeroCalorieTargetHasZeroProgress() {
    var zero = targets
    zero.calories = 0
    let s = Fuel.status(eaten: eaten(500), targets: zero)
    #expect(s.progress == 0)
    #expect(s.reachedTarget)
    #expect(s.kcalToGo == 0)
  }
}

import Foundation
import GainCore
import GainUI
import Testing

@testable import MuscleTrack

/// The Method screen is a promise that the page matches the app. These tests hold it to that:
/// every citation resolves, and the worked examples agree with the code they describe.
@MainActor
struct MethodContentTests {
  @Test func everyTopicHasContentAndResolvableSources() {
    let topics = MethodCatalog.topics
    #expect(Set(topics.map(\.id)).count == topics.count)
    #expect(Set(topics.map(\.id)) == Set(MethodTopicID.allCases))
    for topic in topics {
      let content = MethodContentBuilder.content(for: topic.id)
      #expect(!content.plain.isEmpty, "\(topic.id)")
      #expect(topic.sources.count == topic.sourceIDs.count, "\(topic.id) cites an unknown source")
      for equation in content.equations {
        #expect(!equation.lines.isEmpty && !equation.spoken.isEmpty, "\(topic.id)")
      }
    }
  }

  @Test func sourcesAreUniqueAndEveryOneIsCited() {
    let ids = MethodSources.all.map(\.id)
    #expect(Set(ids).count == ids.count)
    let cited = Set(MethodCatalog.topics.flatMap(\.sourceIDs))
    #expect(cited == Set(ids), "uncited: \(Set(ids).subtracting(cited))")
    for source in MethodSources.all {
      #expect(!source.citation.isEmpty)
    }
  }

  @Test func onlyTheCoachTopicIsMarkedNotActive() {
    let inactive = MethodCatalog.topics.filter { !$0.isActive }.map(\.id)
    #expect(inactive == [.coachPlanned])
  }

  @Test func thresholdsComeFromTheConfig() {
    var config = CoachConfig.default
    config.trendSmoothing = 0.2
    config.outlierThresholdKg = 3
    let trend = MethodContentBuilder.content(for: .trend, config: config)
    let alpha = "α = \(MethodContentBuilder.plain(0.2))"
    #expect(trend.equations.flatMap(\.lines).contains { $0.contains(alpha) })
    let odd = MethodContentBuilder.content(for: .oddWeighIns, config: config)
    let threshold = "> \(MethodContentBuilder.decimal(3)) kg"
    #expect(odd.equations.flatMap(\.lines).contains { $0.contains(threshold) })
  }

  @Test func targetsExampleMatchesStartingTargets() throws {
    let content = MethodContentBuilder.content(for: .targets)
    let example = try #require(content.example)
    #expect(example.showsEnergy)
    let proposal = StartingTargets.propose(
      BodyInputs(
        weightKg: 70, heightCm: 175, age: 25, sex: .male, activity: .moderate,
        experience: .novice))
    let text = example.lines.joined(separator: "\n")
    #expect(text.contains(GainFormat.number(proposal.bmr)))
    #expect(text.contains(GainFormat.number(proposal.maintenance)))
    #expect(text.contains(GainFormat.number(proposal.values.calories)))
  }

  @Test func rateExampleMatchesWeightMath() throws {
    let example = try #require(MethodContentBuilder.content(for: .rate).example)
    let base = DayKey(year: 2026, month: 3, day: 1)
    let offsets = [0, 2, 4, 7, 9, 11, 14]
    let kg: [Double] = [70.0, 70.1, 70.5, 70.4, 70.9, 71.0, 71.3]
    let points = zip(offsets, kg).map { WeightPoint(day: base.adding(days: $0), kg: $1) }
    let weekly = WeightMath.weeklyRate(points)
    let formatted = MethodContentBuilder.signed(weekly)
    #expect(example.lines.contains { $0.contains(formatted) }, "\(example.lines) vs \(formatted)")
    #expect(!example.showsEnergy)
  }

  @Test func trendExampleEndsAtTheTrendTheAppComputes() throws {
    let example = try #require(MethodContentBuilder.content(for: .trend).example)
    #expect(example.lines.count == 7)
    let base = DayKey(year: 2026, month: 3, day: 1)
    let kg: [Double] = [70.0, 70.4, 69.8, 71.2, 70.5, 70.3, 70.9]
    let points = kg.enumerated().map {
      WeightPoint(day: base.adding(days: $0.offset), kg: $0.element)
    }
    let last = try #require(WeightMath.smoothedTrend(points).last)
    #expect(example.lines.last?.contains(MethodContentBuilder.decimal(last.kg, 2)) == true)
  }

  @Test func plannedTopicIsLabelledAndUsesConfigFigures() throws {
    let topic = try #require(MethodCatalog.topic(.coachPlanned))
    #expect(!topic.isActive)
    let lines = MethodContentBuilder.content(for: .coachPlanned).equations.flatMap(\.lines)
    let config = CoachConfig.default
    #expect(lines.contains { $0.contains(GainFormat.number(config.stepMax)) })
    #expect(lines.contains { $0.contains(GainFormat.number(config.energyPerKg)) })
  }
}

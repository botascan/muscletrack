import XCTest

/// Progress (F11): the weight chart with the early rate for a steady gainer, the other
/// sections, the empty state, and the accessibility audit.
final class ProgressUITests: XCTestCase {
  @MainActor
  func testChartAndRateForASteadyGainer() throws {
    let app = FeatureUI.launch(self, extra: ["-persona", "steadyGainer"])
    FeatureUI.selectTab("Progress", in: app)

    let chart = app.descendants(matching: .any)["progress-weight-chart"].firstMatch
    XCTAssertTrue(chart.waitForExistence(timeout: 10), "No weight chart")
    let rate = app.staticTexts["progress-rate"]
    XCTAssertTrue(rate.waitForExistence(timeout: 5), "No rate line")
    XCTAssertTrue(
      rate.label.hasPrefix("Rate over the last 14 days: +")
        && rate.label.hasSuffix(" a week. Early estimate."),
      "Unexpected rate line: \(rate.label)")
    let summary = app.staticTexts["progress-weight-summary"]
    XCTAssertTrue(summary.label.contains("The trend line went from"), summary.label)
    try FeatureUI.audit(app, screen: "Progress, top", in: self)

    for identifier in ["progress-weeks", "progress-fuel-summary", "progress-targets"] {
      let element = app.descendants(matching: .any)[identifier].firstMatch
      FeatureUI.scrollTo(element, in: app)
      XCTAssertTrue(element.exists, "Missing \(identifier)")
    }
    let fuelChart = app.descendants(matching: .any)["progress-fuel-chart"].firstMatch
    XCTAssertTrue(fuelChart.exists, "No daily fuel chart")
    XCTAssertTrue(
      app.staticTexts["progress-fuel-summary"].label.hasPrefix("29 of the last 30 days logged"),
      app.staticTexts["progress-fuel-summary"].label)
    try FeatureUI.audit(app, screen: "Progress, bottom", in: self)
  }

  @MainActor
  func testEmptyStateBeforeTwoWeighIns() throws {
    let app = FeatureUI.launch(self)
    FeatureUI.selectTab("Progress", in: app)
    let empty = app.descendants(matching: .any)["progress-weight-empty"].firstMatch
    XCTAssertTrue(empty.waitForExistence(timeout: 10), "No empty state")
    let message = app.staticTexts.matching(
      NSPredicate(format: "label == %@", "Weigh in on a few mornings to see your trend.")
    ).firstMatch
    XCTAssertTrue(message.exists, "No empty-state message")
    XCTAssertFalse(app.descendants(matching: .any)["progress-weight-chart"].exists)
    XCTAssertFalse(app.staticTexts["progress-rate"].exists)
    XCTAssertTrue(app.buttons["progress-empty-weigh-in"].exists)
    try FeatureUI.audit(app, screen: "Progress, empty", in: self)
  }

  /// Evidence for Dynamic Type: Progress and the weigh-in sheet at the largest text size.
  @MainActor
  func testLargestTextSizeScreenshots() {
    let app = FeatureUI.launch(
      self, extra: ["-persona", "steadyGainer"] + FeatureUI.largestTextArguments)
    FeatureUI.selectTab("Progress", in: app)
    let rate = app.staticTexts["progress-rate"]
    FeatureUI.scrollTo(rate, in: app)
    XCTAssertTrue(rate.exists, "No rate line at the largest text size")
    FeatureUI.keepScreenshot(app, named: "Progress, AX XXXL", in: self)
    let weeks = app.descendants(matching: .any)["progress-weeks"].firstMatch
    FeatureUI.scrollTo(weeks, in: app)
    FeatureUI.keepScreenshot(app, named: "Progress weeks, AX XXXL", in: self)

    app.buttons["progress-weigh-in"].tap()
    XCTAssertTrue(app.textFields["weigh-in-field"].waitForExistence(timeout: 5))
    FeatureUI.keepScreenshot(app, named: "Weigh in, AX XXXL", in: self)
  }
}

import XCTest

/// The weigh-in sheet (F08): a weigh-in, then a second one the same day that says what it
/// replaces, and the accessibility audit.
final class WeightUITests: XCTestCase {
  @MainActor
  private func openWeighIn(_ app: XCUIApplication) -> XCUIElement {
    let button = app.buttons["progress-weigh-in"]
    XCTAssertTrue(button.waitForExistence(timeout: 10))
    button.tap()
    let field = app.textFields["weigh-in-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5), "The weigh-in sheet did not open")
    return field
  }

  @MainActor
  func testWeighInThenWeighInAgainShowsReplaces() throws {
    let app = FeatureUI.launch(self)
    FeatureUI.selectTab("Progress", in: app)

    var field = openWeighIn(app)
    XCTAssertTrue(
      app.descendants(matching: .any)["weigh-in-guidance"].firstMatch.exists, "No guidance line")
    XCTAssertFalse(app.staticTexts["weigh-in-replaces"].exists, "Nothing to replace yet")
    let date = app.descendants(matching: .any)["weigh-in-date"].firstMatch
    XCTAssertTrue(date.exists, "No date picker")
    try FeatureUI.audit(app, screen: "Weigh in", in: self)

    FeatureUI.replaceText(in: field, with: "70.2")
    app.buttons["weigh-in-save"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5), "The sheet did not close")

    field = openWeighIn(app)
    // The field opens with the last weight.
    XCTAssertEqual(field.value as? String, "70.2")
    let replaces = app.staticTexts["weigh-in-replaces"]
    XCTAssertTrue(replaces.waitForExistence(timeout: 5), "No replaces line")
    XCTAssertTrue(
      replaces.label.hasPrefix("Replaces 70.2 kg from "), "Unexpected text: \(replaces.label)")
    try FeatureUI.audit(app, screen: "Weigh in again", in: self)

    FeatureUI.replaceText(in: field, with: "70.6")
    app.buttons["weigh-in-save"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5), "The sheet did not close")

    // One weigh-in per day: the replacement is the day's weight.
    field = openWeighIn(app)
    XCTAssertEqual(field.value as? String, "70.6")
    XCTAssertTrue(app.staticTexts["weigh-in-replaces"].label.hasPrefix("Replaces 70.6 kg from "))
    app.buttons["weigh-in-cancel"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5))
  }

  @MainActor
  func testAWeightFarFromTheRecentOnesIsQueriedNotDropped() throws {
    let app = FeatureUI.launch(self, extra: ["-persona", "steadyGainer"])
    FeatureUI.selectTab("Progress", in: app)

    let field = openWeighIn(app)
    FeatureUI.replaceText(in: field, with: "95.0")
    app.buttons["weigh-in-save"].tap()

    let question = app.alerts.firstMatch
    XCTAssertTrue(question.waitForExistence(timeout: 5), "No outlier question")
    XCTAssertTrue(
      question.label.hasPrefix("That's ")
        && question.label.hasSuffix("from your recent weigh-ins."),
      "Unexpected title: \(question.label)")
    try FeatureUI.audit(app, screen: "Outlier question", in: self)
    question.buttons["Change"].tap()
    XCTAssertTrue(question.waitForNonExistence(timeout: 5))
    XCTAssertTrue(field.exists, "Change keeps the sheet open")

    app.buttons["weigh-in-save"].tap()
    XCTAssertTrue(question.waitForExistence(timeout: 5), "Asked again for the same value")
    question.buttons["Save"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5), "Saving anyway closes the sheet")
  }
}

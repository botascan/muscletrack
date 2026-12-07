import XCTest

/// Settings (03 Settings, phase 2): opens and passes the audit, a manual target change shows
/// in history, the subscreens pass the audit, delete all data returns to onboarding, and the
/// Developer menu loads a persona. Fresh in-memory store, onboarding skipped, day 2026-12-06.
final class SettingsUITests: XCTestCase {
  @MainActor
  private func launchApp() -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    // A fixed locale, so the figures read "3,250" whatever the simulator's region is.
    app.launchArguments = [
      "-ui-testing", "-skip-onboarding", "-today", "2026-12-06",
      "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    return app
  }

  @MainActor
  private func audit(_ app: XCUIApplication, screen: String = #function) throws {
    try AccessibilityAudit.run(app, screen: screen)
  }

  @MainActor
  private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// Label and value together (combined rows put text in either).
  @MainActor
  private func text(_ element: XCUIElement) -> String {
    element.label + " " + ((element.value as? String) ?? "")
  }

  /// Swipes the list up until `target` can be tapped.
  @MainActor
  private func scrollTo(_ target: XCUIElement, in app: XCUIApplication) {
    var swipes = 0
    while !(target.exists && target.isHittable), swipes < 10 {
      app.swipeUp()
      swipes += 1
    }
  }

  @MainActor
  private func tap(_ app: XCUIApplication, _ identifier: String) {
    let target = element(app, identifier)
    scrollTo(target, in: app)
    XCTAssertTrue(target.waitForExistence(timeout: 5), "Missing \(identifier)")
    target.tap()
  }

  @MainActor
  private func openSettings(_ app: XCUIApplication) {
    let avatar = app.buttons["settings-button"]
    XCTAssertTrue(avatar.waitForExistence(timeout: 10))
    avatar.tap()
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
  }

  @MainActor
  private func back(_ app: XCUIApplication) {
    app.navigationBars.buttons.element(boundBy: 0).tap()
  }

  // MARK: Tests

  @MainActor
  func testSettingsOpensAndPassesTheAudit() throws {
    let app = launchApp()
    openSettings(app)
    XCTAssertTrue(element(app, "settings-targets").exists)
    try audit(app)
    app.swipeUp()
    try audit(app)
    app.swipeUp()
    try audit(app)
  }

  @MainActor
  func testManualTargetChangeAppearsInHistory() throws {
    let app = launchApp()
    openSettings(app)
    tap(app, "settings-targets")
    XCTAssertTrue(app.navigationBars["Targets and band"].waitForExistence(timeout: 5))
    let rows = app.descendants(matching: .any).matching(identifier: "settings-history-row")
    XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
    XCTAssertEqual(rows.count, 1)
    try audit(app)

    tap(app, "settings-targets-edit")
    let calories = element(app, "settings-calories")
    XCTAssertTrue(calories.waitForExistence(timeout: 5))
    try audit(app)
    let increment =
      calories.buttons["Increment"].exists
      ? calories.buttons["Increment"] : calories.buttons.element(boundBy: 1)
    increment.tap()
    XCTAssertTrue(
      String(describing: calories.value ?? "").contains("3,250"),
      "Calories: \(String(describing: calories.value)) \(calories.debugDescription)")
    tap(app, "settings-target-save")

    XCTAssertTrue(app.navigationBars["Targets and band"].waitForExistence(timeout: 5))
    // History is at the bottom of the list, which loads its rows lazily.
    app.swipeUp()
    let predicate = NSPredicate(format: "count == 2")
    expectation(for: predicate, evaluatedWith: rows)
    waitForExpectations(timeout: 5)
    XCTAssertTrue(rows.element(boundBy: 0).label.contains("Changed in Settings"))
    XCTAssertTrue(rows.element(boundBy: 0).label.contains("3,250"))
  }

  @MainActor
  func testSubscreensPassTheAudit() throws {
    let app = launchApp()
    openSettings(app)
    for (identifier, title) in [
      ("settings-profile", "Profile and units"),
      ("settings-exclusions", "Never suggest"),
      ("settings-wellbeing", "Eating and health"),
      ("settings-about", "About"),
    ] {
      tap(app, identifier)
      XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), "No \(title)")
      try audit(app)
      back(app)
      XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }
  }

  @MainActor
  func testScreeningYesInSettingsTurnsNumbersLightOn() throws {
    let app = launchApp()
    openSettings(app)
    let numbersLight = app.switches["settings-numbers-light"]
    scrollTo(numbersLight, in: app)
    XCTAssertEqual(numbersLight.value as? String, "0")
    tap(app, "settings-wellbeing")
    tap(app, "settings-screening-yes")
    XCTAssertTrue(element(app, "settings-screening-message").waitForExistence(timeout: 5))
    try audit(app)
    back(app)
    scrollTo(numbersLight, in: app)
    XCTAssertEqual(numbersLight.value as? String, "1")
  }

  @MainActor
  func testDeleteAllDataReturnsToOnboarding() throws {
    let app = launchApp()
    openSettings(app)
    tap(app, "settings-delete-all")
    let confirm = app.buttons.matching(
      NSPredicate(
        format:
          "identifier == 'settings-delete-confirm' OR (label == 'Delete all data' AND identifier != 'settings-delete-all')"
      )
    ).firstMatch
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'are not deleted'")).firstMatch
        .exists)
    confirm.tap()
    XCTAssertTrue(app.buttons["onboarding-get-started"].waitForExistence(timeout: 10))
  }

  @MainActor
  func testDeveloperMenuLoadsAPersona() throws {
    let app = launchApp()
    openSettings(app)
    tap(app, "settings-developer")
    XCTAssertTrue(app.navigationBars["Developer"].waitForExistence(timeout: 5))
    XCTAssertTrue(text(element(app, "debug-today")).contains("2026-12-06"))
    try audit(app)

    tap(app, "debug-clock-forward-day")
    XCTAssertTrue(text(element(app, "debug-today")).contains("2026-12-07"))
    tap(app, "debug-clock-reset")
    XCTAssertTrue(text(element(app, "debug-today")).contains("2026-12-06"))

    let persona = element(app, "debug-persona-steadyGainer")
    scrollTo(persona, in: app)
    persona.tap()
    let confirm = app.buttons.matching(
      NSPredicate(
        format: "identifier == 'debug-persona-confirm' OR label == 'Load steadyGainer'")
    ).firstMatch
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    confirm.tap()
    let status = element(app, "debug-status")
    scrollTo(status, in: app)
    XCTAssertTrue(status.waitForExistence(timeout: 10))
    XCTAssertEqual(status.label, "Loaded steadyGainer.")
  }
}

import XCTest

/// Shell-level UI tests: launch, the four tabs, the Log sheet, Settings, and the
/// accessibility audit (03 Accessibility). Every test starts from an in-memory store with
/// onboarding skipped.
final class ShellUITests: XCTestCase {
  @MainActor
  private func launchApp() -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-ui-testing", "-skip-onboarding"]
    app.launch()
    return app
  }

  @MainActor
  func testFourTabsExist() {
    let app = launchApp()
    for name in ["Today", "Progress", "Coach", "Food"] {
      XCTAssertTrue(app.tabBars.buttons[name].waitForExistence(timeout: 10), "Missing tab \(name)")
    }
    for name in ["Progress", "Coach", "Food", "Today"] {
      app.tabBars.buttons[name].tap()
      XCTAssertTrue(app.tabBars.buttons[name].isSelected, "Tab \(name) not selected")
    }
  }

  @MainActor
  func testLogAccessoryOpensTheLogSheet() {
    let app = launchApp()
    let log = app.buttons["log-accessory"]
    XCTAssertTrue(log.waitForExistence(timeout: 10))
    log.tap()

    let sheetTitle = app.navigationBars["Log"]
    XCTAssertTrue(sheetTitle.waitForExistence(timeout: 5))
    dismissSheet(in: app, closeButton: "close-log", title: sheetTitle)
    XCTAssertTrue(log.waitForExistence(timeout: 5))
  }

  @MainActor
  func testAvatarOpensSettings() {
    let app = launchApp()
    let avatar = app.buttons["settings-button"]
    XCTAssertTrue(avatar.waitForExistence(timeout: 10))
    avatar.tap()

    let sheetTitle = app.navigationBars["Settings"]
    XCTAssertTrue(sheetTitle.waitForExistence(timeout: 5))
    dismissSheet(in: app, closeButton: "close-settings", title: sheetTitle)
    XCTAssertTrue(avatar.waitForExistence(timeout: 5))
  }

  @MainActor
  func testAccessibilityAuditOnEachTab() throws {
    let app = launchApp()
    XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
    for name in ["Today", "Progress", "Coach", "Food"] {
      app.tabBars.buttons[name].tap()
      try AccessibilityAudit.run(app, screen: name)
    }
  }

  /// Closes a sheet with its Close button, or by swiping it down if a feature replaced the
  /// placeholder without that identifier.
  @MainActor
  private func dismissSheet(in app: XCUIApplication, closeButton: String, title: XCUIElement) {
    let close = app.buttons[closeButton]
    if close.exists {
      close.tap()
    } else {
      title.swipeDown(velocity: .fast)
    }
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }
}

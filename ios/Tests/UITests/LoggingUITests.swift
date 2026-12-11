import XCTest

/// The Log sheet (F03, F04, F24): saved meals with Undo, search, a repeat food in three
/// taps, quick add in two taps, and the accessibility audit.
final class LoggingUITests: XCTestCase {
  @MainActor
  private func openLog(_ app: XCUIApplication) {
    let log = app.buttons["log-accessory"]
    XCTAssertTrue(log.waitForExistence(timeout: 10))
    log.tap()
    XCTAssertTrue(app.navigationBars["Log"].waitForExistence(timeout: 5))
  }

  @MainActor
  private func closeLog(_ app: XCUIApplication) {
    let close = app.buttons["close-log"]
    XCTAssertTrue(close.waitForExistence(timeout: 5))
    close.tap()
    XCTAssertTrue(app.navigationBars["Log"].waitForNonExistence(timeout: 5))
  }

  @MainActor
  func testLogASavedMealFromTheSheetAndUndo() {
    let app = TodayUI.launch(self, toastSeconds: TodayUI.slowToast)
    openLog(app)
    let snack = app.buttons["log-meal-Snack"]
    XCTAssertTrue(snack.waitForExistence(timeout: 5))
    snack.tap()
    TodayUI.assertValue(of: snack, contains: "Logged")
    TodayUI.undo(in: app)
    XCTAssertTrue(
      TodayUI.waitUntil { !((snack.value as? String) ?? "").contains("Logged") },
      "Still logged after Undo")
    closeLog(app)
    let empty = app.staticTexts["entries-empty"]
    TodayUI.scrollTo(empty, in: app)
    XCTAssertTrue(empty.waitForExistence(timeout: 5))
  }

  @MainActor
  func testQuickAddInTwoTaps() {
    let app = TodayUI.launch(self, toastSeconds: TodayUI.slowToast)
    openLog(app)
    // Tap 1 opened the sheet; tap 2 opens the form.
    let quickAdd = app.buttons["log-quick-add"]
    XCTAssertTrue(quickAdd.waitForExistence(timeout: 5))
    quickAdd.tap()

    let kcal = app.textFields["quick-add-kcal"]
    XCTAssertTrue(kcal.waitForExistence(timeout: 5))
    TodayUI.focus(kcal)
    kcal.typeText("900")
    let protein = app.textFields["quick-add-protein"]
    TodayUI.focus(protein)
    protein.typeText("40")
    let name = app.textFields["quick-add-name"]
    TodayUI.focus(name)
    name.typeText("Restaurant")
    app.buttons["quick-add-log"].tap()
    XCTAssertTrue(kcal.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["undo-toast-button"].waitForExistence(timeout: 5))
    closeLog(app)

    let entry = TodayUI.entry("Restaurant", in: app)
    TodayUI.scrollTo(entry, in: app)
    XCTAssertTrue(entry.waitForExistence(timeout: 5))
    TodayUI.assertValue(of: entry, contains: "Estimate")
    TodayUI.assertValue(of: entry, contains: "40 grams protein")
  }

  @MainActor
  func testLogAFoodFromSearchThenRepeatItInThreeTaps() {
    let app = TodayUI.launch(self)
    openLog(app)
    let search = app.searchFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 5))
    TodayUI.focus(search)
    search.typeText("Banana")
    let result = app.buttons["log-food-Banana"]
    XCTAssertTrue(result.waitForExistence(timeout: 5))
    result.tap()

    let field = app.textFields["quantity-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    XCTAssertEqual(field.value as? String, "100")
    XCTAssertTrue(app.staticTexts["quantity-preview"].label.contains("89 kcal"))
    app.buttons["quantity-log"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    closeLog(app)

    let banana = TodayUI.entry("Banana", in: app)
    TodayUI.scrollTo(banana, in: app)
    TodayUI.assertValue(of: banana, contains: "100 grams")

    // A repeat food: open Log (1), tap the recent food (2), Log (3).
    openLog(app)
    let recent = app.buttons["log-recent-Banana"]
    XCTAssertTrue(recent.waitForExistence(timeout: 5))
    recent.tap()
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    XCTAssertEqual(field.value as? String, "100")
    app.buttons["quantity-log"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    closeLog(app)
    TodayUI.scrollTo(banana, in: app)
    XCTAssertEqual(app.buttons.matching(identifier: "entry-Banana").count, 2)
  }

  /// A food marked as favourite shows under Favourites in the Log sheet (F04, C8).
  @MainActor
  func testFavouriteFoodsAreListed() {
    let app = TodayUI.launch(self)
    openLog(app)
    XCTAssertTrue(app.buttons["log-meal-Breakfast"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["log-favourite-Banana"].exists, "Favourites without any")
    closeLog(app)

    FeatureUI.selectTab("Food", in: app)
    let banana = FeatureUI.row("food-row", labelled: "Banana", in: app)
    FeatureUI.scrollTo(banana, in: app)
    XCTAssertTrue(banana.waitForExistence(timeout: 5))
    banana.tap()
    let favourite = app.switches["food-editor-favourite"]
    FeatureUI.scrollTo(favourite, in: app)
    XCTAssertTrue(favourite.waitForExistence(timeout: 5))
    TodayUI.turnOn(favourite)
    app.buttons["food-editor-save"].tap()
    XCTAssertTrue(favourite.waitForNonExistence(timeout: 5), "The editor did not close")

    openLog(app)
    let row = app.buttons["log-favourite-Banana"]
    TodayUI.scrollTo(row, in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 5), "Banana is not under Favourites")
    row.tap()
    XCTAssertTrue(app.textFields["quantity-field"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testAccessibilityAuditOnTheLogSheet() throws {
    let app = TodayUI.launch(self)
    continueAfterFailure = true  // Audit every screen, not only the first with an issue.
    TodayUI.tapMeal("Breakfast", in: app)
    TodayUI.waitForToastToClose(in: app)
    openLog(app)
    XCTAssertTrue(app.buttons["log-meal-Breakfast"].waitForExistence(timeout: 5))
    TodayUI.screenshot(app, named: "Log sheet", in: self)
    try TodayUI.audit(app, screen: "Log sheet")

    app.buttons["log-quick-add"].tap()
    XCTAssertTrue(app.textFields["quick-add-kcal"].waitForExistence(timeout: 5))
    TodayUI.screenshot(app, named: "Quick add", in: self)
    try TodayUI.audit(app, screen: "Quick add")
  }
}

import XCTest

/// The preset library on the Food tab (F06, F07): browse by part of the day, add, see the
/// result in Meals and Batch recipes, and leave out what "never suggest" rules out.
final class PresetLibraryUITests: XCTestCase {
  @MainActor
  private func openLibrary(_ app: XCUIApplication) {
    FeatureUI.selectTab("Food", in: app)
    let link = app.buttons["food-presets-link"]
    XCTAssertTrue(link.waitForExistence(timeout: 10))
    link.tap()
    XCTAssertTrue(app.navigationBars["Preset library"].waitForExistence(timeout: 5))
  }

  /// Back to the Food tab's root from anywhere in its stack.
  @MainActor
  private func popToFood(_ app: XCUIApplication) {
    for _ in 0..<3 where !app.buttons["food-new"].exists {
      app.navigationBars.firstMatch.buttons.firstMatch.tap()
    }
    XCTAssertTrue(app.buttons["food-new"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testAddAPresetMealAndBatch() throws {
    let app = FeatureUI.launch(self)
    openLibrary(app)
    try FeatureUI.audit(app, screen: "Preset library", in: self)

    app.buttons["preset-slot-breakfast"].tap()
    let add = app.buttons["preset-add-bf-pb-banana-oats"]
    XCTAssertTrue(add.waitForExistence(timeout: 5))
    try FeatureUI.audit(app, screen: "Preset meals", in: self)
    add.tap()
    XCTAssertTrue(add.waitForNonExistence(timeout: 5), "The Add button stayed")
    let present = app.descendants(matching: .any)["preset-present-bf-pb-banana-oats"].firstMatch
    XCTAssertTrue(present.waitForExistence(timeout: 5), "Not marked as in your meals")
    try FeatureUI.audit(app, screen: "Preset meals, one added", in: self)
    FeatureUI.keepScreenshot(app, named: "Preset meals", in: self)

    app.navigationBars.firstMatch.buttons.firstMatch.tap()
    let batches = app.buttons["preset-batches-link"]
    XCTAssertTrue(batches.waitForExistence(timeout: 5))
    batches.tap()
    let addBatch = app.buttons["preset-add-bt-lentil-dal"]
    FeatureUI.scrollTo(addBatch, in: app)
    addBatch.tap()
    XCTAssertTrue(addBatch.waitForNonExistence(timeout: 5))
    try FeatureUI.audit(app, screen: "Preset batch recipes", in: self)

    popToFood(app)
    app.buttons["food-meals-link"].tap()
    let meal = FeatureUI.row("meal-row", labelled: "Peanut butter banana oats", in: app)
    FeatureUI.scrollTo(meal, in: app)
    XCTAssertTrue(meal.exists, "The preset is not in Meals")

    popToFood(app)
    app.buttons["food-recipes-link"].tap()
    XCTAssertTrue(
      FeatureUI.row("recipe-row", labelled: "Lentil dal", in: app).waitForExistence(timeout: 5),
      "The preset is not in Batch recipes")
  }

  /// Dairy on the "never suggest" list and numbers-light mode, both set in Settings.
  @MainActor
  func testRestrictionsAndNumbersLight() throws {
    let app = FeatureUI.launch(self)
    app.buttons["settings-button"].tap()
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    turnOn(app.switches["settings-numbers-light"], in: app)
    let exclusions = app.descendants(matching: .any)["settings-exclusions"].firstMatch
    FeatureUI.scrollTo(exclusions, in: app)
    exclusions.tap()
    XCTAssertTrue(app.navigationBars["Never suggest"].waitForExistence(timeout: 5))
    turnOn(app.switches["settings-exclusion-dairy"], in: app)
    app.navigationBars["Never suggest"].buttons.firstMatch.tap()
    app.buttons["close-settings"].tap()

    openLibrary(app)
    let note = app.descendants(matching: .any)["preset-hidden-note"].firstMatch
    FeatureUI.scrollTo(note, in: app)
    XCTAssertTrue(note.exists, "No note that presets are left out")
    try FeatureUI.audit(app, screen: "Preset library, restricted", in: self)

    app.buttons["preset-slot-breakfast"].tap()
    XCTAssertTrue(app.navigationBars["Breakfast"].waitForExistence(timeout: 5))
    // Made with milk, and first in the catalog: it would be at the top if it were offered.
    XCTAssertFalse(app.buttons["preset-add-bf-pb-banana-oats"].exists, "A dairy meal is offered")
    let porridge = FeatureUI.row(
      "preset-row-bf-vegan-porridge", labelled: "Soy banana porridge", in: app)
    FeatureUI.scrollTo(porridge, in: app)
    XCTAssertTrue(porridge.exists, "A dairy-free meal is missing")
    let value = (porridge.value as? String) ?? ""
    XCTAssertTrue(value.contains("protein"), "No protein figure: \(value)")
    XCTAssertFalse(value.contains("calorie"), "Energy shown in numbers-light mode: \(value)")
    XCTAssertEqual(
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'kcal'")).count, 0,
      "Energy shown in numbers-light mode")
  }

  /// Taps the row's switch and waits until it is on. A tap that arrives while the screen is
  /// still settling is dropped on a slow simulator, so it is tried again.
  @MainActor
  private func turnOn(_ toggle: XCUIElement, in app: XCUIApplication) {
    FeatureUI.scrollTo(toggle, in: app)
    XCTAssertTrue(toggle.waitForExistence(timeout: 5), "No switch")
    for _ in 0..<3 where toggle.value as? String != "1" {
      let control = toggle.switches.firstMatch
      if control.exists {
        control.tap()
      } else {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
      }
      _ = FeatureUI.waitUntil { toggle.value as? String == "1" }
    }
    XCTAssertEqual(toggle.value as? String, "1", "Switch stayed off")
  }

  /// Evidence for Dynamic Type: the rows at the largest text size.
  @MainActor
  func testLargestTextSizeScreenshots() {
    let app = FeatureUI.launch(self, extra: FeatureUI.largestTextArguments)
    FeatureUI.selectTab("Food", in: app)
    let link = app.buttons["food-presets-link"]
    FeatureUI.scrollTo(link, in: app)
    link.tap()
    XCTAssertTrue(app.navigationBars["Preset library"].waitForExistence(timeout: 5))
    FeatureUI.keepScreenshot(app, named: "Preset library, AX XXXL", in: self)
    app.buttons["preset-slot-breakfast"].tap()
    XCTAssertTrue(app.buttons["preset-add-bf-pb-banana-oats"].waitForExistence(timeout: 5))
    FeatureUI.keepScreenshot(app, named: "Preset meals, AX XXXL", in: self)
  }
}

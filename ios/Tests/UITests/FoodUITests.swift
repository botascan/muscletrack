import XCTest

/// The Food tab (F06, F07): add a food, edit a meal, create a batch recipe, and the
/// accessibility audit on each screen.
final class FoodUITests: XCTestCase {
  @MainActor
  private func openFoodTab() -> XCUIApplication {
    let app = FeatureUI.launch(self)
    FeatureUI.selectTab("Food", in: app)
    XCTAssertTrue(app.buttons["food-new"].waitForExistence(timeout: 10))
    return app
  }

  @MainActor
  func testAddAFood() throws {
    let app = openFoodTab()
    try FeatureUI.audit(app, screen: "Food tab", in: self)

    app.buttons["food-new"].tap()
    let name = app.textFields["food-editor-name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    try FeatureUI.audit(app, screen: "New food", in: self)
    name.tap()
    name.typeText("Test shake")

    FeatureUI.type("20", into: app.textFields["food-editor-protein"])
    FeatureUI.type("30", into: app.textFields["food-editor-carbs"])
    FeatureUI.type("5", into: app.textFields["food-editor-fat"])
    // 25 kcal is far from 4 × 20 + 4 × 30 + 9 × 5 = 245: the gentle note appears.
    FeatureUI.type("25", into: app.textFields["food-editor-kcal"])
    let note = app.descendants(matching: .any)["food-editor-atwater-note"].firstMatch
    XCTAssertTrue(note.waitForExistence(timeout: 5), "No Atwater note for 25 kcal")
    // 250 kcal is within 15 %: the note goes away.
    app.textFields["food-editor-kcal"].typeText("0")
    XCTAssertTrue(note.waitForNonExistence(timeout: 5), "Atwater note stayed for 250 kcal")

    app.buttons["food-editor-save"].tap()
    XCTAssertTrue(name.waitForNonExistence(timeout: 5), "The editor did not close")

    let row = FeatureUI.row("food-row", labelled: "Test shake", in: app)
    FeatureUI.scrollTo(row, in: app)
    XCTAssertTrue(row.exists, "The new food is not in the list")
  }

  /// A food that a meal uses keeps its basis: the picker is off and a footer says why (C6).
  @MainActor
  func testAFoodInAMealKeepsItsBasis() throws {
    let app = openFoodTab()
    let oats = FeatureUI.row("food-row", labelled: "Oats (dry)", in: app)
    FeatureUI.scrollTo(oats, in: app)
    XCTAssertTrue(oats.waitForExistence(timeout: 5))
    oats.tap()
    let name = app.textFields["food-editor-name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    let basis = app.buttons["food-editor-basis"].firstMatch
    XCTAssertTrue(basis.waitForExistence(timeout: 5), "No basis picker")
    XCTAssertFalse(basis.isEnabled, "The basis of a food in a meal can be changed")
    let note = app.descendants(matching: .any)["food-editor-basis-locked"].firstMatch
    FeatureUI.scrollTo(note, in: app)
    XCTAssertTrue(note.exists, "No note on why the basis is locked")
    try FeatureUI.audit(app, screen: "Edit food in use", in: self)
    app.buttons["food-editor-cancel"].tap()
    XCTAssertTrue(name.waitForNonExistence(timeout: 5))
  }

  @MainActor
  func testEditAMeal() throws {
    let app = openFoodTab()
    app.buttons["food-meals-link"].tap()
    XCTAssertTrue(app.navigationBars["Meals"].waitForExistence(timeout: 5))
    try FeatureUI.audit(app, screen: "Meals", in: self)

    let snack = FeatureUI.row("meal-row", labelled: "Snack", in: app)
    XCTAssertTrue(snack.waitForExistence(timeout: 5))
    snack.tap()
    let name = app.textFields["meal-editor-name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    try FeatureUI.audit(app, screen: "Edit meal", in: self)

    FeatureUI.appendText(" box", to: name)
    let add = app.buttons["meal-editor-foods-add"]
    FeatureUI.scrollTo(add, in: app)
    add.tap()
    XCTAssertTrue(app.navigationBars["Choose a food"].waitForExistence(timeout: 5))
    let banana = FeatureUI.row("food-picker-row", labelled: "Banana", in: app)
    FeatureUI.scrollTo(banana, in: app)
    banana.tap()

    let amount = app.textFields.matching(
      NSPredicate(format: "identifier == 'library-amount' AND label BEGINSWITH 'Amount of Banana'")
    ).firstMatch
    XCTAssertTrue(amount.waitForExistence(timeout: 5), "Banana was not added")
    XCTAssertEqual(amount.value as? String, "100")
    let total = app.descendants(matching: .any)["meal-editor-total"].firstMatch
    FeatureUI.scrollTo(total, in: app)
    XCTAssertTrue(total.exists, "No meal total")

    app.buttons["meal-editor-save"].tap()
    XCTAssertTrue(name.waitForNonExistence(timeout: 5), "The meal editor did not close")
    let renamed = FeatureUI.row("meal-row", labelled: "Snack box", in: app)
    XCTAssertTrue(renamed.waitForExistence(timeout: 5), "The renamed meal is not listed")
    XCTAssertTrue(
      (renamed.label + " " + ((renamed.value as? String) ?? "")).contains("3 foods"),
      "Expected three foods: \(renamed.label) \(String(describing: renamed.value))")
  }

  @MainActor
  func testCreateABatchRecipe() throws {
    let app = openFoodTab()
    app.buttons["food-recipes-link"].tap()
    XCTAssertTrue(app.navigationBars["Batch recipes"].waitForExistence(timeout: 5))
    try FeatureUI.audit(app, screen: "Batch recipes", in: self)

    app.buttons["recipe-new"].tap()
    let name = app.textFields["recipe-editor-name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText("Chilli batch")

    for food in ["Ground beef (10% fat, cooked)", "Rice (cooked)"] {
      let add = app.buttons["recipe-editor-ingredients-add"]
      FeatureUI.scrollTo(add, in: app)
      add.tap()
      XCTAssertTrue(app.navigationBars["Choose a food"].waitForExistence(timeout: 5))
      let row = FeatureUI.row("food-picker-row", labelled: food, in: app)
      FeatureUI.scrollTo(row, in: app)
      row.tap()
      XCTAssertTrue(app.navigationBars["Choose a food"].waitForNonExistence(timeout: 5))
    }

    try FeatureUI.audit(app, screen: "New batch recipe", in: self)
    let cooked = app.textFields["recipe-editor-cooked-grams"]
    FeatureUI.scrollTo(cooked, in: app)
    FeatureUI.type("180", into: cooked)
    // The live preview: (130 + 217) kcal in 180 g cooked is about 193 kcal per 100 g.
    let energy = app.descendants(matching: .any).matching(
      NSPredicate(format: "label == 'Energy'")
    ).firstMatch
    FeatureUI.scrollTo(energy, in: app)
    XCTAssertTrue(energy.exists, "No live preview per 100 g")
    XCTAssertEqual(energy.value as? String, "193 kilocalories")

    app.buttons["recipe-editor-save"].tap()
    XCTAssertTrue(name.waitForNonExistence(timeout: 5), "The recipe editor did not close")
    XCTAssertTrue(
      FeatureUI.row("recipe-row", labelled: "Chilli batch", in: app).waitForExistence(timeout: 5))

    // The recipe made a food that can be logged.
    app.navigationBars["Batch recipes"].buttons.firstMatch.tap()
    let food = FeatureUI.row("food-row", labelled: "Chilli batch", in: app)
    FeatureUI.scrollTo(food, in: app)
    XCTAssertTrue(food.exists, "The recipe's food is not in the library")
  }

  /// Evidence for Dynamic Type: the Food tab and the export screen at the largest text size.
  @MainActor
  func testLargestTextSizeScreenshots() {
    let app = FeatureUI.launch(self, extra: FeatureUI.largestTextArguments)
    FeatureUI.selectTab("Food", in: app)
    XCTAssertTrue(app.buttons["food-meals-link"].waitForExistence(timeout: 10))
    FeatureUI.keepScreenshot(app, named: "Food, AX XXXL", in: self)

    let transfer = app.buttons["food-data-transfer-link"]
    XCTAssertTrue(transfer.waitForExistence(timeout: 5))
    transfer.tap()
    XCTAssertTrue(app.buttons["export-json"].waitForExistence(timeout: 10))
    FeatureUI.keepScreenshot(app, named: "Export and import, AX XXXL", in: self)
  }
}

/// Helpers shared by the Food, Weight, Progress and data-transfer UI tests.
enum FeatureUI {
  /// English (US) formats, whatever the simulator's region: the tests read numbers and copy.
  static let baseArguments = [
    "-ui-testing", "-skip-onboarding", "-today", "2026-12-06", "-AppleLanguages", "(en)",
    "-AppleLocale", "en_US",
  ]

  @MainActor
  static func launch(_ test: XCTestCase, extra: [String] = []) -> XCUIApplication {
    test.continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = baseArguments + extra
    app.launch()
    XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 15))
    return app
  }

  @MainActor
  static func selectTab(_ name: String, in app: XCUIApplication) {
    let tab = app.tabBars.buttons[name]
    XCTAssertTrue(tab.waitForExistence(timeout: 10), "No tab \(name)")
    tab.tap()
  }

  /// The accessibility audit (03 Accessibility). Every issue fails the test and is printed
  /// with its element, so the log says what to fix. The test carries on through the audit,
  /// so one run reports every issue and the checks after it still run.
  @MainActor
  static func audit(_ app: XCUIApplication, screen: String, in test: XCTestCase) throws {
    let stopOnFailure = !test.continueAfterFailure
    test.continueAfterFailure = true
    defer { test.continueAfterFailure = !stopOnFailure }
    try AccessibilityAudit.run(app, screen: screen)
  }

  /// A screenshot kept in the result bundle, as evidence for layouts at large text sizes.
  @MainActor
  static func keepScreenshot(_ app: XCUIApplication, named name: String, in test: XCTestCase) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    test.add(shot)
  }

  /// The largest accessibility text size, for screenshot tests.
  static let largestTextArguments = [
    "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
  ]

  /// A row with this identifier whose label starts with `label`.
  @MainActor
  static func row(_ identifier: String, labelled label: String, in app: XCUIApplication)
    -> XCUIElement
  {
    app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", identifier, label)
    ).firstMatch
  }

  /// Taps the field and types, after anything already in it.
  @MainActor
  static func type(_ text: String, into field: XCUIElement) {
    XCTAssertTrue(field.waitForExistence(timeout: 5), "No field \(field.identifier)")
    field.tap()
    field.typeText(text)
  }

  /// Puts the cursor at the end of the field and types `text`.
  @MainActor
  static func appendText(_ text: String, to field: XCUIElement) {
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
    field.typeText(text)
  }

  /// Replaces the field's text with `text`.
  @MainActor
  static func replaceText(in field: XCUIElement, with text: String) {
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
    let current = (field.value as? String) ?? ""
    let deletes = String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2)
    field.typeText(deletes + text)
  }

  /// Swipes the frontmost list until `element` is on screen.
  @MainActor
  static func scrollTo(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 8) {
    for _ in 0..<attempts {
      if element.exists && element.isHittable { return }
      let list = app.collectionViews.firstMatch
      if list.exists {
        list.swipeUp(velocity: .slow)
      } else {
        app.swipeUp(velocity: .slow)
      }
    }
  }

  /// Polls `condition` until it holds or `timeout` passes.
  @MainActor
  static func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
      if condition() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return condition()
  }
}

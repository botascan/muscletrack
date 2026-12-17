import XCTest

/// Today (F02, F03, F05, F26): meal buttons with Undo and the long-press menu, editing and
/// deleting entries, day tags, day status, backfill and copy a day, and the accessibility
/// audit. Every test starts from an in-memory store with onboarding skipped, the starter
/// meals, the prototype targets and the clock fixed on Sunday 6 December 2026.
final class TodayUITests: XCTestCase {
  @MainActor
  func testLogAMealAndUndo() {
    let app = TodayUI.launch(self, toastSeconds: TodayUI.slowToast)
    TodayUI.tapMeal("Breakfast", in: app)
    let count = app.staticTexts["meal-Breakfast-count"]
    XCTAssertTrue(TodayUI.waitUntil { count.label == "1" })

    // Undo while the toast is up, then the plus button and an empty log are back.
    TodayUI.undo(in: app)
    XCTAssertTrue(app.buttons["meal-Breakfast"].waitForExistence(timeout: 5))
    let empty = app.descendants(matching: .any).matching(identifier: "entries-empty").firstMatch
    TodayUI.scrollTo(empty, in: app)
    XCTAssertTrue(empty.waitForExistence(timeout: 5))
    XCTAssertFalse(TodayUI.entry("Oats (dry)", in: app).exists)
  }

  /// Confirming a meal twice in one gesture logs it once (04: "a double tap cannot double-log").
  @MainActor
  func testDoubleTapOnAMealLogsItOnce() {
    let app = TodayUI.launch(self)
    let meal = app.buttons["meal-Breakfast"]
    TodayUI.scrollTo(meal, in: app)
    XCTAssertTrue(meal.waitForExistence(timeout: 5))
    meal.tap()
    let confirm = app.buttons["edit-time-log"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    confirm.doubleTap()
    let count = app.staticTexts["meal-Breakfast-count"]
    XCTAssertTrue(TodayUI.waitUntil { count.label == "1" })
    let oats = TodayUI.entry("Oats (dry)", in: app)
    TodayUI.scrollTo(oats, in: app)
    XCTAssertTrue(oats.waitForExistence(timeout: 5))
    let logged = app.buttons.matching(identifier: "entry-Oats (dry)").count
    XCTAssertEqual(logged, 1, "The double tap logged Breakfast \(logged) times")
  }

  /// The stepper can add a second serving and take the count all the way back to zero.
  @MainActor
  func testMealStepperReturnsToTheAddButton() {
    let app = TodayUI.launch(self, toastSeconds: TodayUI.slowToast)
    TodayUI.tapMeal("Breakfast", in: app)
    let count = app.staticTexts["meal-Breakfast-count"]
    XCTAssertTrue(TodayUI.waitUntil { count.label == "1" })

    let addOne = app.buttons["meal-Breakfast-increment"]
    TodayUI.scrollTo(addOne, in: app)
    addOne.tap()
    XCTAssertTrue(TodayUI.waitUntil { count.label == "2" })
    let removeOne = app.buttons["meal-Breakfast-decrement"]
    TodayUI.scrollTo(removeOne, in: app)
    removeOne.tap()
    XCTAssertTrue(TodayUI.waitUntil { count.label == "1" })
    removeOne.tap()
    XCTAssertTrue(app.buttons["meal-Breakfast"].waitForExistence(timeout: 5))
    XCTAssertTrue(TodayUI.waitUntil { !count.exists })

    // A second add is fully undoable, and the same control works for another meal.
    TodayUI.tapMeal("Breakfast", in: app)
    XCTAssertTrue(TodayUI.waitUntil { count.label == "1" })
    TodayUI.scrollTo(removeOne, in: app)
    removeOne.tap()
    XCTAssertTrue(app.buttons["meal-Breakfast"].waitForExistence(timeout: 5))

    TodayUI.tapMeal("Snack", in: app)
    let snack = app.staticTexts["meal-Snack-count"]
    XCTAssertTrue(TodayUI.waitUntil { snack.label == "1" })
    let addSnack = app.buttons["meal-Snack-increment"]
    TodayUI.scrollTo(addSnack, in: app)
    addSnack.tap()
    XCTAssertTrue(TodayUI.waitUntil { snack.label == "2" })
    let removeSnack = app.buttons["meal-Snack-decrement"]
    TodayUI.scrollTo(removeSnack, in: app)
    removeSnack.tap()
    XCTAssertTrue(TodayUI.waitUntil { snack.label == "1" })
    removeSnack.tap()
    XCTAssertTrue(app.buttons["meal-Snack"].waitForExistence(timeout: 5))
    let empty = app.descendants(matching: .any).matching(identifier: "entries-empty").firstMatch
    TodayUI.scrollTo(empty, in: app)
    XCTAssertTrue(empty.waitForExistence(timeout: 5))
  }

  @MainActor
  func testMealMultiplierFromTheLongPressMenu() {
    let app = TodayUI.launch(self)
    TodayUI.longPressMeal("Breakfast", in: app)
    TodayUI.menuItem(
      identifier: "meal-multiplier-double", labels: ["Log 2×", "Log a double portion"], in: app
    ).tap()
    let oats = TodayUI.entry("Oats (dry)", in: app)
    TodayUI.scrollTo(oats, in: app)
    XCTAssertTrue(oats.waitForExistence(timeout: 5))
    TodayUI.assertValue(of: oats, contains: "160 grams")
  }

  @MainActor
  func testEditThisTimeChangesOneLogOnly() {
    let app = TodayUI.launch(self)
    TodayUI.longPressMeal("Breakfast", in: app)
    TodayUI.menuItem(identifier: "meal-edit-this-time", labels: ["Edit this time"], in: app)
      .tap()
    let field = app.textFields["edit-time-field-Oats (dry)"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    TodayUI.replaceText(in: field, with: "100")
    app.buttons["edit-time-log"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5))

    let oats = TodayUI.entry("Oats (dry)", in: app)
    TodayUI.scrollTo(oats, in: app)
    TodayUI.assertValue(of: oats, contains: "100 grams")

    // The saved meal is unchanged: logging it again uses 80 g.
    TodayUI.scrollToTop(in: app)
    TodayUI.tapMeal("Breakfast", in: app)
    let all = app.buttons.matching(identifier: "entry-Oats (dry)")
    TodayUI.scrollTo(all.element(boundBy: 0), in: app)
    let values = (0..<all.count).compactMap { all.element(boundBy: $0).value as? String }
    XCTAssertTrue(values.contains { $0.contains("80 grams") }, "Values: \(values)")
  }

  @MainActor
  func testEditAnEntrysQuantity() {
    let app = TodayUI.launch(self)
    TodayUI.tapMeal("Snack", in: app)
    let quark = TodayUI.entry("Quark (low fat)", in: app)
    TodayUI.scrollTo(quark, in: app)
    quark.tap()
    let field = app.textFields["entry-quantity-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    TodayUI.replaceText(in: field, with: "300")
    app.buttons["entry-save"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    TodayUI.scrollTo(quark, in: app)
    TodayUI.assertValue(of: quark, contains: "300 grams")
  }

  @MainActor
  func testDeleteAnEntryAndUndo() {
    let app = TodayUI.launch(self, toastSeconds: TodayUI.slowToast)
    TodayUI.tapMeal("Snack", in: app)
    let honey = TodayUI.entry("Honey", in: app)
    TodayUI.scrollTo(honey, in: app)
    XCTAssertTrue(honey.waitForExistence(timeout: 5))
    TodayUI.waitForToastToClose(in: app)

    TodayUI.swipeToDelete(honey, named: "Honey", in: app)
    XCTAssertTrue(honey.waitForNonExistence(timeout: 5))
    TodayUI.undo(in: app)
    XCTAssertTrue(honey.waitForExistence(timeout: 5))
  }

  @MainActor
  func testTagADay() {
    let app = TodayUI.launch(self)
    let tagDay = app.buttons["tag-day"]
    TodayUI.scrollTo(tagDay, in: app)
    tagDay.tap()
    let sick = app.switches["tag-toggle-sick"]
    XCTAssertTrue(sick.waitForExistence(timeout: 5))
    TodayUI.turnOn(sick)
    app.buttons["close-tags"].tap()
    XCTAssertTrue(sick.waitForNonExistence(timeout: 5))
    TodayUI.scrollTo(tagDay, in: app)
    TodayUI.assertValue(of: tagDay, contains: "Sick")
  }

  @MainActor
  func testMarkTheDayComplete() {
    let app = TodayUI.launch(self)
    let complete = app.buttons["mark-complete"]
    TodayUI.scrollTo(complete, in: app)
    XCTAssertEqual(complete.label, "Mark day complete")
    complete.tap()
    XCTAssertTrue(
      complete.wait(for: \.label, toEqual: "Day marked complete", timeout: 5),
      "Label: \(complete.label)")
    XCTAssertTrue(complete.isSelected)
    let footer = app.staticTexts["completion-footer"]
    TodayUI.scrollTo(footer, in: app)
    XCTAssertTrue(footer.label.contains("weekly rhythm"), footer.label)
  }

  @MainActor
  func testBackfillYesterday() {
    let app = TodayUI.launch(self)
    app.buttons["day-previous"].tap()
    XCTAssertTrue(app.navigationBars["Yesterday"].waitForExistence(timeout: 5))
    let back = app.buttons["back-to-today"]
    XCTAssertTrue(back.waitForExistence(timeout: 5))

    TodayUI.tapMeal("Lunch", in: app)
    let rice = TodayUI.entry("Rice (cooked)", in: app)
    TodayUI.scrollTo(rice, in: app)
    XCTAssertTrue(rice.waitForExistence(timeout: 5))

    TodayUI.scrollToTop(in: app)
    back.tap()
    XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))
    XCTAssertTrue(rice.waitForNonExistence(timeout: 5))
    XCTAssertNotEqual(app.buttons["meal-Lunch"].value as? String, "Logged")
  }

  @MainActor
  func testCopyADay() {
    let app = TodayUI.launch(self)
    app.buttons["day-previous"].tap()
    XCTAssertTrue(app.buttons["back-to-today"].waitForExistence(timeout: 5))
    TodayUI.tapMeal("Dinner", in: app)
    TodayUI.waitForToastToClose(in: app)
    app.buttons["back-to-today"].tap()
    XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))

    let copy = app.buttons["copy-day"]
    TodayUI.scrollTo(copy, in: app)
    copy.tap()
    let yesterday = app.buttons["copy-day-row-2026-12-05"]
    XCTAssertTrue(yesterday.waitForExistence(timeout: 5))
    yesterday.tap()
    let whole = app.buttons["copy-whole-day"]
    XCTAssertTrue(whole.waitForExistence(timeout: 5))
    whole.tap()
    XCTAssertTrue(whole.waitForNonExistence(timeout: 5))

    let tuna = TodayUI.entry("Canned tuna (in water, drained)", in: app)
    TodayUI.scrollTo(tuna, in: app)
    XCTAssertTrue(tuna.waitForExistence(timeout: 5))
  }

  /// "Earlier day…" opens a calendar for any past day; the chosen day opens the same copy
  /// screen (F05 "Copy any past day", C11).
  @MainActor
  func testCopyAnEarlierDay() throws {
    let app = TodayUI.launch(self)
    app.buttons["day-previous"].tap()
    XCTAssertTrue(app.buttons["back-to-today"].waitForExistence(timeout: 5))
    TodayUI.tapMeal("Dinner", in: app)
    TodayUI.waitForToastToClose(in: app)
    app.buttons["back-to-today"].tap()
    XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))

    let copy = app.buttons["copy-day"]
    TodayUI.scrollTo(copy, in: app)
    copy.tap()
    let earlier = app.buttons["copy-earlier-day"]
    TodayUI.scrollTo(earlier, in: app)
    XCTAssertTrue(earlier.waitForExistence(timeout: 5), "No Earlier day row")
    earlier.tap()
    XCTAssertTrue(app.navigationBars["Earlier day"].waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.descendants(matching: .any)["copy-earlier-picker"].firstMatch.waitForExistence(
        timeout: 5), "No calendar")
    try TodayUI.audit(app, screen: "Earlier day")
    // The calendar opens on yesterday, which has Dinner.
    let row = app.buttons["copy-earlier-row-2026-12-05"]
    TodayUI.scrollTo(row, in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 5), "Yesterday is not offered")
    row.tap()
    let whole = app.buttons["copy-whole-day"]
    XCTAssertTrue(whole.waitForExistence(timeout: 5))
    whole.tap()
    XCTAssertTrue(whole.waitForNonExistence(timeout: 5))
    let tuna = TodayUI.entry("Canned tuna (in water, drained)", in: app)
    TodayUI.scrollTo(tuna, in: app)
    XCTAssertTrue(tuna.waitForExistence(timeout: 5))
  }

  @MainActor
  func testAccessibilityAuditOnToday() throws {
    let app = TodayUI.launch(self)
    continueAfterFailure = true  // Audit every screen, not only the first with an issue.
    TodayUI.tapMeal("Breakfast", in: app)
    TodayUI.waitForToastToClose(in: app)
    TodayUI.screenshot(app, named: "Today, top", in: self)
    try TodayUI.audit(app, screen: "Today, top")
    TodayUI.scrollTo(app.buttons["copy-day"], in: app)
    TodayUI.screenshot(app, named: "Today, bottom", in: self)
    try TodayUI.audit(app, screen: "Today, bottom")
    TodayUI.scrollToTop(in: app)
    app.buttons["day-previous"].tap()
    XCTAssertTrue(app.buttons["back-to-today"].waitForExistence(timeout: 5))
    TodayUI.screenshot(app, named: "Today, yesterday", in: self)
    try TodayUI.audit(app, screen: "Today, yesterday")
  }

  /// Accessibility text sizes (03 Accessibility): meal buttons stack, rows wrap and every
  /// control stays reachable. The screenshots are kept for review.
  @MainActor
  func testAccessibilityTextSizes() {
    let app = TodayUI.launch(self, textSize: "UICTContentSizeCategoryAccessibilityXL")
    TodayUI.screenshot(app, named: "Today, AX3 text, top", in: self)
    TodayUI.tapMeal("Breakfast", in: app)
    let count = app.staticTexts["meal-Breakfast-count"]
    XCTAssertTrue(TodayUI.waitUntil { count.label == "1" })
    TodayUI.waitForToastToClose(in: app)
    TodayUI.screenshot(app, named: "Today, AX3 text, meals", in: self)
    let oats = TodayUI.entry("Oats (dry)", in: app)
    TodayUI.scrollTo(oats, in: app)
    XCTAssertTrue(oats.isHittable)
    TodayUI.screenshot(app, named: "Today, AX3 text, entries", in: self)
    let copyDay = app.buttons["copy-day"]
    TodayUI.scrollTo(copyDay, in: app, maxSwipes: 20)
    XCTAssertTrue(copyDay.isHittable)
    TodayUI.screenshot(app, named: "Today, AX3 text, this day", in: self)

    let log = app.buttons["log-accessory"]
    XCTAssertTrue(log.waitForExistence(timeout: 5))
    log.tap()
    let opened = app.navigationBars["Log"].waitForExistence(timeout: 5)
    TodayUI.screenshot(app, named: "Log sheet, AX3 text", in: self)
    XCTAssertTrue(opened, "The Log sheet did not open")
    let breakfast = app.buttons["log-meal-Breakfast"]
    TodayUI.scrollTo(breakfast, in: app, maxSwipes: 3)
    XCTAssertTrue(breakfast.exists)
    let quickAdd = app.buttons["log-quick-add"]
    TodayUI.scrollTo(quickAdd, in: app)
    quickAdd.tap()
    XCTAssertTrue(app.textFields["quick-add-kcal"].waitForExistence(timeout: 5))
    TodayUI.screenshot(app, named: "Quick add, AX3 text", in: self)
  }
}

/// Shared steps for the Today and Log sheet UI tests.
enum TodayUI {
  @MainActor
  static func launch(
    _ test: XCTestCase, textSize: String? = nil, toastSeconds: Int? = nil
  ) -> XCUIApplication {
    test.continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-ui-testing", "-skip-onboarding", "-today", "2026-12-06"]
    if let toastSeconds {
      app.launchArguments += ["-toast-seconds", "\(toastSeconds)"]
    }
    if let textSize {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize]
    }
    app.launch()
    XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 15))
    if textSize == nil {
      XCTAssertTrue(app.buttons["meal-Breakfast"].waitForExistence(timeout: 5))
    }
    return app
  }

  /// Keeps a screenshot in the result bundle, as evidence for the report.
  @MainActor
  static func screenshot(_ app: XCUIApplication, named name: String, in test: XCTestCase) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    test.add(attachment)
  }

  @MainActor
  static func entry(_ name: String, in app: XCUIApplication) -> XCUIElement {
    app.buttons["entry-\(name)"].firstMatch
  }

  /// Opens the meal prompt and logs it. The plus button asks what to log before anything is saved.
  @MainActor
  static func tapMeal(_ name: String, in app: XCUIApplication) {
    let meal = app.buttons["meal-\(name)"]
    scrollTo(meal, in: app)
    XCTAssertTrue(meal.waitForExistence(timeout: 5), "No meal button \(name)")
    meal.tap()
    let confirm = app.buttons["edit-time-log"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Meal prompt did not open for \(name)")
    XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    confirm.tap()
    XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
  }

  @MainActor
  static func longPressMeal(_ name: String, in app: XCUIApplication) {
    let meal = app.buttons["meal-\(name)"]
    scrollTo(meal, in: app)
    XCTAssertTrue(meal.waitForExistence(timeout: 5), "No meal button \(name)")
    meal.press(forDuration: 1.2)
  }

  /// A context-menu item, by identifier or by one of its labels.
  @MainActor
  static func menuItem(identifier: String, labels: [String], in app: XCUIApplication)
    -> XCUIElement
  {
    let byID = app.buttons[identifier]
    if byID.waitForExistence(timeout: 3) { return byID }
    for label in labels where app.buttons[label].exists {
      return app.buttons[label]
    }
    XCTFail("No menu item \(identifier) \(labels)")
    return byID
  }

  /// Toast time for tests that use the toast: a slow simulator can need 10 seconds to find it,
  /// and the normal 5 are over by then. `waitForToastToClose` waits longer than this.
  static let slowToast = 20

  @MainActor
  static func undo(in app: XCUIApplication) {
    let undo = app.buttons["undo-toast-button"]
    XCTAssertTrue(undo.waitForExistence(timeout: 5), "No undo toast")
    undo.tap()
  }

  @MainActor
  static func waitForToastToClose(in app: XCUIApplication) {
    _ = app.otherElements["undo-toast"].waitForNonExistence(timeout: 30)
    _ = app.buttons["undo-toast-button"].waitForNonExistence(timeout: 5)
  }

  /// Puts the cursor at the end, deletes what is there and types `text`. The first tap on a
  /// field sometimes leaves the cursor at the start, so a field that does not read `text`
  /// afterwards is tapped at the end again and cleared once more.
  @MainActor
  static func replaceText(in field: XCUIElement, with text: String) {
    for _ in 0..<3 {
      focus(field, atEnd: true)
      let current = (field.value as? String) ?? ""
      let deletes = String(
        repeating: XCUIKeyboardKey.delete.rawValue, count: max(current.count, 6) + 2)
      field.typeText(deletes + text)
      if (field.value as? String) == text { return }
    }
    XCTFail("The field reads '\(field.value as? String ?? "")', not '\(text)'")
  }

  /// Taps the field and waits for its keyboard focus. Typing before that fails the test, which
  /// happens while a sheet is still settling on a slow simulator; a dropped tap is repeated once.
  /// `hasKeyboardFocus` is only readable through key-value coding.
  @MainActor
  static func focus(_ field: XCUIElement, atEnd: Bool = false) {
    let focused = NSPredicate(format: "hasKeyboardFocus == true")
    for attempt in 1...2 {
      if attempt > 1 { print("Field '\(field.identifier)' has no focus; tap \(attempt)") }
      if atEnd {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
      } else {
        field.tap()
      }
      let gained = XCTNSPredicateExpectation(predicate: focused, object: field)
      if XCTWaiter.wait(for: [gained], timeout: 5) == .completed { return }
    }
  }

  /// Deletes an entry with the swipe action. When the app stalls, a swipe's touches arrive
  /// together and count as a tap, which opens the entry's editor. Then this closes the editor
  /// and swipes again; each extra swipe is printed.
  @MainActor
  static func swipeToDelete(_ entry: XCUIElement, named name: String, in app: XCUIApplication) {
    let delete = app.buttons["entry-swipe-delete"]
    let editor = app.navigationBars[name]
    for attempt in 1...3 {
      if attempt > 1 { print("Entry '\(name)' still there; swipe \(attempt)") }
      let start = entry.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
      let end = entry.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
      start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
      _ = waitUntil { delete.exists || editor.exists || !entry.exists }
      if editor.exists {
        editor.buttons["Cancel"].tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5), "The entry editor did not close")
        continue
      }
      if delete.exists { delete.tap() }
      if entry.waitForNonExistence(timeout: 5) { return }
    }
  }

  /// Turns a row's switch on and waits until it reads on. It presses for 0.8 seconds:
  /// when the app's main thread stalls (0.47 s measured on a slow simulator), the start and end
  /// of a shorter press arrive together and the switch ignores it. If the switch is still off
  /// it presses again; each extra press is printed.
  @MainActor
  static func turnOn(_ element: XCUIElement) {
    for attempt in 1...3 where element.value as? String != "1" {
      if attempt > 1 { print("Switch '\(element.identifier)' still off; press \(attempt)") }
      let inner = element.switches.firstMatch
      if inner.exists {
        inner.press(forDuration: 0.8)
      } else {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
          .press(forDuration: 0.8)
      }
      _ = waitUntil { element.value as? String == "1" }
    }
    XCTAssertEqual(
      element.value as? String, "1", "Switch '\(element.identifier)' stayed off")
  }

  /// Scrolls until `element` is on screen and above the floating Log accessory and tab bar
  /// (the bottom 150 pt), so taps and swipes reach the element and not the bars.
  @MainActor
  static func scrollTo(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 10) {
    let list = app.collectionViews.firstMatch
    let limit = app.frame.maxY - 150
    var swipes = 0
    while !(element.exists && element.isHittable && element.frame.maxY <= limit)
      && swipes < maxSwipes
    {
      if list.exists {
        list.swipeUp(velocity: .slow)
      } else {
        app.swipeUp(velocity: .slow)
      }
      swipes += 1
    }
  }

  @MainActor
  static func scrollToTop(in app: XCUIApplication) {
    let list = app.collectionViews.firstMatch
    for _ in 0..<4 {
      if list.exists { list.swipeDown(velocity: .fast) } else { app.swipeDown(velocity: .fast) }
    }
  }

  @MainActor
  static func assertValue(
    of element: XCUIElement, contains text: String, file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let deadline = Date().addingTimeInterval(5)
    var value = ""
    repeat {
      value = (element.value as? String) ?? ""
      if value.contains(text) { return }
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    } while Date() < deadline
    XCTFail("Value '\(value)' does not contain '\(text)'", file: file, line: line)
  }

  /// Polls `condition` on the main actor until it holds or `timeout` passes.
  @MainActor
  static func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      if condition() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    } while Date() < deadline
    return condition()
  }

  /// The accessibility audit (03 Accessibility). Every issue is printed and fails the test.
  /// Interactive elements under 44 pt are printed too, because the audit sometimes reports a
  /// small hit area without naming the element.
  @MainActor
  static func audit(_ app: XCUIApplication, screen: String) throws {
    try AccessibilityAudit.run(app, screen: screen)
    printSmallTargets(in: app, screen: screen)
  }

  @MainActor
  static func printSmallTargets(in app: XCUIApplication, screen: String) {
    guard let root = try? app.snapshot() else { return }
    let interactive: Set<XCUIElement.ElementType> = [
      .button, .link, .switch, .toggle, .textField, .cell, .slider, .stepper,
      .segmentedControl, .menuButton, .tab, .searchField,
    ]
    let screenFrame = root.frame
    var stack: [any XCUIElementSnapshot] = [root]
    while let node = stack.popLast() {
      stack.append(contentsOf: node.children)
      // The part on screen: a row cut off by the screen edge counts as small too.
      let visible = node.frame.intersection(screenFrame)
      guard interactive.contains(node.elementType), !visible.isNull, !visible.isEmpty,
        visible.width < 44 || visible.height < 44
      else { continue }
      print(
        "Small target: type \(node.elementType.rawValue) id '\(node.identifier)' "
          + "label '\(node.label)' enabled \(node.isEnabled) frame \(node.frame) "
          + "visible \(visible) [\(screen)]")
    }
  }
}

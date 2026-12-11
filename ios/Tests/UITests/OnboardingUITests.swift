import XCTest

/// Onboarding (F01, 06): the adult path saves targets and reaches the tabs, the under-18 path
/// saves no targets, the screening-yes path turns numbers-light on. Each screen is audited
/// (03 Accessibility). Fresh in-memory store, fixed day 2026-12-06.
final class OnboardingUITests: XCTestCase {
  @MainActor
  private func launchApp() -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    // A fixed locale, so the figures read "2,600" whatever the simulator's region is.
    app.launchArguments = [
      "-ui-testing", "-today", "2026-12-06", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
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

  @MainActor
  private func tap(_ app: XCUIApplication, _ identifier: String, timeout: TimeInterval = 5) {
    let target = element(app, identifier)
    // Lists render rows lazily: swipe up until a row below the fold exists and can be tapped.
    if !target.waitForExistence(timeout: timeout) || !target.isHittable {
      var swipes = 0
      while !(target.exists && target.isHittable), swipes < 4 {
        app.swipeUp()
        swipes += 1
      }
    }
    XCTAssertTrue(target.waitForExistence(timeout: timeout), "Missing \(identifier)")
    target.tap()
  }

  @MainActor
  private func type(_ app: XCUIApplication, _ identifier: String, _ text: String) {
    // A text field or, for fields that grow with Dynamic Type, a text view.
    let field = element(app, identifier)
    var swipes = 0
    while !(field.exists && field.isHittable), swipes < 4 {
      app.swipeUp()
      swipes += 1
    }
    XCTAssertTrue(field.waitForExistence(timeout: 5), "Missing field \(identifier)")
    field.tap()
    field.typeText(text)
  }

  @MainActor
  private func continueButton(_ app: XCUIApplication, _ step: String) -> XCUIElement {
    app.buttons["onboarding-continue-\(step)"].firstMatch
  }

  /// Taps the step's Continue button and waits for the next step's title.
  @MainActor
  private func tapContinue(_ app: XCUIApplication, from step: String, expecting title: String) {
    let button = continueButton(app, step)
    XCTAssertTrue(button.waitForExistence(timeout: 5))
    button.tap()
    XCTAssertTrue(
      app.navigationBars[title].waitForExistence(timeout: 5), "Did not reach \(title)")
  }

  /// Welcome, then year of birth, then "About you".
  @MainActor
  private func startAndEnterAge(_ app: XCUIApplication, _ year: String, auditing: Bool) throws {
    tap(app, "onboarding-get-started", timeout: 10)
    XCTAssertTrue(app.navigationBars["Your age"].waitForExistence(timeout: 5))
    if auditing { try audit(app) }
    // Continue is never disabled: pressed with no year, it says what is missing and stays.
    continueButton(app, "age").tap()
    XCTAssertTrue(element(app, "onboarding-missing-hint").waitForExistence(timeout: 5))
    XCTAssertTrue(app.navigationBars["Your age"].exists)
    type(app, "onboarding-birth-year", year)
    XCTAssertFalse(element(app, "onboarding-missing-hint").waitForExistence(timeout: 2))
    // The number pad has no return key: its Done button closes it.
    tap(app, "onboarding-keyboard-done")
  }

  @MainActor
  private func enterAdultBody(_ app: XCUIApplication, auditing: Bool) throws {
    tap(app, "onboarding-units-metric")
    tap(app, "onboarding-sex-male")
    if auditing { try audit(app) }
    // Each field closes its number pad, so the next field is not hidden behind it.
    type(app, "onboarding-height-cm", "180")
    tap(app, "onboarding-keyboard-done")
    type(app, "onboarding-weight", "70")
    tap(app, "onboarding-keyboard-done")
  }

  /// Finishes onboarding: the Log sheet opens for the first meal (03 Onboarding step 8), then
  /// this closes it.
  @MainActor
  private func finishOnboarding(_ app: XCUIApplication) {
    tap(app, "onboarding-finish")
    let logTitle = app.navigationBars["Log"]
    XCTAssertTrue(logTitle.waitForExistence(timeout: 10), "The Log sheet did not open")
    let close = app.buttons["close-log"]
    if close.exists {
      close.tap()
    } else {
      logTitle.swipeDown(velocity: .fast)
    }
    XCTAssertTrue(logTitle.waitForNonExistence(timeout: 5))
  }

  @MainActor
  private func openSettings(_ app: XCUIApplication) {
    XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10), "No tabs")
    tap(app, "settings-button", timeout: 10)
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
  }

  // MARK: Tests

  @MainActor
  func testAdultPathSavesTargetsAndReachesTheTabs() throws {
    let app = launchApp()
    XCTAssertTrue(element(app, "onboarding-get-started").waitForExistence(timeout: 10))
    try audit(app)

    // The not-medical-advice statement opens from Welcome.
    tap(app, "onboarding-disclaimer")
    XCTAssertTrue(element(app, "disclaimer-text").waitForExistence(timeout: 5))
    try audit(app)
    tap(app, "close-disclaimer")

    try startAndEnterAge(app, "1990", auditing: true)
    tapContinue(app, from: "age", expecting: "About you")
    try enterAdultBody(app, auditing: true)
    tapContinue(app, from: "body", expecting: "Daily life")

    try audit(app)
    tap(app, "onboarding-activity-light")
    tap(app, "onboarding-experience-novice")
    tapContinue(app, from: "dailyLife", expecting: "Two questions")

    try audit(app)
    tap(app, "onboarding-screening-no")
    tap(app, "onboarding-medical-no")
    tapContinue(app, from: "questions", expecting: "Your targets")

    // 180 cm, 70 kg, 35, male, light, novice: 2,600 kcal, 126 g protein, 70 g fat.
    let calories = element(app, "onboarding-calories")
    XCTAssertTrue(calories.waitForExistence(timeout: 5))
    XCTAssertTrue(
      String(describing: calories.value ?? "").contains("2,600"),
      "Calories: \(String(describing: calories.value))")
    try audit(app)
    tapContinue(app, from: "targets", expecting: "Your food")
    try audit(app)
    tapContinue(app, from: "diet", expecting: "What you like")
    try audit(app)
    tapContinue(app, from: "tastes", expecting: "Meals")

    // No questionnaire answers: the five starter meals stay the default.
    let summary = element(app, "onboarding-meals-summary")
    XCTAssertTrue(summary.waitForExistence(timeout: 5))
    XCTAssertTrue(
      summary.label.contains("2,550 of 2,600 kcal"), "Summary: \(summary.label)")
    try audit(app)
    tapContinue(app, from: "meals", expecting: "All set")

    try audit(app)
    finishOnboarding(app)

    openSettings(app)
    tap(app, "settings-targets")
    XCTAssertTrue(app.navigationBars["Targets and band"].waitForExistence(timeout: 5))
    let history = app.descendants(matching: .any).matching(identifier: "settings-history-row")
    XCTAssertTrue(history.firstMatch.waitForExistence(timeout: 5))
    XCTAssertEqual(history.count, 1)
    XCTAssertTrue(history.firstMatch.label.contains("Starting targets from setup"))
    XCTAssertTrue(history.firstMatch.label.contains("2,600"))
  }

  @MainActor
  func testUnderEighteenPathSavesNoTargets() throws {
    let app = launchApp()
    try startAndEnterAge(app, "2010", auditing: false)
    // Explained kindly, never as a judgement (06, DECISIONS.md).
    let note = element(app, "onboarding-not-adult-note")
    XCTAssertTrue(note.waitForExistence(timeout: 5))
    XCTAssertTrue(note.label.contains("2029"), note.label)
    try audit(app)

    // Body and daily life are optional without targets.
    tapContinue(app, from: "age", expecting: "About you")
    tapContinue(app, from: "body", expecting: "Daily life")
    tapContinue(app, from: "dailyLife", expecting: "Two questions")
    // No targets step.
    tapContinue(app, from: "questions", expecting: "Your food")
    XCTAssertFalse(element(app, "onboarding-calories").exists)
    tapContinue(app, from: "diet", expecting: "What you like")
    tapContinue(app, from: "tastes", expecting: "Meals")
    tapContinue(app, from: "meals", expecting: "All set")
    finishOnboarding(app)

    openSettings(app)
    XCTAssertTrue(element(app, "settings-targets-wait").waitForExistence(timeout: 5))
    XCTAssertFalse(element(app, "settings-targets").exists)
    XCTAssertFalse(element(app, "settings-pause-coaching").exists)
  }

  @MainActor
  func testScreeningYesTurnsNumbersLightOn() throws {
    let app = launchApp()
    try startAndEnterAge(app, "1990", auditing: false)
    tapContinue(app, from: "age", expecting: "About you")
    try enterAdultBody(app, auditing: false)
    tapContinue(app, from: "body", expecting: "Daily life")
    tap(app, "onboarding-activity-light")
    tap(app, "onboarding-experience-novice")
    tapContinue(app, from: "dailyLife", expecting: "Two questions")

    tap(app, "onboarding-screening-yes")
    XCTAssertTrue(element(app, "onboarding-screening-message").waitForExistence(timeout: 5))
    let toggle = app.switches["onboarding-numbers-light"]
    var swipes = 0
    while !(toggle.exists && toggle.isHittable), swipes < 4 {
      app.swipeUp()
      swipes += 1
    }
    XCTAssertTrue(toggle.waitForExistence(timeout: 5))
    XCTAssertEqual(toggle.value as? String, "1")
    try audit(app)
    tapContinue(app, from: "questions", expecting: "Your targets")

    // Numbers-light: figures stay hidden until asked for.
    XCTAssertTrue(element(app, "onboarding-show-numbers").waitForExistence(timeout: 5))
    XCTAssertFalse(element(app, "onboarding-calories").exists)
    try audit(app)
    tapContinue(app, from: "targets", expecting: "Your food")
    tapContinue(app, from: "diet", expecting: "What you like")
    tapContinue(app, from: "tastes", expecting: "Meals")
    let summary = element(app, "onboarding-meals-summary")
    XCTAssertTrue(summary.waitForExistence(timeout: 5))
    XCTAssertFalse(summary.label.contains("kcal"), summary.label)
    try audit(app)
    tapContinue(app, from: "meals", expecting: "All set")
    finishOnboarding(app)

    openSettings(app)
    let numbersLight = app.switches["settings-numbers-light"]
    var settingsSwipes = 0
    while !(numbersLight.exists && numbersLight.isHittable), settingsSwipes < 4 {
      app.swipeUp()
      settingsSwipes += 1
    }
    XCTAssertTrue(numbersLight.waitForExistence(timeout: 5))
    XCTAssertEqual(numbersLight.value as? String, "1")
  }

  /// The food questionnaire (diet, then tastes) shapes the meals offered, and a diet that the
  /// five starter meals break takes them off the menu.
  @MainActor
  func testFoodQuestionnaireOffersMealsThatFitTheDiet() throws {
    let app = launchApp()
    try startAndEnterAge(app, "1990", auditing: false)
    tapContinue(app, from: "age", expecting: "About you")
    try enterAdultBody(app, auditing: false)
    tapContinue(app, from: "body", expecting: "Daily life")
    tap(app, "onboarding-activity-light")
    tap(app, "onboarding-experience-novice")
    tapContinue(app, from: "dailyLife", expecting: "Two questions")
    tap(app, "onboarding-screening-no")
    tap(app, "onboarding-medical-no")
    tapContinue(app, from: "questions", expecting: "Your targets")
    tapContinue(app, from: "targets", expecting: "Your food")

    // The switch sits at the right edge of its row, so that is where a person taps.
    let vegan = app.switches["onboarding-diet-vegan"]
    var swipes = 0
    while !(vegan.exists && vegan.isHittable), swipes < 4 {
      app.swipeUp()
      swipes += 1
    }
    XCTAssertTrue(vegan.waitForExistence(timeout: 5))
    vegan.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    XCTAssertEqual(vegan.value as? String, "1")
    tapContinue(app, from: "diet", expecting: "What you like")

    // Only ingredients a vegan meal can use are offered.
    XCTAssertTrue(element(app, "onboarding-ingredient-beans").waitForExistence(timeout: 5))
    XCTAssertFalse(element(app, "onboarding-ingredient-chicken").exists)
    tap(app, "onboarding-ingredient-beans")
    try audit(app)
    tapContinue(app, from: "tastes", expecting: "Meals")

    XCTAssertTrue(element(app, "onboarding-meals-picked").waitForExistence(timeout: 5))
    XCTAssertTrue(element(app, "onboarding-meals-starter-conflict").exists)
    XCTAssertFalse(element(app, "onboarding-meals-starter").exists)
    try audit(app)
    tapContinue(app, from: "meals", expecting: "All set")
    finishOnboarding(app)
  }

  /// "How the numbers work" opens from Welcome and from Settings, with topics and sources.
  @MainActor
  func testMethodScreenIsReachableFromWelcome() throws {
    let app = launchApp()
    tap(app, "onboarding-method", timeout: 10)
    XCTAssertTrue(app.navigationBars["How the numbers work"].waitForExistence(timeout: 5))
    XCTAssertTrue(element(app, "method-topic-trend").waitForExistence(timeout: 5))
    try audit(app)
    tap(app, "method-topic-trend")
    XCTAssertTrue(element(app, "method-topic-view-trend").waitForExistence(timeout: 5))
    try audit(app)
  }
}

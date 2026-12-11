import XCTest

/// The project's accessibility-audit rule (03 Accessibility; DECISIONS.md, "Accessibility
/// audit"). Every UI test audits through here, so the rule lives in one place.
///
/// - Every category except Dynamic Type runs, and any issue on an element of ours fails.
/// - Dynamic Type is checked with screenshots at the largest accessibility size instead
///   (`Scripts/screenshots.sh` and the large-text UI tests): the audit flags rows lower in lazy
///   lists and forms that do scale and wrap at that size.
/// - Issues on system chrome (navigation bars, toolbars, tab bars, alerts, the keyboard), on
///   content that the chrome currently covers (the audit does not scroll, and measures text
///   under the floating glass), and issues the audit cannot attach to an element are printed as
///   notes, not failed: app code cannot change them. The phase report lists them.
enum AccessibilityAudit {
  @MainActor
  static func run(_ app: XCUIApplication, screen: String) throws {
    try app.performAccessibilityAudit(for: .all.subtracting(.dynamicType)) { issue in
      guard let element = issue.element else {
        print("Audit note (\(screen)): \(issue.compactDescription), no element; not failed")
        return true
      }
      let described = "\(element.elementType) '\(element.identifier)' '\(element.label)'"
      if let bar = coveringChrome(element, in: app) {
        print(
          "Audit note (\(screen)): \(issue.compactDescription) on \(described) "
            + "\(element.frame) under or in system chrome \(bar); not failed")
        return true
      }
      if issue.auditType == .contrast, isCutByActionBar(element, in: app) {
        print(
          "Audit note (\(screen)): \(issue.compactDescription) on \(described) "
            + "\(element.frame) partly scrolled under the pinned onboarding button; not failed")
        return true
      }
      print("Audit issue (\(screen)): \(issue.compactDescription) on \(described)")
      print("Audit detail (\(screen)): \(issue.detailedDescription)")
      return false
    }
  }

  /// A row that the onboarding step's pinned Continue area cuts in half. The audit measures the
  /// contrast of the half-hidden text; scrolling shows it whole. Only elements that cross the
  /// area's top edge count: the area starts 12 points above the button (`onboardingActions`).
  @MainActor
  private static func isCutByActionBar(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    let button = app.buttons
      .matching(NSPredicate(format: "identifier BEGINSWITH 'onboarding-continue-'")).firstMatch
    guard button.exists else { return false }
    let top = button.frame.minY - 12
    return element.frame.minY < top && element.frame.maxY > top
  }

  /// The navigation bar, toolbar, tab bar, alert or keyboard that overlaps the element, if any.
  /// Containers larger than half the window are skipped: SwiftUI can report a toolbar as large
  /// as the whole screen, which would excuse every element.
  @MainActor
  private static func coveringChrome(_ element: XCUIElement, in app: XCUIApplication) -> String? {
    let frame = element.frame
    let window = app.windows.firstMatch.frame
    let halfWindow = window.width * window.height / 2
    let containers = [app.navigationBars, app.toolbars, app.tabBars, app.alerts, app.keyboards]
    for query in containers {
      for bar in query.allElementsBoundByIndex where bar.exists {
        let barFrame = bar.frame
        guard barFrame.width * barFrame.height < halfWindow, barFrame.intersects(frame) else {
          continue
        }
        return "\(bar.elementType) \(barFrame)"
      }
    }
    return nil
  }
}

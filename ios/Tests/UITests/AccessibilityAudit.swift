import XCTest

/// The project's accessibility-audit rule (03 Accessibility; DECISIONS.md, "Accessibility
/// audit"). Every UI test audits through here, so the rule lives in one place.
///
/// - Every category except Dynamic Type runs, and any issue on an element of ours fails.
/// - Dynamic Type is checked with screenshots at the largest accessibility size instead
///   (`Scripts/screenshots.sh` and the large-text UI tests): the audit flags rows lower in lazy
///   lists and forms that do scale and wrap at that size.
/// - Issues on system chrome (navigation bars, toolbars, tab bars and their bottom accessory,
///   alerts, the keyboard), on content that the chrome currently covers (the audit does not
///   scroll, and measures text under the floating glass), and issues the audit cannot attach to
///   an element are printed as notes, not failed: app code cannot change them. The phase report
///   lists them.
/// - The audit's contrast verdict on a text is checked against its pixels, because it also fails
///   black text on white. A text measuring `minimumContrast` or better is a note.
/// - An audit that runs out of time has no verdict, so it runs again, up to `maxAttempts`. Only
///   that error is retried: an issue fails at once, and the last timeout fails too.
enum AccessibilityAudit {
  /// WCAG AA for body text (03 Colour). Large text could pass at 3 : 1; one bar keeps it simple.
  private static let minimumContrast = 4.5

  private static let maxAttempts = 3

  @MainActor
  static func run(_ app: XCUIApplication, screen: String) throws {
    for attempt in 1...maxAttempts {
      do {
        try audit(app, screen: screen)
        return
      } catch let error as NSError where isTimeout(error) && attempt < maxAttempts {
        print("Audit note (\(screen)): attempt \(attempt) ran out of time; trying again")
      }
    }
  }

  /// XCTest's "Audit failed to complete in time". XCTest publishes no constant for the code.
  private static func isTimeout(_ error: NSError) -> Bool {
    error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56
  }

  @MainActor
  private static func audit(_ app: XCUIApplication, screen: String) throws {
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
      if issue.auditType == .contrast, element.elementType == .staticText,
        let ratio = measuredContrast(element), ratio >= minimumContrast
      {
        print(
          "Audit note (\(screen)): \(issue.compactDescription) on \(described), "
            + "measured \(String(format: "%.2f", ratio)) : 1; not failed")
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
    // The bar above the tab bar ("Log food") floats over content like the other chrome. Only
    // when it is on top: behind a sheet it still exists and covers nothing.
    let accessory = app.buttons["log-accessory"]
    if accessory.exists, accessory.isHittable, accessory.frame.intersects(frame) {
      return "bottom accessory \(accessory.frame)"
    }
    return nil
  }

  /// The contrast of a text as drawn: its commonest colour (the background) against the
  /// strongest colours that together cover at least 2 % of it (the glyphs, past their
  /// anti-aliased edges). Nil when the pixels cannot be read.
  @MainActor
  private static func measuredContrast(_ element: XCUIElement) -> Double? {
    guard let image = element.screenshot().image.cgImage,
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let data = context.data else { return nil }

    let pixelCount = image.width * image.height
    let bytes = data.bindMemory(to: UInt8.self, capacity: pixelCount * 4)
    var counts: [UInt32: Int] = [:]
    for offset in stride(from: 0, to: pixelCount * 4, by: 4) {
      let rgb =
        UInt32(bytes[offset]) << 16 | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2])
      counts[rgb, default: 0] += 1
    }
    guard let background = counts.max(by: { $0.value < $1.value })?.key else { return nil }

    let base = luminance(background)
    let ratios = counts.map { rgb, count in
      let other = luminance(rgb)
      return (ratio: (max(base, other) + 0.05) / (min(base, other) + 0.05), count: count)
    }
    var covered = 0
    for entry in ratios.sorted(by: { $0.ratio > $1.ratio }) {
      covered += entry.count
      if covered * 50 >= pixelCount { return entry.ratio }
    }
    return nil
  }

  /// WCAG relative luminance of a packed sRGB colour.
  private static func luminance(_ rgb: UInt32) -> Double {
    func linear(_ shift: UInt32) -> Double {
      let value = Double((rgb >> shift) & 0xFF) / 255
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
  }
}

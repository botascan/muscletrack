import XCTest

/// Export and import (F12, F22): the export screen offers JSON and CSV, says plainly that
/// exports are readable files, and opens the CLI import sheet; the accessibility audit.
final class DataTransferUITests: XCTestCase {
  @MainActor
  private func openDataTransfer() -> XCUIApplication {
    let app = FeatureUI.launch(self)
    FeatureUI.selectTab("Food", in: app)
    let link = app.buttons["food-data-transfer-link"]
    XCTAssertTrue(link.waitForExistence(timeout: 10))
    link.tap()
    XCTAssertTrue(app.navigationBars["Export and import"].waitForExistence(timeout: 5))
    return app
  }

  @MainActor
  func testExportOffersJSONAndCSV() throws {
    let app = openDataTransfer()
    let json = app.buttons["export-json"]
    XCTAssertTrue(json.waitForExistence(timeout: 10), "No JSON export")
    XCTAssertTrue(app.buttons["export-log-csv"].exists, "No log CSV export")
    XCTAssertTrue(app.buttons["export-weights-csv"].exists, "No weigh-ins CSV export")
    let note = app.staticTexts["export-privacy-note"]
    FeatureUI.scrollTo(note, in: app)
    XCTAssertTrue(note.label.hasPrefix("Exports are plain files."), note.label)
    try FeatureUI.audit(app, screen: "Export and import", in: self)
  }

  @MainActor
  func testShareSheetNamesTheFile() {
    let app = openDataTransfer()
    let csv = app.buttons["export-log-csv"]
    XCTAssertTrue(csv.waitForExistence(timeout: 10))
    csv.tap()
    // The system share sheet titles itself with the SharePreview title, the file name, and
    // offers to save the file.
    let sheet = app.otherElements["ActivityListView"]
    XCTAssertTrue(sheet.waitForExistence(timeout: 10), "No share sheet")
    let name = "MuscleTrack-export-2026-12-06-log.csv"
    let title = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier == %@ OR label == %@", name, name)
    ).firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 10), "The share sheet did not name the file")
    XCTAssertTrue(
      app.cells["Save to Files"].waitForExistence(timeout: 5), "The share sheet offers no file save"
    )
    FeatureUI.keepScreenshot(app, named: "Share sheet for the log CSV", in: self)
  }

  @MainActor
  func testCLIImportSheetExplainsWhereTheFileIs() throws {
    let app = openDataTransfer()
    let row = app.buttons["import-cli"]
    FeatureUI.scrollTo(row, in: app)
    row.tap()
    XCTAssertTrue(app.navigationBars["Import from the CLI"].waitForExistence(timeout: 5))
    let explanation = app.descendants(matching: .any)["cli-import-explanation"].firstMatch
    XCTAssertTrue(explanation.exists, "No explanation")
    XCTAssertTrue(app.buttons["cli-import-choose"].exists, "No file picker button")
    try FeatureUI.audit(app, screen: "Import from the CLI", in: self)
    app.buttons["cli-import-cancel"].tap()
    XCTAssertTrue(app.navigationBars["Import from the CLI"].waitForNonExistence(timeout: 5))
  }
}

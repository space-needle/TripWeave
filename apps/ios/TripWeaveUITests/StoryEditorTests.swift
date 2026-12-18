import XCTest

final class StoryEditorTests: XCTestCase {
  @MainActor
  func testTitleDescriptionAndPhotoChoicesSurviveRelaunch() {
    let app = XCUIApplication()
    app.launchEnvironment["TRIPWEAVE_UI_TEST_RUN"] = UUID().uuidString
    app.launch()
    app.buttons["open-trip"].tap()
    app.buttons["edit-story"].tap()

    let title = app.textFields["story-edit-title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("Jeju memories")
    let summary = app.descendants(matching: .any)["story-edit-summary"].firstMatch
    summary.tap()
    summary.typeText("First morning on the island")
    app.buttons["edit-photo-beach"].tap()
    app.buttons["스토리에서 제외"].tap()
    app.buttons["edit-photo-basalt"].tap()
    app.buttons["표지로 사용"].tap()
    app.buttons["save-story-edit"].tap()

    XCTAssertTrue(app.navigationBars["Jeju memories"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["story-summary"].exists)
    let basalt = app.buttons["photo-basalt"]
    XCTAssertTrue(basalt.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["photo-beach"].exists)
    app.buttons["전체 사진"].tap()
    XCTAssertTrue(app.buttons["photo-beach"].waitForExistence(timeout: 5))

    app.terminate()
    app.launch()
    app.buttons["open-trip"].tap()
    XCTAssertTrue(app.navigationBars["Jeju memories"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["story-summary"].label, "First morning on the island")
    XCTAssertTrue(app.buttons["photo-basalt"].exists)
    XCTAssertFalse(app.buttons["photo-beach"].exists)
  }
}

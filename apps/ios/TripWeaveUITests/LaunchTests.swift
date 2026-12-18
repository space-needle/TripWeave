import XCTest

final class LaunchTests: XCTestCase {
  @MainActor
  func testEmptyLibraryOnLaunch() {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.navigationBars["TripWeave"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["아직 여행이 없어요"].waitForExistence(timeout: 5))
  }
}

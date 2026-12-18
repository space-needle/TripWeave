import XCTest

final class LaunchTests: XCTestCase {
  @MainActor
  func testSampleMapAndSlideshowRoundTrip() {
    let app = XCUIApplication()
    app.launch()
    app.buttons["open-trip"].tap()
    XCTAssertTrue(app.navigationBars["제주에서 보낸 이틀"].waitForExistence(timeout: 10))
    app.buttons["select-day-1"].tap()

    let beach = app.buttons["photo-beach"]
    XCTAssertTrue(beach.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["photo-basalt"].exists)
    app.buttons["전체 사진"].tap()
    XCTAssertTrue(app.buttons["photo-basalt"].exists)
    beach.tap()

    app.buttons["슬라이드쇼"].tap()
    let title = app.staticTexts["slideshow-title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    XCTAssertEqual(title.label, "협재의 에메랄드빛 바다")
    let pause = app.buttons["일시정지"]
    if pause.exists { pause.tap() }
    app.buttons["다음 장면"].tap()
    XCTAssertEqual(title.label, "파도가 스치는 검은 바위")
    app.buttons["지도로 돌아가기"].tap()

    let caption = app.staticTexts["selected-photo-caption"]
    XCTAssertTrue(caption.waitForExistence(timeout: 5))
    XCTAssertTrue(caption.label.contains("파도가 스치는 검은 바위"))
  }

  @MainActor
  func testOverviewAutomaticallyAdvancesToDayMap() {
    let app = XCUIApplication()
    app.launch()
    app.buttons["open-trip"].tap()
    app.buttons["슬라이드쇼"].tap()

    let title = app.staticTexts["slideshow-title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    XCTAssertTrue(title.wait(for: \.label, toEqual: "5월 12일", timeout: 7))
  }
}

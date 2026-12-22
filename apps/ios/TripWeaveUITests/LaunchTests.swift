import XCTest

final class LaunchTests: XCTestCase {
  @MainActor
  func testSampleMapAndSlideshowRoundTrip() {
    let app = XCUIApplication()
    app.launch()
    app.buttons["open-trip"].tap()
    XCTAssertTrue(app.navigationBars["제주에서 보낸 이틀"].waitForExistence(timeout: 10))
    let day = app.buttons["day-marker-day-1"]
    XCTAssertTrue(day.waitForExistence(timeout: 5))
    let map = app.maps.firstMatch.frame
    XCTAssertEqual(map.width, app.frame.width, accuracy: 1)
    XCTAssertGreaterThan(map.height, app.frame.height * 0.6)
    XCTAssertEqual(app.buttons["photo-beach"].frame.minY, map.maxY + 4, accuracy: 3)
    day.tap()
    let stop = app.buttons["stop-marker-hyeopjae"]
    XCTAssertTrue(stop.waitForExistence(timeout: 5))
    stop.tap()
    XCTAssertFalse(app.buttons["photo-crater"].exists)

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

  @MainActor
  func testLanguageSwitchUpdatesStoryAndPersists() {
    let app = XCUIApplication()
    app.launch()
    let menu = app.buttons["app-language"]
    menu.tap()
    app.buttons["English"].tap()
    defer {
      app.terminate()
      app.launch()
      menu.tap()
      app.buttons["한국어"].tap()
    }
    let sample = app.buttons["open-trip"]
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    XCTAssertTrue(sample.label.contains("Two Days in Jeju"))

    app.terminate()
    app.launch()
    sample.tap()
    XCTAssertTrue(app.navigationBars["Two Days in Jeju"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Highlights"].exists)
    XCTAssertTrue(app.buttons["All Photos"].exists)
    app.buttons["edit-story"].tap()
    XCTAssertTrue(app.navigationBars["Edit Story"].waitForExistence(timeout: 5))
  }
}

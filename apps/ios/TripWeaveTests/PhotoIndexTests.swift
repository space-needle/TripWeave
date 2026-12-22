import Foundation
import Testing

@testable import TripWeave

private let utc = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(secondsFromGMT: 0)!
  return calendar
}()

private func record(_ id: String, day: Int, hour: Int, latitude: Double = 36) -> IndexedPhoto {
  let timestamp = Date(timeIntervalSince1970: Double(day * 86_400 + hour * 3_600))
  return IndexedPhoto(
    modified: timestamp,
    capture: Capture(
      id: id, timestamp: timestamp, point: StoryPoint(latitude: latitude, longitude: 127)))
}

private func records(_ prefix: String, day: Int, latitude: Double = 36) -> [String: IndexedPhoto] {
  Dictionary(
    uniqueKeysWithValues: [10, 12, 14].map { hour in
      let id = "\(prefix)-\(hour)"
      return (id, record(id, day: day, hour: hour, latitude: latitude))
    })
}

private func checkEquivalentToFullDiscovery(_ index: PhotoIndex, calendar: Calendar = utc) {
  let complete = TripDiscovery(calendar: calendar).discover(
    index.photos.values.compactMap(\.capture))
  // IDs are assigned once in the persistent index and intentionally differ in fresh results.
  func normalized(_ trips: [Trip]) -> [Trip] {
    trips.map {
      var trip = $0
      trip.id = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
      return trip
    }
  }
  #expect(normalized(complete) == normalized(index.trips))
}

@Test func incrementalScanUsesStableIDsAcrossEditsAndNoop() throws {
  var index = PhotoIndex()
  index.update(
    with: records("recent", day: 250).merging(records("old", day: 10)) { a, _ in a }, removing: [],
    calendar: utc)
  let recent = try #require(index.trips.first)
  let older = try #require(index.trips.last)
  index.update(with: ["old-new": record("old-new", day: 10, hour: 9)], removing: [], calendar: utc)
  #expect(index.trips.first == recent)
  #expect(index.trips.last?.id == older.id)

  index.update(
    with: ["old-10": record("old-10", day: 250, hour: 16)], removing: ["old-12"], calendar: utc)
  #expect(index.trips.first?.id == recent.id)
  #expect(index.trips.first?.photoIDs.contains("old-10") == true)
  #expect(index.photos["old-12"] == nil)
  checkEquivalentToFullDiscovery(index)

  let previous = index.trips
  index.update(with: [:], removing: [], calendar: utc)
  #expect(index.trips == previous)
}

@Test func delayedPhotoCanMergeTripsAndDeletionSplitsThemAgain() throws {
  var index = PhotoIndex()
  index.update(
    with: records("left", day: 20).merging(records("right", day: 23)) { a, _ in a }, removing: [],
    calendar: utc)
  let ids = Set(index.trips.map(\.id))
  index.update(with: ["bridge": record("bridge", day: 21, hour: 23)], removing: [], calendar: utc)
  #expect(index.trips.count == 1)
  #expect(index.trips.first.map { ids.contains($0.id) } == true)
  let merged = try #require(index.trips.first?.id)
  checkEquivalentToFullDiscovery(index)
  index.update(with: [:], removing: ["bridge"], calendar: utc)
  #expect(index.trips.count == 2)
  #expect(index.trips.filter { $0.id == merged }.count == 1)
  #expect(Set(index.trips.flatMap(\.photoIDs)).count == 6)
  checkEquivalentToFullDiscovery(index)
}

@Test func oldPhotoCanChangeRecurringAreaForNearbyDates() {
  let home = Dictionary(
    uniqueKeysWithValues: [1, 2, 8, 9, 15, 16, 22].map { day in
      let id = "home-\(day)"
      return (id, record(id, day: day, hour: 12, latitude: 37))
    })
  var index = PhotoIndex()
  index.update(
    with: home.merging(records("away", day: 25)) { a, _ in a }, removing: [], calendar: utc)
  #expect(index.trips.first?.discovery?.confidence == .insufficientHistory)
  index.update(
    with: ["home-23": record("home-23", day: 23, hour: 12, latitude: 37)], removing: [],
    calendar: utc)
  #expect(index.trips.first?.discovery?.confidence == .recurringArea)
  checkEquivalentToFullDiscovery(index)
}

@Test func replacingAccessibleIDsDropsPreviouslyVisibleCaptures() {
  var index = PhotoIndex()
  index.update(with: records("away", day: 25), removing: [], calendar: utc)
  #expect(index.trips.count == 1)
  index.update(with: [:], removing: ["away-10"], calendar: utc)
  #expect(index.photos["away-10"] == nil)
  #expect(index.trips.isEmpty)
  checkEquivalentToFullDiscovery(index)
}

@Test func snapshotCommitsTokenAndIndexTogetherAndCanBePurged() throws {
  let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let firstStore = PhotoIndexStore(directory: directory)
  var index = PhotoIndex()
  index.cursor = Data([1, 2, 3])
  index.update(with: records("away", day: 25), removing: [], calendar: utc)
  try firstStore.save(index)

  let restarted = PhotoIndexStore(directory: directory)
  let snapshot = try restarted.load()
  let loaded = try #require(snapshot)
  #expect(loaded.cursor == index.cursor)
  #expect(loaded.photos == index.photos)
  #expect(loaded.trips == index.trips)
  #expect(
    try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
  try restarted.purge()
  try restarted.purge()
  #expect(try restarted.load() == nil)
}

@Test func sceneRestorationFollowsPhotoAcrossVisitsAndFallsBackAfterRemoval() throws {
  var index = PhotoIndex()
  index.update(with: records("away", day: 25), removing: [], calendar: utc)
  let previous = try #require(index.trips.first)
  let selected = try #require(
    previous.scenes(highlightsOnly: false).first { $0.photoID == "away-12" })
  index.update(
    with: ["new": record("new", day: 25, hour: 9, latitude: 35)], removing: [], calendar: utc)
  let updated = try #require(index.trips.first)
  #expect(updated.restoring(selected, from: previous).photoID == "away-12")
  index.update(with: [:], removing: ["away-12"], calendar: utc)
  let without = try #require(index.trips.first)
  let remainingDay = try #require(without.days.first?.id)
  #expect(without.restoring(selected, from: previous) == .day(remainingDay))
}

@Test func cachedPlaceNamesAndLocalStoryDaysUpdateExistingTrips() throws {
  var deviceCalendar = Calendar(identifier: .gregorian)
  deviceCalendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
  let seoul = StoryPoint(latitude: 37.56, longitude: 126.97)
  let parser = ISO8601DateFormatter()
  let captures = try ["2025-01-01T18:30:00Z", "2025-01-01T19:15:00Z", "2025-01-01T22:00:00Z"]
    .enumerated().map { offset, value in
      Capture(
        id: "seoul-\(offset)", timestamp: try #require(parser.date(from: value)), point: seoul)
    }
  var index = PhotoIndex()
  let records = Dictionary(
    uniqueKeysWithValues: captures.map { ($0.id, IndexedPhoto(modified: nil, capture: $0)) })
  index.update(with: records, removing: [], calendar: deviceCalendar)
  let raw = try #require(index.trips.first)
  #expect(index.presentedTrips.first?.usesEstimatedTime == true)
  #expect(raw.days.map(\.title) == ["1월 1일"])
  #expect(raw.days.first?.stops.first?.name == "방문지 1")

  index.places = [seoul: ResolvedPlace(name: "서울", timeZoneID: "Asia/Seoul")]
  let restored = try JSONDecoder().decode(PhotoIndex.self, from: JSONEncoder().encode(index))
  let story = try #require(restored.presentedTrips.first)
  #expect(story.id == raw.id)
  #expect(story.usesEstimatedTime == false)
  #expect(story.days.map(\.title) == ["1월 1일", "1월 2일"])
  let stops = story.days.flatMap(\.stops)
  #expect(stops.map(\.name) == ["서울", "서울", "서울"])
  #expect(stops.flatMap(\.photos).map(\.time) == ["03:30", "04:15", "07:00"])
  #expect(restored.photos == records)

  index.update(with: [:], removing: Set(records.keys), calendar: deviceCalendar)
  #expect(index.places?.isEmpty == true)
  #expect(index.presentedTrips.isEmpty)
}

@Test func localTimesUseHistoricalDaylightSavingAndKeepUnresolvedStops() throws {
  let newYork = StoryPoint(latitude: 40.76, longitude: -73.98)
  let nearby = StoryPoint(latitude: 40.78, longitude: -73.98)
  let parser = ISO8601DateFormatter()
  let values = ["2025-03-09T06:30:00Z", "2025-03-09T07:30:00Z", "2025-03-09T10:00:00Z"]
  let photos = try Dictionary(
    uniqueKeysWithValues: values.enumerated().map { offset, value in
      let capture = Capture(
        id: "ny-\(offset)", timestamp: try #require(parser.date(from: value)),
        point: offset < 2 ? newYork : nearby)
      return (capture.id, IndexedPhoto(modified: nil, capture: capture))
    })
  var index = PhotoIndex()
  index.update(with: photos, removing: [], calendar: utc)
  index.places = [newYork: ResolvedPlace(name: "뉴욕", timeZoneID: "America/New_York")]
  let story = try #require(index.presentedTrips.first)
  let stops = story.days.flatMap(\.stops)
  #expect(story.usesEstimatedTime == true)
  #expect(stops.map(\.name) == ["뉴욕", "방문지 1"])
  #expect(stops.flatMap(\.photos).map(\.time) == ["01:30", "03:30", "10:00"])
  #expect(story.days.map(\.title) == ["3월 8일", "3월 9일"])
}

@Test func existingTripsGainLocalizedDateAndStopDataWithoutChangingIdentity() throws {
  var index = PhotoIndex()
  let photos = records("trip", day: 25)
  index.update(with: photos, removing: [], calendar: utc)
  let originalID = try #require(index.trips.first?.id)
  for dateIndex in index.trips[0].days.indices {
    index.trips[0].days[dateIndex].calendarDate = nil
  }

  let rebuilt = index.update(with: [:], removing: [], calendar: utc)
  #expect(rebuilt)
  let trip = try #require(index.trips.first)
  #expect(trip.id == originalID)
  #expect(index.photos == photos)
  let english = AppLanguage.english.story(trip)
  #expect(english.title == "Possible Trip · Jan 26, 1970")
  #expect(english.days.first?.title == "Jan 26")
  let stop = try #require(english.days.first?.stops.first)
  #expect(stop.name == "Stop 1")
  #expect(stop.photos.first?.caption == "Photo · 10:00")
}

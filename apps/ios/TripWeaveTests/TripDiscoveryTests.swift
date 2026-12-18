import Foundation
import Testing

@testable import TripWeave

private struct Fixtures {
  let home = StoryPoint(latitude: 37.56, longitude: 126.97)
  let away = StoryPoint(latitude: 37.84, longitude: 127.52)
  let otherStop = StoryPoint(latitude: 37.86, longitude: 127.54)
  let calendar: Calendar = {
    var value = Calendar(identifier: .gregorian)
    value.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
    return value
  }()

  func photo(_ id: String, day: Int, hour: Int, point: StoryPoint?) -> Capture {
    Capture(
      id: id,
      timestamp: calendar.date(from: DateComponents(year: 2025, month: 1, day: day, hour: hour))!,
      point: point)
  }

  var recurringPhotos: [Capture] {
    [1, 2, 8, 9, 15, 16, 22, 23].map { photo("home-\($0)", day: $0, hour: 12, point: home) }
  }
}

@Test func discoversDayTripAndClosesAtHome() throws {
  let fixture = Fixtures()
  let records =
    fixture.recurringPhotos + [
      fixture.photo("away-1", day: 25, hour: 11, point: fixture.away),
      fixture.photo("away-2", day: 25, hour: 14, point: fixture.away),
      fixture.photo("away-3", day: 25, hour: 16, point: fixture.otherStop),
      fixture.photo("back", day: 25, hour: 18, point: fixture.home),
    ]
  let trips = TripDiscovery(calendar: fixture.calendar).discover(Array(records.reversed()))
  #expect(trips.count == 1)
  let trip = try #require(trips.first)
  #expect(trip.discovery?.confidence == .recurringArea)
  #expect(trip.days.count == 1)
  #expect(trip.days.first?.stops.count == 3)
  #expect(
    trip.scenes(highlightsOnly: false).compactMap(\.photoID) == ["away-1", "away-2", "away-3"])
  #expect(trip.days.first?.stops.first?.photos.first?.source == .photoLibrary)
}

@Test func sparseHistoryProducesLowConfidenceAndSplitsLongGaps() {
  let fixture = Fixtures()
  let records = [
    fixture.photo("one", day: 2, hour: 11, point: fixture.away),
    fixture.photo("two", day: 2, hour: 13, point: fixture.away),
    fixture.photo("three", day: 2, hour: 14, point: fixture.away),
    fixture.photo("short", day: 6, hour: 9, point: fixture.otherStop),
    fixture.photo("noGPS", day: 6, hour: 20, point: nil),
  ]
  let trips = TripDiscovery(calendar: fixture.calendar).discover(records)
  #expect(trips.count == 1)
  #expect(trips.first?.discovery?.confidence == .insufficientHistory)
  #expect(
    trips.first?.scenes(highlightsOnly: false).compactMap(\.photoID) == ["one", "two", "three"])
}

@Test func recurringVisitsAndShortBurstsAreNotTrips() {
  let fixture = Fixtures()
  let records =
    fixture.recurringPhotos + [
      fixture.photo("near", day: 25, hour: 8, point: fixture.home),
      fixture.photo("quick-1", day: 25, hour: 9, point: fixture.away),
      fixture.photo("quick-2", day: 25, hour: 10, point: fixture.away),
      fixture.photo("quick-3", day: 25, hour: 11, point: fixture.away),
      fixture.photo("back", day: 25, hour: 12, point: fixture.home),
    ]
  #expect(TripDiscovery(calendar: fixture.calendar).discover(records).isEmpty)
}

@Test func afterMidnightRemainsInPreviousStoryDay() throws {
  let fixture = Fixtures()
  let records = [
    fixture.photo("evening", day: 2, hour: 23, point: fixture.away),
    fixture.photo("midnight", day: 3, hour: 0, point: fixture.away),
    fixture.photo("late", day: 3, hour: 2, point: fixture.away),
  ]
  let trip = try #require(TripDiscovery(calendar: fixture.calendar).discover(records).first)
  #expect(trip.days.map(\.title) == ["1월 2일"])
}

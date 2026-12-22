import Testing

@testable import TripWeave

@Test func sampleStoryFollowsWebSceneOrder() throws {
  let trip = try #require(SampleTripStore().trips().first)
  let highlights = trip.scenes(highlightsOnly: true)
  #expect(
    highlights == [
      .overview, .day("day-1"), .stop(day: "day-1", stop: "hyeopjae"),
      .photo(day: "day-1", stop: "hyeopjae", photo: "beach"),
      .stop(day: "day-1", stop: "geum"),
      .photo(day: "day-1", stop: "geum", photo: "crater"),
      .day("day-2"), .stop(day: "day-2", stop: "seongsan"),
      .photo(day: "day-2", stop: "seongsan", photo: "sunrise"),
    ])
  let all = trip.scenes(highlightsOnly: false)
  #expect(all.compactMap(\.photoID) == ["beach", "basalt", "crater", "sunrise"])
  #expect(highlights.first?.duration == .seconds(3))
  #expect(highlights.last?.duration == .seconds(5))
}

@Test func skipsDaysAndStopsWithoutMatchingPhotos() throws {
  var trip = try #require(SampleTripStore().trips().first)
  let day = trip.days[0]
  let stop = day.stops[0]
  trip.days = [
    day, StoryDay(id: "empty", title: "빈 날짜", stops: []),
    StoryDay(
      id: "excluded", title: "제외 날짜",
      stops: [
        StoryStop(id: "other", name: "방문지", point: stop.point, photos: [stop.photos[1]])
      ]),
  ]
  #expect(trip.scenes(highlightsOnly: true).allSatisfy { $0.dayID == nil || $0.dayID == day.id })
  #expect(trip.scenes(highlightsOnly: false).contains(.day("excluded")))
}

@Test func markerPhotosUseTheCoverAndRespectPhotoVisibility() throws {
  var trip = try #require(SampleTripStore().trips().first)
  let photos = try #require(trip.days.first?.stops.first?.photos)
  trip.coverPhotoID = "basalt"
  #expect(trip.markerPhoto(in: photos, highlightsOnly: false)?.id == "basalt")
  #expect(trip.markerPhoto(in: photos, highlightsOnly: true)?.id == "beach")

  let edited = trip.applying(StoryEdit(choices: ["basalt": .exclude]), highlights: nil)
  let visible = try #require(edited.days.first?.stops.first?.photos)
  #expect(trip.markerPhoto(in: visible, highlightsOnly: false)?.id == "beach")
  #expect(trip.markerPhoto(in: Array(visible.dropFirst()), highlightsOnly: false) == nil)
}

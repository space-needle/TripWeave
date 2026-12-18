import Testing

@testable import TripWeave

@Test func selectsBestOfSimilarNeighborsAndKeepsEveryStop() throws {
  let trip = try #require(SampleTripStore().trips().first)
  let measurements = [
    "beach": HighlightMeasurement(quality: 0.2, matchesPrevious: false, visuallyAnalyzed: true),
    "basalt": HighlightMeasurement(quality: 0.9, matchesPrevious: true, visuallyAnalyzed: true),
    "crater": HighlightMeasurement(quality: 0.6, matchesPrevious: false, visuallyAnalyzed: true),
  ]
  let result = StoryHighlights.select(from: trip, measurements: measurements, dailyLimit: 1)
  #expect(result.selected == ["basalt", "crater", "sunrise"])
  #expect(result.duplicateIDs == ["beach"])
  #expect(result.coverID == "basalt")
  #expect(result.confidence == .partial)
}

@Test func allocatesExtrasAcrossTheDayAndHandlesOfflinePhotos() throws {
  var trip = try #require(SampleTripStore().trips().first)
  trip.days[0].stops[0].photos = (0...5).map {
    StoryPhoto(id: "p\($0)", caption: "사진", time: "10:0\($0)")
  }
  trip.days = [trip.days[0]]
  let result = StoryHighlights.select(from: trip, measurements: [:], dailyLimit: 4)
  #expect(result.selected == ["p0", "p1", "p3", "crater"])
  #expect(result.confidence == .chronological)
}

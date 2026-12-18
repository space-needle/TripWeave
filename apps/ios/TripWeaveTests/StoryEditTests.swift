import Foundation
import Testing

@testable import TripWeave

@Test func manualChoicesAndOrderWinAfterAutomaticSelectionChanges() throws {
  let original = try #require(SampleTripStore().trips().first)
  var edit = StoryEdit(title: "제주의 기억", summary: "첫 바다")
  edit.coverID = "basalt"
  edit.choose(.exclude, for: "beach")
  edit.choose(.include, for: "crater")
  edit.replaceOrder(with: Array(original.days[0].stops[0].photos.reversed()))

  let result = StoryHighlights.select(from: original, measurements: [:], dailyLimit: 0)
  let edited = original.applying(edit, highlights: result)
  #expect(edited.title == "제주의 기억")
  #expect(edited.summary == "첫 바다")
  #expect(edited.coverPhoto?.id == "basalt")
  #expect(
    edited.scenes(highlightsOnly: true).compactMap(\.photoID) == ["basalt", "crater", "sunrise"])
  #expect(
    edited.scenes(highlightsOnly: false).compactMap(\.photoID) == ["basalt", "crater", "sunrise"])
  #expect(
    edited.scenes(highlightsOnly: false, includeExcluded: true).compactMap(\.photoID)
      == ["basalt", "beach", "crater", "sunrise"])
  #expect(original.days[0].stops[0].photos.map(\.id) == ["beach", "basalt"])

  let rescored = StoryHighlights.select(
    from: original,
    measurements: [
      "beach": HighlightMeasurement(quality: 0.1, matchesPrevious: false, visuallyAnalyzed: true),
      "basalt": HighlightMeasurement(quality: 0.95, matchesPrevious: true, visuallyAnalyzed: true),
      "sunrise": HighlightMeasurement(quality: 1, matchesPrevious: false, visuallyAnalyzed: true),
    ])
  #expect(rescored.coverID == "sunrise")
  #expect(original.applying(edit, highlights: rescored) == edited)

  edit.choose(.automatic, for: "beach")
  let restored = original.applying(edit, highlights: result)
  #expect(
    restored.scenes(highlightsOnly: true).compactMap(\.photoID) == [
      "basalt", "beach", "crater", "sunrise",
    ])
}

@Test func editsPersistSeparatelyAndDropInaccessiblePhotoReferences() throws {
  let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let store = PhotoIndexStore(directory: directory)
  let trip = try #require(SampleTripStore().trips().first)
  var edit = StoryEdit(title: "제주의 기억", summary: "첫 바다", coverID: "basalt")
  edit.anchors = trip.photoIDs
  edit.choices = ["basalt": .include, "beach": .exclude]
  edit.order = ["basalt", "beach"]
  try store.saveStoryEdits([trip.id: edit])
  try store.save(PhotoIndex(trips: [trip]))
  try store.purge()
  #expect(try store.load() == nil)

  let saved = try store.loadStoryEdits()
  var restored = try #require(saved[trip.id])
  #expect(restored == edit)
  restored.keepOnly(["beach"])
  #expect(restored.title == edit.title)
  #expect(restored.summary == edit.summary)
  #expect(restored.coverID == nil)
  #expect(restored.choices == ["beach": .exclude])
  #expect(restored.order == ["beach"])
  #expect(restored.anchors == ["beach"])
}

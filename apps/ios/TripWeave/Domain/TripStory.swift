import Foundation

struct StoryPoint: Hashable, Codable, Sendable {
  let latitude: Double
  let longitude: Double
}

struct ResolvedPlace: Equatable, Codable, Sendable {
  let name: String?
  let timeZoneID: String?
  private(set) var source = "reverse_geocoding"
  private(set) var confidence = "estimated_from_stop_coordinate"
  private(set) var algorithmVersion = 1
}

struct StoryPhoto: Identifiable, Equatable, Codable, Sendable {
  let id: String
  var caption: String
  let time: String
  var highlight = true
  var source = Source.bundle
  var revision: Date?
  var storyExcluded: Bool?
  var isExcluded: Bool { storyExcluded == true }

  enum Source: Equatable, Codable, Sendable { case bundle, photoLibrary }
}

struct StoryStop: Identifiable, Equatable, Codable, Sendable {
  let id: String
  var name: String
  let point: StoryPoint
  var photos: [StoryPhoto]
  var fallbackNumber: Int?
}

struct StoryDay: Identifiable, Equatable, Codable, Sendable {
  let id: String
  var title: String
  var stops: [StoryStop]
  var calendarDate: Date?
}

enum StoryScene: Equatable, Codable, Sendable {
  case overview
  case day(String)
  case stop(day: String, stop: String)
  case photo(day: String, stop: String, photo: String)

  var duration: Duration {
    if case .photo = self { return .seconds(5) }
    return .seconds(3)
  }

  var dayID: String? {
    switch self {
    case .overview: nil
    case .day(let day), .stop(let day, _), .photo(let day, _, _): day
    }
  }

  var stopID: String? {
    switch self {
    case .stop(_, let stop), .photo(_, let stop, _): stop
    default: nil
    }
  }

  var photoID: String? {
    if case .photo(_, _, let photo) = self { return photo }
    return nil
  }
}

extension Trip {
  func markerPhoto(in photos: [StoryPhoto], highlightsOnly: Bool) -> StoryPhoto? {
    let visible = photos.lazy.filter { !$0.isExcluded && (!highlightsOnly || $0.highlight) }
    return visible.first { $0.id == coverPhotoID }
      ?? visible.first(where: \.highlight) ?? visible.first
  }

  var photoIDs: Set<String> {
    Set(days.flatMap { $0.stops.flatMap { $0.photos.map(\.id) } })
  }

  func restoring(_ selection: StoryScene, from old: Trip) -> StoryScene {
    let choices = scenes(highlightsOnly: false)
    if let id = selection.photoID {
      if let photo = choices.first(where: { $0.photoID == id }) { return photo }
      if let stop = old.days.first(where: { $0.id == selection.dayID })?.stops.first(where: {
        $0.id == selection.stopID
      }),
        let index = stop.photos.firstIndex(where: { $0.id == id })
      {
        for candidate in stop.photos.dropFirst(index + 1) {
          if let photo = choices.first(where: { $0.photoID == candidate.id }) { return photo }
        }
      }
    }
    if let oldDay = old.days.first(where: { $0.id == selection.dayID }),
      let currentDay = days.first(where: { $0.id == oldDay.id || $0.title == oldDay.title })
    {
      if selection.photoID == nil,
        let oldStop = oldDay.stops.first(where: { $0.id == selection.stopID })
      {
        let ids = Set(oldStop.photos.map(\.id))
        if let matching = currentDay.stops.first(where: {
          $0.photos.contains { ids.contains($0.id) }
        }) {
          return .stop(day: currentDay.id, stop: matching.id)
        }
      }
      return .day(currentDay.id)
    }
    return .overview
  }

  func scenes(highlightsOnly: Bool, includeExcluded: Bool = false) -> [StoryScene] {
    let chapters: [StoryScene] = days.flatMap { day -> [StoryScene] in
      let visits: [StoryScene] = day.stops.flatMap { stop -> [StoryScene] in
        let photos = stop.photos.filter {
          (includeExcluded || !$0.isExcluded) && (!highlightsOnly || $0.highlight)
        }
        guard !photos.isEmpty else { return [] }
        return [.stop(day: day.id, stop: stop.id)]
          + photos.map {
            .photo(day: day.id, stop: stop.id, photo: $0.id)
          }
      }
      return visits.isEmpty ? [] : [.day(day.id)] + visits
    }
    return chapters.isEmpty ? [] : [.overview] + chapters
  }
}

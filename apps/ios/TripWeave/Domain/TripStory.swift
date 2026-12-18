struct StoryPoint: Equatable, Sendable {
  let latitude: Double
  let longitude: Double
}

struct StoryPhoto: Identifiable, Equatable, Sendable {
  let id: String
  let caption: String
  let time: String
  var highlight = true
  var source = Source.bundle

  enum Source: Equatable, Sendable { case bundle, photoLibrary }
}

struct StoryStop: Identifiable, Equatable, Sendable {
  let id: String
  let name: String
  let point: StoryPoint
  let photos: [StoryPhoto]
}

struct StoryDay: Identifiable, Equatable, Sendable {
  let id: String
  let title: String
  let stops: [StoryStop]
}

enum StoryScene: Equatable, Sendable {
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
  func scenes(highlightsOnly: Bool) -> [StoryScene] {
    let chapters: [StoryScene] = days.flatMap { day -> [StoryScene] in
      let visits: [StoryScene] = day.stops.flatMap { stop -> [StoryScene] in
        let photos = stop.photos.filter { !highlightsOnly || $0.highlight }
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

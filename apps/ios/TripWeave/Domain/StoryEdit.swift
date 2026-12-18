import Foundation

struct StoryEdit: Codable, Equatable, Sendable {
  enum Choice: String, Codable, CaseIterable, Sendable {
    case automatic, include, exclude
  }

  var title = ""
  var summary = ""
  var coverID: String?
  var choices: [String: Choice] = [:]
  var order: [String] = []
  var anchors: Set<String> = []

  var isEmpty: Bool {
    title.isEmpty && summary.isEmpty && coverID == nil && choices.isEmpty && order.isEmpty
  }

  mutating func choose(_ choice: Choice, for id: String) {
    choices[id] = choice == .automatic ? nil : choice
    if choice == .exclude && coverID == id { coverID = nil }
  }

  mutating func keepOnly(_ allowed: Set<String>) {
    choices = choices.filter { allowed.contains($0.key) }
    order = order.filter(allowed.contains)
    anchors.formIntersection(allowed)
    if let coverID, !allowed.contains(coverID) { self.coverID = nil }
  }

  func ordered(_ photos: [StoryPhoto]) -> [StoryPhoto] {
    guard !order.isEmpty else { return photos }
    let rank = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: min)
    return photos.sorted { rank[$0.id, default: .max] < rank[$1.id, default: .max] }
  }

  mutating func replaceOrder(with photos: [StoryPhoto]) {
    let ids = photos.map(\.id)
    let moved = Set(ids)
    order.removeAll(where: moved.contains)
    order.append(contentsOf: ids)
  }
}

extension Trip {
  var coverPhoto: StoryPhoto? {
    let photos = days.flatMap { $0.stops.flatMap(\.photos) }
    return photos.first { $0.id == coverPhotoID && !$0.isExcluded }
      ?? photos.first { $0.highlight && !$0.isExcluded }
      ?? photos.first { !$0.isExcluded }
  }

  func applying(_ edit: StoryEdit?, highlights: StoryHighlights?) -> Trip {
    var trip = self
    guard edit != nil || highlights != nil else { return trip }
    if let edit {
      if !edit.title.isEmpty { trip.title = edit.title }
      if !edit.summary.isEmpty { trip.summary = edit.summary }
    }
    trip.coverPhotoID = edit?.coverID ?? highlights?.coverID
    trip.days = days.map { day in
      var day = day
      day.stops = day.stops.map { stop in
        var stop = stop
        stop.photos = (edit?.ordered(stop.photos) ?? stop.photos).map { photo in
          var photo = photo
          switch edit?.choices[photo.id] {
          case .include: photo.highlight = true
          case .exclude:
            photo.highlight = false
            photo.storyExcluded = true
          default: photo.highlight = highlights?.selected.contains(photo.id) ?? photo.highlight
          }
          // An explicitly chosen cover is included unless the user later excludes it.
          if edit?.coverID == photo.id, !photo.isExcluded { photo.highlight = true }
          return photo
        }
        return stop
      }
      return day
    }
    return trip
  }
}

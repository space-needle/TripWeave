struct HighlightMeasurement: Equatable, Sendable {
  let quality: Float
  let matchesPrevious: Bool
  let visuallyAnalyzed: Bool
}

struct StoryHighlights: Equatable, Sendable {
  let selected: Set<String>
  let coverID: String?
  let duplicateIDs: Set<String>
  let source = "on_device_photo_analysis"
  let algorithmVersion = 1
  let confidence: Confidence

  enum Confidence: Equatable, Sendable { case visual, partial, chronological }

  static func select(
    from trip: Trip, measurements: [String: HighlightMeasurement], dailyLimit: Int = 12
  ) -> Self {
    var selected = Set<String>()
    var duplicates = Set<String>()
    var cover: StoryPhoto?

    func score(_ photo: StoryPhoto) -> Float { measurements[photo.id]?.quality ?? 0 }
    func best(_ photos: [StoryPhoto]) -> StoryPhoto? {
      photos.max { score($0) < score($1) }
    }

    for day in trip.days {
      var extras: [StoryPhoto] = []
      var representatives = 0
      for stop in day.stops {
        var groups: [[StoryPhoto]] = []
        for photo in stop.photos {
          if measurements[photo.id]?.matchesPrevious == true, !groups.isEmpty {
            groups[groups.count - 1].append(photo)
          } else {
            groups.append([photo])
          }
        }
        let candidates = groups.compactMap { group -> StoryPhoto? in
          guard let winner = best(group) else { return nil }
          duplicates.formUnion(group.lazy.filter { $0.id != winner.id }.map(\.id))
          return winner
        }
        guard let winner = best(candidates) else { continue }
        representatives += 1
        selected.insert(winner.id)
        if cover.map({ score(winner) > score($0) }) ?? true { cover = winner }
        extras.append(contentsOf: candidates.filter { $0.id != winner.id })
      }
      // Take one photo from each evenly sized chronological interval.
      let remaining = min(extras.count, max(0, dailyLimit - representatives))
      for slot in 0..<remaining {
        let range = (slot * extras.count / remaining)..<((slot + 1) * extras.count / remaining)
        if let photo = best(Array(extras[range])) { selected.insert(photo.id) }
      }
    }
    let visual = measurements.values.filter(\.visuallyAnalyzed).count
    let confidence: Confidence =
      visual == 0 ? .chronological : visual == trip.photoIDs.count ? .visual : .partial
    return Self(
      selected: selected, coverID: cover?.id, duplicateIDs: duplicates, confidence: confidence)
  }
}

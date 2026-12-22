import Foundation

struct IndexedPhoto: Equatable, Codable, Sendable {
  let modified: Date?
  let capture: Capture?
}

struct PhotoIndex: Codable, Sendable {
  var cursor: Data?
  var limited = false
  var timeZone: String?
  var photos: [String: IndexedPhoto] = [:]
  var trips: [Trip] = []
  var places: [StoryPoint: ResolvedPlace]?

  var presentedTrips: [Trip] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone.flatMap(TimeZone.init(identifier:)) ?? .current
    let discovery = TripDiscovery(calendar: calendar)
    return trips.map { discovery.localize($0, photos: photos, places: places ?? [:]) }
  }

  mutating func prunePlaces() {
    guard let places, !places.isEmpty else { return }
    let active = Set(trips.flatMap { $0.days.flatMap { $0.stops.map(\.point) } })
    self.places = places.filter { active.contains($0.key) }
  }

  @discardableResult
  mutating func update(
    with replacements: [String: IndexedPhoto], removing removed: Set<String>, calendar: Calendar
  ) -> Bool {
    let zone = calendar.timeZone.identifier
    let rebuildAll = timeZone != zone || trips.contains { $0.days.first?.calendarDate == nil }
    if timeZone == nil && photos.isEmpty {
      photos = replacements
      trips = TripDiscovery(calendar: calendar).discover(photos.values.compactMap(\.capture))
      timeZone = zone
      return true
    }

    var changedDays = Set<Date>()
    var changedPhotos = Set<Date>()
    var contentChanged = rebuildAll
    func mark(_ before: Capture?, _ after: Capture?) {
      guard !rebuildAll, before != after else { return }
      let geographyChanged = before?.timestamp != after?.timestamp || before?.point != after?.point
      for capture in [before, after].compactMap({ $0 }) where capture.point != nil {
        if geographyChanged {
          changedDays.insert(calendar.startOfDay(for: capture.timestamp))
        } else {
          changedPhotos.insert(capture.timestamp)
        }
      }
    }

    for (id, record) in replacements where photos[id] != record {
      mark(photos[id]?.capture, record.capture)
      photos[id] = record
      contentChanged = true
    }
    for id in removed where replacements[id] == nil {
      if let previous = photos.removeValue(forKey: id) {
        mark(previous.capture, nil)
        contentChanged = true
      }
    }

    if rebuildAll || !changedDays.isEmpty || !changedPhotos.isEmpty {
      let ranges =
        changedDays.map { start in
          let lower =
            calendar.date(byAdding: .day, value: -TripDiscovery.historyDays, to: start) ?? start
          let upper =
            calendar.date(byAdding: .day, value: TripDiscovery.historyDays + 1, to: start) ?? start
          return lower...upper
        } + changedPhotos.map { $0...$0 }
      trips = TripDiscovery(calendar: calendar).discover(
        photos.values.compactMap(\.capture), previous: trips,
        affected: rebuildAll ? nil : Self.merge(ranges))
    }
    if contentChanged { prunePlaces() }
    timeZone = zone
    return contentChanged
  }

  private static func merge(_ ranges: [ClosedRange<Date>]) -> [ClosedRange<Date>] {
    var merged: [ClosedRange<Date>] = []
    for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
      if let last = merged.last, last.overlaps(range) {
        merged[merged.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
      } else {
        merged.append(range)
      }
    }
    return merged
  }
}

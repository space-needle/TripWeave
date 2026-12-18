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

  mutating func update(
    with replacements: [String: IndexedPhoto], removing removed: Set<String>, calendar: Calendar
  ) {
    var affected: [ClosedRange<Date>] = []
    for id in removed.union(replacements.keys) {
      let before = photos[id]?.capture
      let after = replacements[id]?.capture
      photos[id] = replacements[id]
      guard before != after else { continue }
      let geographyChanged = before?.timestamp != after?.timestamp || before?.point != after?.point
      for date in [before, after].compactMap({ capture in
        capture?.point == nil ? nil : capture?.timestamp
      }) {
        if geographyChanged {
          let start = calendar.startOfDay(for: date)
          let lower =
            calendar.date(byAdding: .day, value: -TripDiscovery.historyDays, to: start) ?? start
          let upper =
            calendar.date(byAdding: .day, value: TripDiscovery.historyDays + 1, to: start) ?? start
          affected.append(lower...upper)
        } else {
          affected.append(date...date)
        }
      }
    }

    let zoneChanged = timeZone != calendar.timeZone.identifier
    if zoneChanged || !affected.isEmpty {
      trips = TripDiscovery(calendar: calendar).discover(
        photos.values.compactMap(\.capture), previous: trips,
        affected: zoneChanged ? nil : Self.merge(affected))
    }
    timeZone = calendar.timeZone.identifier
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

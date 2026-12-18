import Foundation

enum MetadataFixture {
  static let origin = Date(timeIntervalSince1970: 1_577_880_000)
  static let photosPerDay = 14

  static func capture(_ index: Int) -> Capture {
    let day = index / photosPerDay
    let slot = index % photosPerDay
    let tripDay = day % 21 < 3
    let destination = day / 21
    let timestamp = origin.addingTimeInterval(Double(day * 86_400 + slot * 2100))
    let point: StoryPoint?
    if slot % 7 == 6 {
      point = nil
    } else if tripDay {
      point = StoryPoint(
        latitude: 34 + Double(destination % 25) * 0.1 + Double(slot / 4) * 0.005,
        longitude: 126 + Double(destination / 25) * 0.25)
    } else {
      point = StoryPoint(
        latitude: 37.55 + Double(slot % 3) * 0.018,
        longitude: 126.98 + Double(day % 7) * 0.006)
    }
    return Capture(id: "fixture-\(index)", timestamp: timestamp, point: point, revision: timestamp)
  }

  static func records(_ count: Int) -> [String: IndexedPhoto] {
    Dictionary(
      uniqueKeysWithValues: (0..<count).map {
        let capture = capture($0)
        return (capture.id, IndexedPhoto(modified: capture.revision, capture: capture))
      })
  }

  static func peakMiB() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return Double(usage.ru_maxrss) / 1_048_576
  }

  static func milliseconds(since start: ContinuousClock.Instant) -> Double {
    let parts = start.duration(to: .now).components
    return Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
  }
}

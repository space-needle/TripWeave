import Foundation

@main
struct MetadataBenchmark {
  static func main() throws {
    let arguments = CommandLine.arguments
    guard arguments.count == 4, let count = Int(arguments[1]), count > 0 else {
      print("Usage: metadata-benchmark COUNT cold|warm|delta SNAPSHOT_PATH")
      exit(2)
    }
    let scenario = arguments[2]
    let file = URL(fileURLWithPath: arguments[3])
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    var index: PhotoIndex
    let start: ContinuousClock.Instant
    switch scenario {
    case "cold":
      let records = MetadataFixture.records(count)
      index = PhotoIndex()
      start = .now
      index.update(with: records, removing: [], calendar: calendar)
      try JSONEncoder().encode(index).write(to: file, options: .atomic)
    case "warm":
      start = .now
      index = try JSONDecoder().decode(PhotoIndex.self, from: Data(contentsOf: file))
      index.update(with: [:], removing: [], calendar: calendar)
    case "delta":
      index = try JSONDecoder().decode(PhotoIndex.self, from: Data(contentsOf: file))
      let id = "fixture-0"
      guard let old = index.photos[id]?.capture else { exit(3) }
      let moved = Capture(
        id: id, timestamp: old.timestamp.addingTimeInterval(172_800), point: old.point,
        revision: Date())
      start = .now
      index.update(
        with: [id: IndexedPhoto(modified: moved.revision, capture: moved)], removing: [],
        calendar: calendar)
      _ = try JSONEncoder().encode(index)
    default:
      exit(2)
    }
    let milliseconds = MetadataFixture.milliseconds(since: start)
    let photoCount = index.trips.reduce(0) { $0 + $1.photoIDs.count }
    print(
      String(
        format: "%d,%@,%.1f,%.1f,%d,%d", count, scenario, milliseconds, MetadataFixture.peakMiB(),
        index.trips.count, photoCount))
  }
}

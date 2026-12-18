import Foundation

struct Capture: Equatable, Codable, Sendable {
  let id: String
  let timestamp: Date
  let point: StoryPoint?
  var revision: Date?
}

struct TripDiscovery {
  enum Confidence: String, Codable, Sendable { case recurringArea, insufficientHistory }

  private struct Cell: Hashable {
    let latitude: Int
    let longitude: Int

    private var centerLatitude: Double { (Double(latitude) + 0.5) * 0.02 }

    private static func longitudeStep(at latitude: Double) -> Double {
      0.02 / max(0.1, cos(latitude * .pi / 180))
    }

    var center: StoryPoint {
      StoryPoint(
        latitude: centerLatitude,
        longitude: min(180, (Double(longitude) + 0.5) * Self.longitudeStep(at: centerLatitude)))
    }

    init(_ point: StoryPoint) {
      latitude = Int(floor(point.latitude / 0.02))
      let longitudeStep = Self.longitudeStep(at: (Double(latitude) + 0.5) * 0.02)
      longitude = Int(floor(point.longitude / longitudeStep))
    }
  }

  private struct Area {
    let point: StoryPoint
    let dates: [Date]

    func repeats(around date: Date, calendar: Calendar) -> Bool {
      guard let start = calendar.date(byAdding: .day, value: -TripDiscovery.historyDays, to: date),
        let end = calendar.date(byAdding: .day, value: TripDiscovery.historyDays + 1, to: date)
      else { return false }
      let nearby = dates.filter { $0 >= start && $0 < end }
      guard nearby.count >= 8 else { return false }
      return Set(nearby.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start }).count
        >= 4
    }
  }

  let calendar: Calendar

  static let sessionGap: TimeInterval = 48 * 3600
  static let historyDays = 90

  func discover(
    _ captures: [Capture], previous: [Trip] = [], affected: [ClosedRange<Date>]? = nil
  ) -> [Trip] {
    let located = captures.filter { $0.point != nil }.sorted {
      $0.timestamp == $1.timestamp ? $0.id < $1.id : $0.timestamp < $1.timestamp
    }
    let groups = Dictionary(grouping: located) { $0.point.map(Cell.init) }
    let areas = groups.compactMap { cell, group -> Area? in
      guard let cell, group.count >= 8 else { return nil }
      let dates = Set(group.map { calendar.startOfDay(for: $0.timestamp) })
      return dates.count >= 8 ? Area(point: cell.center, dates: dates.sorted()) : nil
    }
    let old = previous.sorted { $0.start < $1.start }
    var oldIndex = 0
    var rangeIndex = 0
    var result: [Trip] = []
    var lower = 0
    while lower < located.count {
      if Task.isCancelled { return [] }
      var upper = lower + 1
      while upper < located.count,
        located[upper].timestamp.timeIntervalSince(located[upper - 1].timestamp) <= Self.sessionGap
      {
        upper += 1
      }
      let start = located[lower].timestamp
      let end = located[upper - 1].timestamp
      while oldIndex < old.count, old[oldIndex].start < start { oldIndex += 1 }
      let firstOld = oldIndex
      while oldIndex < old.count, old[oldIndex].start <= end { oldIndex += 1 }
      if let affected {
        while rangeIndex < affected.count, affected[rangeIndex].upperBound < start {
          rangeIndex += 1
        }
        if rangeIndex == affected.count || affected[rangeIndex].lowerBound > end {
          result.append(contentsOf: old[firstOld..<oldIndex])
          lower = upper
          continue
        }
      }
      result.append(contentsOf: discoverWindow(located[lower..<upper], areas: areas))
      lower = upper
    }
    return preserveIDs(result, previous: previous).sorted {
      $0.start == $1.start ? $0.id.uuidString < $1.id.uuidString : $0.start > $1.start
    }
  }

  private func preserveIDs(_ trips: [Trip], previous: [Trip]) -> [Trip] {
    let oldIDByPhoto = previous.reduce(into: [String: UUID]()) { ids, trip in
      for photo in trip.photoIDs { ids[photo] = trip.id }
    }
    var result = trips
    var claimed = Set(trips.map(\.id)).intersection(previous.map(\.id))
    let matches = trips.indices.flatMap { index in
      let votes = trips[index].photoIDs.compactMap { oldIDByPhoto[$0] }
      let counts = Dictionary(grouping: votes, by: { $0 }).mapValues(\.count)
      return counts.map { (index: index, id: $0.key, votes: $0.value) }
    }.sorted {
      if $0.votes != $1.votes { return $0.votes > $1.votes }
      if $0.index != $1.index { return $0.index < $1.index }
      return $0.id.uuidString < $1.id.uuidString
    }
    var assigned = Set(trips.indices.filter { claimed.contains(trips[$0].id) })
    for match in matches where !claimed.contains(match.id) && !assigned.contains(match.index) {
      result[match.index].id = match.id
      claimed.insert(match.id)
      assigned.insert(match.index)
    }
    return result
  }

  private func discoverWindow(_ located: ArraySlice<Capture>, areas: [Area]) -> [Trip] {
    var trips: [Trip] = []
    var session: [Capture] = []
    var confidence = Confidence.insufficientHistory
    var lastDate: Date?
    var recurring: [Area] = []

    func finish() {
      defer { session.removeAll(keepingCapacity: true) }
      guard let first = session.first, let last = session.last,
        session.count >= 3,
        last.timestamp.timeIntervalSince(first.timestamp) >= 3 * 3600
          || storyDay(first.timestamp) != storyDay(last.timestamp)
      else { return }
      trips.append(makeTrip(session, confidence: confidence))
    }

    for photo in located {
      if Task.isCancelled { return [] }
      guard let point = photo.point else { continue }
      let date = calendar.startOfDay(for: photo.timestamp)
      if date != lastDate {
        recurring = areas.filter { $0.repeats(around: date, calendar: calendar) }
        lastDate = date
      }

      let nearest = recurring.map { point.distance(to: $0.point) }.min()
      if let previous = session.last,
        photo.timestamp.timeIntervalSince(previous.timestamp) > Self.sessionGap
      {
        finish()
      }
      if let nearest, nearest <= 10_000 {
        finish()
      } else if (nearest ?? .infinity) >= 30_000 || !session.isEmpty {
        if session.isEmpty {
          confidence = nearest == nil ? .insufficientHistory : .recurringArea
        } else if nearest == nil {
          confidence = .insufficientHistory
        }
        session.append(photo)
      }
    }
    finish()
    return trips
  }

  private func makeTrip(_ captures: [Capture], confidence: Confidence) -> Trip {
    let first = captures[0].timestamp
    let dateFormatter = DateFormatter()
    dateFormatter.calendar = calendar
    dateFormatter.timeZone = calendar.timeZone
    dateFormatter.locale = Locale(identifier: "ko_KR")
    dateFormatter.dateFormat = "yyyy년 M월 d일"
    let title = "\(dateFormatter.string(from: storyDay(first))) 여행 후보"
    dateFormatter.dateFormat = "M월 d일"
    let clock = DateFormatter()
    clock.timeZone = calendar.timeZone
    clock.locale = Locale(identifier: "ko_KR")
    clock.dateFormat = "HH:mm"

    let grouped = Dictionary(grouping: captures) { storyDay($0.timestamp) }
    let days = grouped.keys.sorted().map { date in
      var stops: [StoryStop] = []
      var pending: [StoryPhoto] = []
      var anchor: StoryPoint?
      var previous: Date?
      let dayID = "day-\(Int(date.timeIntervalSinceReferenceDate))"

      func finishStop() {
        guard let anchor, !pending.isEmpty else { return }
        let number = stops.count + 1
        stops.append(
          StoryStop(
            id: "\(dayID)-stop-\(number)", name: "방문지 \(number)", point: anchor, photos: pending))
        pending = []
      }

      for photo in grouped[date, default: []] {
        guard let point = photo.point else { continue }
        if let current = anchor, let previous,
          current.distance(to: point) > 150 || photo.timestamp.timeIntervalSince(previous) > 3600
        {
          finishStop()
          anchor = nil
        }
        anchor = anchor ?? point
        previous = photo.timestamp
        pending.append(
          StoryPhoto(
            id: photo.id, caption: "촬영 사진 · \(clock.string(from: photo.timestamp))",
            time: clock.string(from: photo.timestamp), source: .photoLibrary,
            revision: photo.revision))
      }
      finishStop()
      return StoryDay(id: dayID, title: dateFormatter.string(from: date), stops: stops)
    }
    return Trip(
      id: UUID(), title: title, start: first, days: days,
      discovery: TripDiscoveryEvidence(confidence: confidence))
  }

  private func storyDay(_ timestamp: Date) -> Date {
    let day = calendar.startOfDay(for: timestamp)
    if calendar.component(.hour, from: timestamp) >= 4 { return day }
    return calendar.date(byAdding: .day, value: -1, to: day) ?? day
  }
}

struct TripDiscoveryEvidence: Equatable, Codable, Sendable {
  var source = "photo_metadata"
  var algorithmVersion = 2
  let confidence: TripDiscovery.Confidence
}

extension StoryPoint {
  fileprivate func distance(to other: StoryPoint) -> Double {
    let radians = Double.pi / 180
    let latitudeDelta = (other.latitude - latitude) * radians
    let longitudeDelta = (other.longitude - longitude) * radians
    let a =
      pow(sin(latitudeDelta / 2), 2)
      + cos(latitude * radians) * cos(other.latitude * radians) * pow(sin(longitudeDelta / 2), 2)
    return 12_742_000 * asin(sqrt(min(1, max(0, a))))
  }
}

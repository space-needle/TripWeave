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
    let observedWeeks: [Int]

    func repeats(in interval: Range<Date>) -> Bool {
      let lower = lowerBound(interval.lowerBound)
      let upper = lowerBound(interval.upperBound)
      return upper - lower >= 8 && observedWeeks[upper - 1] - observedWeeks[lower] >= 3
    }

    private func lowerBound(_ date: Date) -> Int {
      var low = 0
      var high = dates.count
      while low < high {
        let middle = (low + high) / 2
        if dates[middle] < date { low = middle + 1 } else { high = middle }
      }
      return low
    }
  }

  private struct StoryFormatters {
    let title: DateFormatter
    let day: DateFormatter
    let clock: DateFormatter

    init(calendar: Calendar) {
      func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter
      }
      title = formatter("yyyy년 M월 d일")
      day = formatter("M월 d일")
      clock = formatter("HH:mm")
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
    let areas = recurringAreas(from: located)
    let formatters = StoryFormatters(calendar: calendar)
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
      result.append(
        contentsOf: discoverWindow(located[lower..<upper], areas: areas, formatters: formatters))
      lower = upper
    }
    return preserveIDs(result, previous: previous).sorted {
      $0.start == $1.start ? $0.id.uuidString < $1.id.uuidString : $0.start > $1.start
    }
  }

  // The captures are sorted, so one calendar interval covers all captures on that day.
  private func recurringAreas(from captures: [Capture]) -> [Area] {
    var datesByCell: [Cell: [Date]] = [:]
    var day: DateInterval?
    for capture in captures {
      guard let point = capture.point else { continue }
      if day.map({ capture.timestamp >= $0.end }) ?? true {
        day = calendar.dateInterval(of: .day, for: capture.timestamp)
      }
      guard let date = day?.start else { continue }
      let cell = Cell(point)
      if datesByCell[cell]?.last != date { datesByCell[cell, default: []].append(date) }
    }

    var weekByDay: [Date: Date] = [:]
    return datesByCell.compactMap { cell, dates in
      guard dates.count >= 8 else { return nil }
      var previousWeek: Date?
      var observedWeek = 0
      let weeks = dates.map { date in
        let week = weekByDay[date] ?? calendar.dateInterval(of: .weekOfYear, for: date)?.start
        if let week { weekByDay[date] = week }
        if week != previousWeek {
          observedWeek += 1
          previousWeek = week
        }
        return observedWeek
      }
      return Area(point: cell.center, dates: dates, observedWeeks: weeks)
    }
  }

  private func preserveIDs(_ trips: [Trip], previous: [Trip]) -> [Trip] {
    guard !trips.isEmpty, !previous.isEmpty else { return trips }
    var result = trips
    var claimed = Set(trips.map(\.id)).intersection(previous.map(\.id))
    let oldIDByPhoto = previous.reduce(into: [String: UUID]()) { ids, trip in
      guard !claimed.contains(trip.id) else { return }
      for day in trip.days {
        for stop in day.stops {
          for photo in stop.photos { ids[photo.id] = trip.id }
        }
      }
    }
    let matches = trips.indices.flatMap { index -> [(index: Int, id: UUID, votes: Int)] in
      guard !claimed.contains(trips[index].id) else { return [] }
      var counts: [UUID: Int] = [:]
      for day in trips[index].days {
        for stop in day.stops {
          for photo in stop.photos {
            if let oldID = oldIDByPhoto[photo.id] { counts[oldID, default: 0] += 1 }
          }
        }
      }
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

  private func discoverWindow(
    _ located: ArraySlice<Capture>, areas: [Area], formatters: StoryFormatters
  ) -> [Trip] {
    var trips: [Trip] = []
    var session: [Capture] = []
    var confidence = Confidence.insufficientHistory
    var dayInterval: DateInterval?
    var recurring: [Area] = []

    func finish() {
      defer { session.removeAll(keepingCapacity: true) }
      guard let first = session.first, let last = session.last,
        session.count >= 3,
        last.timestamp.timeIntervalSince(first.timestamp) >= 3 * 3600
          || storyDay(first.timestamp) != storyDay(last.timestamp)
      else { return }
      trips.append(makeTrip(session, confidence: confidence, formatters: formatters))
    }

    for photo in located {
      if Task.isCancelled { return [] }
      guard let point = photo.point else { continue }
      if dayInterval.map({ photo.timestamp >= $0.end }) ?? true {
        dayInterval = calendar.dateInterval(of: .day, for: photo.timestamp)
        if let date = dayInterval?.start,
          let start = calendar.date(byAdding: .day, value: -Self.historyDays, to: date),
          let end = calendar.date(byAdding: .day, value: Self.historyDays + 1, to: date)
        {
          recurring = areas.filter { $0.repeats(in: start..<end) }
        } else {
          recurring = []
        }
      }

      var nearest = Double.infinity
      for area in recurring {
        nearest = min(nearest, point.distance(to: area.point))
        if nearest <= 10_000 { break }
      }
      if let previous = session.last,
        photo.timestamp.timeIntervalSince(previous.timestamp) > Self.sessionGap
      {
        finish()
      }
      if nearest <= 10_000 {
        finish()
      } else if nearest >= 30_000 || !session.isEmpty {
        if session.isEmpty {
          confidence = nearest.isInfinite ? .insufficientHistory : .recurringArea
        } else if nearest.isInfinite {
          confidence = .insufficientHistory
        }
        session.append(photo)
      }
    }
    finish()
    return trips
  }

  // Rebuild the story from original capture instants after resolving its existing stop anchors.
  // Discovery candidates and their IDs are still determined entirely from the local photo index.
  func localize(_ trip: Trip, photos: [String: IndexedPhoto], places: [StoryPoint: ResolvedPlace])
    -> Trip
  {
    var result = trip
    result.usesEstimatedTime = true
    let stops = trip.days.flatMap(\.stops)
    guard stops.contains(where: { places[$0.point] != nil }) else { return result }

    var placeByPhoto: [String: ResolvedPlace] = [:]
    var captures: [Capture] = []
    for stop in stops {
      for photo in stop.photos {
        guard let capture = photos[photo.id]?.capture else { return result }
        captures.append(capture)
        placeByPhoto[photo.id] = places[stop.point]
      }
    }
    let story = makeTrip(
      captures, confidence: trip.discovery?.confidence ?? .insufficientHistory,
      formatters: StoryFormatters(calendar: calendar), places: placeByPhoto)
    result.title = story.title
    result.days = story.days
    result.usesEstimatedTime = captures.contains { capture in
      placeByPhoto[capture.id]?.timeZoneID.flatMap(TimeZone.init(identifier:)) == nil
    }
    return result
  }

  private func makeTrip(
    _ captures: [Capture], confidence: Confidence, formatters: StoryFormatters,
    places: [String: ResolvedPlace] = [:]
  ) -> Trip {
    let first = captures[0].timestamp
    var localFormatters: [TimeZone: StoryFormatters] = [:]
    var civilCalendar = calendar
    civilCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let civilFormatters = places.isEmpty ? formatters : StoryFormatters(calendar: civilCalendar)

    func zone(for capture: Capture) -> TimeZone {
      places[capture.id]?.timeZoneID.flatMap(TimeZone.init(identifier:)) ?? calendar.timeZone
    }

    func day(for capture: Capture) -> Date {
      guard !places.isEmpty else { return storyDay(capture.timestamp) }
      var local = calendar
      local.timeZone = zone(for: capture)
      let start = storyDay(capture.timestamp, in: local)
      // A calendar date is shared by stops even when their local midnight instants differ.
      return civilCalendar.date(from: local.dateComponents([.year, .month, .day], from: start))!
    }

    var groups: [(date: Date, captures: [Capture])] = []
    for capture in captures {
      let date = day(for: capture)
      if groups.last?.date == date {
        groups[groups.count - 1].captures.append(capture)
      } else {
        groups.append((date, [capture]))
      }
    }
    let title = "\(civilFormatters.title.string(from: groups[0].date)) 여행 후보"
    var usedDayIDs = Set<String>()
    let days = groups.map { group in
      var stops: [StoryStop] = []
      var pending: [StoryPhoto] = []
      var anchor: StoryPoint?
      var name: String?
      var previous: Capture?
      let dateID = "day-\(Int(group.date.timeIntervalSinceReferenceDate))"
      // A date can recur after crossing a time zone or the International Date Line.
      let dayID = usedDayIDs.insert(dateID).inserted ? dateID : "\(dateID)-\(group.captures[0].id)"

      func finishStop() {
        guard let anchor, !pending.isEmpty else { return }
        let number = stops.count + 1
        stops.append(
          StoryStop(
            id: "\(dayID)-stop-\(number)", name: name ?? "방문지 \(number)", point: anchor,
            photos: pending, fallbackNumber: name == nil ? number : nil))
        pending = []
      }

      for photo in group.captures {
        guard let point = photo.point else { continue }
        let place = places[photo.id]
        if let current = anchor, let previous,
          current.distance(to: point) > 150
            || photo.timestamp.timeIntervalSince(previous.timestamp) > 3600
            || places[previous.id] != place
        {
          finishStop()
          anchor = nil
        }
        if anchor == nil {
          anchor = point
          name = place?.name
        }
        previous = photo
        let zone = zone(for: photo)
        let clock: DateFormatter
        if zone == calendar.timeZone {
          clock = formatters.clock
        } else if let cached = localFormatters[zone] {
          clock = cached.clock
        } else {
          var local = calendar
          local.timeZone = zone
          let localFormatter = StoryFormatters(calendar: local)
          localFormatters[zone] = localFormatter
          clock = localFormatter.clock
        }
        let time = clock.string(from: photo.timestamp)
        pending.append(
          StoryPhoto(
            id: photo.id, caption: "촬영 사진 · \(time)",
            time: time, source: .photoLibrary,
            revision: photo.revision))
      }
      finishStop()
      let nominalDate =
        places.isEmpty
        ? civilCalendar.date(
          from: calendar.dateComponents([.year, .month, .day], from: group.date))
        : group.date
      return StoryDay(
        id: dayID, title: civilFormatters.day.string(from: group.date), stops: stops,
        calendarDate: nominalDate)
    }
    return Trip(
      id: UUID(), title: title, start: first, days: days,
      discovery: TripDiscoveryEvidence(confidence: confidence))
  }

  private func storyDay(_ timestamp: Date, in local: Calendar? = nil) -> Date {
    let local = local ?? calendar
    let day = local.startOfDay(for: timestamp)
    if local.component(.hour, from: timestamp) >= 4 { return day }
    return local.date(byAdding: .day, value: -1, to: day) ?? day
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

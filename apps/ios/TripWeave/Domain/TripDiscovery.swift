import Foundation

struct Capture: Sendable {
  let id: String
  let timestamp: Date
  let point: StoryPoint?
}

struct TripDiscovery {
  enum Confidence: Equatable, Sendable { case recurringArea, insufficientHistory }

  private struct Cell: Hashable {
    let latitude: Int
    let longitude: Int

    init(_ point: StoryPoint) {
      latitude = Int(floor(point.latitude / 0.02))
      let longitudeStep = 0.02 / max(0.1, cos((Double(latitude) + 0.5) * 0.02 * .pi / 180))
      longitude = Int(floor(point.longitude / longitudeStep))
    }
  }

  private struct Area {
    let point: StoryPoint
    let dates: [Date]

    func repeats(around date: Date, calendar: Calendar) -> Bool {
      guard let start = calendar.date(byAdding: .day, value: -90, to: date),
        let end = calendar.date(byAdding: .day, value: 91, to: date)
      else { return false }
      let nearby = dates.filter { $0 >= start && $0 < end }
      guard nearby.count >= 8 else { return false }
      return Set(nearby.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start }).count
        >= 4
    }
  }

  let calendar: Calendar

  func discover(_ captures: [Capture]) -> [Trip] {
    let ordered = captures.sorted {
      $0.timestamp == $1.timestamp ? $0.id < $1.id : $0.timestamp < $1.timestamp
    }
    let located = ordered.filter { $0.point != nil }
    let groups = Dictionary(grouping: located) { $0.point.map(Cell.init) }
    let areas = groups.values.compactMap { group -> Area? in
      guard let point = group.first?.point else { return nil }
      let dates = Set(group.map { calendar.startOfDay(for: $0.timestamp) })
      return dates.count >= 8 ? Area(point: point, dates: dates.sorted()) : nil
    }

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
        photo.timestamp.timeIntervalSince(previous.timestamp) > 48 * 3600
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
    return trips.reversed()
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
    let days = grouped.keys.sorted().enumerated().map { index, date in
      var stops: [StoryStop] = []
      var pending: [StoryPhoto] = []
      var anchor: StoryPoint?
      var previous: Date?
      let dayID = "day-\(index + 1)"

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
            time: clock.string(from: photo.timestamp), source: .photoLibrary))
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

struct TripDiscoveryEvidence: Equatable, Sendable {
  let source = "photo_metadata"
  let algorithmVersion = 1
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

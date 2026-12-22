import Foundation

enum AppLanguage: String, CaseIterable {
  case korean = "ko"
  case english = "en"

  var locale: Locale { Locale(identifier: rawValue) }
  var name: String { self == .korean ? "한국어" : "English" }

  func string(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }

  func story(_ base: Trip) -> Trip {
    guard base.discovery != nil else { return base }
    var trip = base
    trip.title = title(for: base)
    let formatter = dateFormatter(template: "MMMd")
    trip.days = trip.days.map { day in
      var day = day
      if let value = day.calendarDate { day.title = formatter.string(from: value) }
      day.stops = day.stops.map { stop in
        var stop = stop
        if let number = stop.fallbackNumber { stop.name = string("방문지 \(number)") }
        stop.photos = stop.photos.map { photo in
          var photo = photo
          photo.caption = string("촬영 사진 · \(photo.time)")
          return photo
        }
        return stop
      }
      return day
    }
    return trip
  }

  func title(for trip: Trip) -> String {
    guard trip.discovery != nil, let first = trip.days.first?.calendarDate else {
      return trip.title
    }
    let formatted = dateFormatter(template: "yMMMd").string(from: first)
    return string("\(formatted) 여행 후보")
  }

  func dayTitle(_ day: StoryDay) -> String {
    day.calendarDate.map { dateFormatter(template: "MMMd").string(from: $0) } ?? day.title
  }

  private func dateFormatter(template: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.setLocalizedDateFormatFromTemplate(template)
    return formatter
  }
}

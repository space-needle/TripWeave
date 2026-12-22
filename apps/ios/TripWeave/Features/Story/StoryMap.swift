import MapKit
import SwiftUI

struct StoryMap: View {
  let trip: Trip
  let scene: StoryScene
  let highlightsOnly: Bool
  var cameraRequest = 0
  var onSelect: ((StoryScene) -> Void)?

  @State private var position: MapCameraPosition = .automatic

  private var days: [StoryDay] { trip.days }
  private var day: StoryDay? { days.first { $0.id == scene.dayID } }
  private var selectedStop: StoryStop? { day?.stops.first { $0.id == scene.stopID } }

  var body: some View {
    Map(position: $position, interactionModes: onSelect == nil ? [] : .all) {
      if let day {
        let coordinates = day.stops.map { $0.point.coordinate }
        if coordinates.count > 1 {
          MapPolyline(coordinates: coordinates)
            .stroke(.teal, style: StrokeStyle(lineWidth: 4, dash: [7, 4]))
        }
        ForEach(Array(day.stops.enumerated()), id: \.element.id) { index, stop in
          Annotation(stop.name, coordinate: stop.point.coordinate) {
            pin(
              "\(index + 1)", label: stop.name, active: scene.stopID == stop.id,
              photo: trip.markerPhoto(in: stop.photos, highlightsOnly: highlightsOnly),
              destination: .stop(day: day.id, stop: stop.id), id: "stop-marker-\(stop.id)")
          }
        }
      } else {
        ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
          if let first = day.stops.first {
            Annotation(day.title, coordinate: first.point.coordinate) {
              pin(
                "\(index + 1)", label: day.title,
                photo: trip.markerPhoto(
                  in: day.stops.flatMap(\.photos), highlightsOnly: highlightsOnly),
                destination: .day(day.id), id: "day-marker-\(day.id)")
            }
          }
        }
      }
    }
    .mapStyle(.standard(pointsOfInterest: .excludingAll))
    .onChange(of: scene, initial: true) { _, _ in
      if !position.positionedByUser || onSelect == nil { frameStory() }
    }
    .onChange(of: cameraRequest) { frameStory() }
    .overlay(alignment: .topTrailing) {
      if onSelect != nil, position.positionedByUser {
        Button("따라가기", systemImage: "location", action: frameStory)
          .buttonStyle(.borderedProminent)
          .tint(.teal)
          .padding(12)
      }
    }
  }

  @ViewBuilder
  private func pin(
    _ number: String, label: String, active: Bool = false, photo: StoryPhoto?,
    destination: StoryScene, id: String
  ) -> some View {
    let color = active ? Color.indigo : Color.teal
    let thumbnail = ZStack {
      color
      if let photo {
        StoryPhotoImage(photo: photo, size: 168, showsPlaceholder: false)
          .id(photo.id)
      }
    }
    .frame(width: 52, height: 52)
    .clipShape(.circle)
    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
    .padding(2)
    .background(color, in: .circle)
    .shadow(color: .black.opacity(0.28), radius: 3, y: 2)
    .overlay(alignment: .bottomTrailing) {
      Text(number)
        .font(.caption2.bold().monospacedDigit())
        .foregroundStyle(.white)
        .padding(4)
        .background(color, in: .circle)
        .overlay(Circle().strokeBorder(.white, lineWidth: 1))
    }
    .accessibilityHidden(true)

    if let onSelect {
      Button {
        onSelect(destination)
      } label: {
        thumbnail
      }
      .buttonStyle(.plain)
      .accessibilityLabel(label)
      .accessibilityIdentifier(id)
      .accessibilityAddTraits(active ? .isSelected : [])
    } else {
      thumbnail.accessibilityHidden(false).accessibilityLabel(label)
    }
  }

  private func frameStory() {
    let points =
      selectedStop.map { [$0.point] }
      ?? (day?.stops.map(\.point) ?? days.compactMap { $0.stops.first?.point })
    let bounds = points.reduce(MKMapRect.null) { rect, point in
      let location = MKMapPoint(point.coordinate)
      return rect.union(MKMapRect(x: location.x, y: location.y, width: 1, height: 1))
    }
    guard !bounds.isNull else { return }
    position = .rect(
      bounds.insetBy(dx: -max(7_000, bounds.width * 0.25), dy: -max(7_000, bounds.height * 0.25)))
  }
}

extension StoryPoint {
  fileprivate var coordinate: CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
  }
}

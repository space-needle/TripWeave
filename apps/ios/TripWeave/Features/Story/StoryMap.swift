import MapKit
import SwiftUI

struct StoryMap: View {
  let days: [StoryDay]
  let scene: StoryScene
  var cameraRequest = 0
  var onSelect: ((StoryScene) -> Void)?

  @State private var position: MapCameraPosition = .automatic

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
              destination: .stop(day: day.id, stop: stop.id))
          }
        }
      } else {
        ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
          if let first = day.stops.first {
            Annotation(day.title, coordinate: first.point.coordinate) {
              pin("D\(index + 1)", label: day.title, destination: .day(day.id))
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
  private func pin(_ text: String, label: String, active: Bool = false, destination: StoryScene)
    -> some View
  {
    let badge = Text(text)
      .font(.caption.bold())
      .foregroundStyle(.white)
      .frame(minWidth: 44, minHeight: 44)
      .background(active ? Color.indigo : Color.teal, in: .circle)
      .overlay(Circle().strokeBorder(.white, lineWidth: 2))
    if let onSelect {
      Button {
        onSelect(destination)
      } label: {
        badge
      }
      .buttonStyle(.plain)
      .accessibilityLabel(label)
    } else {
      badge.accessibilityLabel(label)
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
      bounds.insetBy(dx: -max(7_000, bounds.width * 0.2), dy: -max(7_000, bounds.height * 0.2)))
  }
}

extension StoryPoint {
  fileprivate var coordinate: CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
  }
}

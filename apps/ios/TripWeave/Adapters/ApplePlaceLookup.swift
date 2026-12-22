import CoreLocation
import Foundation

struct ApplePlaceLookup: PlaceLookup {
  // CLPlacemark supplies the time zone and supports the app's iOS 18 deployment target.
  @available(
    iOS, deprecated: 26.0, message: "Use a replacement when it supplies the place time zone."
  )
  @MainActor
  func resolve(_ point: StoryPoint) async throws -> ResolvedPlace? {
    let request = Request()
    return try await withTaskCancellationHandler {
      try Task.checkCancellation()
      return try await request.resolve(point)
    } onCancel: {
      Task { @MainActor in request.cancel() }
    }
  }

  @available(iOS, deprecated: 26.0)
  @MainActor
  private final class Request {
    private let geocoder = CLGeocoder()

    func cancel() { geocoder.cancelGeocode() }

    func resolve(_ point: StoryPoint) async throws -> ResolvedPlace? {
      let location = CLLocation(latitude: point.latitude, longitude: point.longitude)
      return try await withCheckedThrowingContinuation { continuation in
        geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "ko_KR")) {
          placemarks, error in
          if let place = placemarks?.first.flatMap(Self.resolvedPlace) {
            continuation.resume(returning: place)
          } else if let error, (error as? CLError)?.code != .geocodeFoundNoResult {
            continuation.resume(throwing: error)
          } else {
            continuation.resume(returning: nil)
          }
        }
      }
    }

    nonisolated private static func resolvedPlace(_ place: CLPlacemark) -> ResolvedPlace? {
      // Prefer a landmark, then a neighborhood or municipality over a street address.
      let name = [place.areasOfInterest?.first, place.subLocality, place.locality, place.name]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .first { !$0.isEmpty }
      let timeZoneID = place.timeZone?.identifier
      guard name != nil || timeZoneID != nil else { return nil }
      return ResolvedPlace(name: name, timeZoneID: timeZoneID)
    }
  }
}

import Photos
import UIKit

struct PhotoLibrary {
  enum Access: Equatable {
    case undecided, full, limited, denied, restricted
    var canRead: Bool { self == .full || self == .limited }
  }

  static var access: Access {
    switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
    case .notDetermined: .undecided
    case .authorized: .full
    case .limited: .limited
    case .denied: .denied
    case .restricted: .restricted
    @unknown default: .restricted
    }
  }

  static func requestAccess() async {
    _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
  }

  static func discoverTrips() async -> [Trip] {
    let work = Task.detached(priority: .userInitiated) {
      guard access.canRead else { return [Trip]() }
      let options = PHFetchOptions()
      options.includeHiddenAssets = false
      let results = PHAsset.fetchAssets(with: .image, options: options)
      var captures: [Capture] = []
      for index in 0..<results.count {
        if Task.isCancelled { return [Trip]() }
        let asset = results.object(at: index)
        guard !asset.mediaSubtypes.contains(.photoScreenshot), let timestamp = asset.creationDate
        else {
          continue
        }
        let point = asset.location.flatMap { location -> StoryPoint? in
          let coordinate = location.coordinate
          guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
          return StoryPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
        captures.append(Capture(id: asset.localIdentifier, timestamp: timestamp, point: point))
      }
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = .current
      return TripDiscovery(calendar: calendar).discover(captures)
    }
    return await withTaskCancellationHandler {
      await work.value
    } onCancel: {
      work.cancel()
    }
  }

  static func images(for id: String, size: CGFloat) -> AsyncStream<UIImage?> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { stream in
      guard access.canRead,
        let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
      else {
        stream.finish()
        return
      }
      let options = PHImageRequestOptions()
      options.isNetworkAccessAllowed = false
      options.deliveryMode = .opportunistic
      let request = PHImageManager.default().requestImage(
        for: asset, targetSize: CGSize(width: size, height: size), contentMode: .aspectFit,
        options: options
      ) { image, info in
        stream.yield(image)
        if info?[PHImageResultIsDegradedKey] as? Bool != true { stream.finish() }
      }
      stream.onTermination = { _ in PHImageManager.default().cancelImageRequest(request) }
    }
  }
}

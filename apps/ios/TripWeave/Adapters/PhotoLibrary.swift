import Photos
import Synchronization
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

  static func changes() -> AsyncStream<Void> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { stream in
      let observer = Observer(stream: stream)
      PHPhotoLibrary.shared().register(observer)
      stream.onTermination = { _ in PHPhotoLibrary.shared().unregisterChangeObserver(observer) }
    }
  }

  private final class Observer: NSObject, PHPhotoLibraryChangeObserver, Sendable {
    let stream: AsyncStream<Void>.Continuation
    // PhotoKit observes live fetch results. Retain this one without reading its assets.
    let assets = Mutex(PHAsset.fetchAssets(with: .image, options: nil))

    init(stream: AsyncStream<Void>.Continuation) { self.stream = stream }

    func photoLibraryDidChange(_ change: PHChange) {
      assets.withLock { current in
        if let details = change.changeDetails(for: current) {
          current = details.fetchResultAfterChanges
        }
      }
      stream.yield(())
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

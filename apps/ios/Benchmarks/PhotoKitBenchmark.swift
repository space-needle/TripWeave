import Photos
import SwiftUI

@main
struct PhotoKitBenchmark: App {
  var body: some Scene {
    WindowGroup {
      Text("TripWeave benchmark")
        .task {
          await Task.detached { await Self.run() }.value
        }
    }
  }

  nonisolated private static func run() async {
    do {
      let arguments = CommandLine.arguments
      guard arguments.count == 4, let target = Int(arguments[2]), target > 0 else {
        throw BenchmarkError.invalidArguments
      }
      let mode = arguments[1]
      if mode == "authorize" {
        await PhotoLibrary.requestAccess()
        return
      }
      guard PhotoLibrary.access == .full else { throw BenchmarkError.fullAccessRequired }
      if mode == "seed" {
        try await seed(target: target)
      } else if mode == "cold" || mode == "warm" {
        let folder = URL.applicationSupportDirectory.appending(
          path: "perf-\(arguments[3])-\(target)")
        let store = PhotoIndexStore(directory: folder)
        if mode == "cold" { try store.purge() }
        let start = ContinuousClock.now
        let result = try await PhotoLibraryIndex(store: store).refresh(reconcile: false)
        let elapsed = MetadataFixture.milliseconds(since: start)
        let peak = MetadataFixture.peakMiB()
        guard let snapshot = try store.load(), snapshot.photos.count == target else {
          throw BenchmarkError.unexpectedPhotoCount
        }
        print(
          String(
            format: "TRIPWEAVE,%d,%@,%.1f,%.1f,%d", target, mode, elapsed, peak, result.trips.count)
        )
      } else {
        throw BenchmarkError.invalidArguments
      }
      fflush(nil)
      exit(0)
    } catch {
      print("TRIPWEAVE benchmark failed: \(error)")
      fflush(nil)
      exit(1)
    }
  }

  nonisolated private static func seed(target: Int) async throws {
    let current = PHAsset.fetchAssets(with: .image, options: nil).count
    guard current <= target else { throw BenchmarkError.unexpectedPhotoCount }
    let jpeg = try await MainActor.run {
      let renderer = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16))
      let image = renderer.image { context in
        UIColor.systemTeal.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
      }
      guard let jpeg = image.jpegData(compressionQuality: 0.5) else {
        throw BenchmarkError.invalidImage
      }
      return jpeg
    }
    for lower in stride(from: current, to: target, by: 500) {
      let captures = (lower..<min(target, lower + 500)).map(MetadataFixture.capture)
      try await PHPhotoLibrary.shared().performChanges { @Sendable in
        for capture in captures {
          let asset = PHAssetCreationRequest.forAsset()
          asset.creationDate = capture.timestamp
          if let point = capture.point {
            asset.location = CLLocation(latitude: point.latitude, longitude: point.longitude)
          }
          asset.addResource(with: .photo, data: jpeg, options: nil)
        }
      }
      if (lower - current).isMultiple(of: 5000) {
        print("TRIPWEAVE seeded \(lower + captures.count)/\(target)")
        fflush(nil)
      }
    }
    print("TRIPWEAVE seeded \(target)/\(target)")
  }

  private enum BenchmarkError: Error {
    case invalidArguments, fullAccessRequired, invalidImage, unexpectedPhotoCount
  }
}

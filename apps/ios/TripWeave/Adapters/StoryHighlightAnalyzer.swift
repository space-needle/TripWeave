import Photos
import UIKit
import Vision

enum StoryHighlightAnalyzer {
  static func analyze(_ trip: Trip) async -> StoryHighlights? {
    let job = Task.detached(priority: .utility) {
      await measurements(for: trip)
    }
    return await withTaskCancellationHandler {
      await job.value
    } onCancel: {
      job.cancel()
    }
  }

  private static func measurements(for trip: Trip) async -> StoryHighlights? {
    let access = PhotoLibrary.access
    guard access.canRead else { return nil }
    let assets = PHAsset.fetchAssets(withLocalIdentifiers: Array(trip.photoIDs), options: nil)
    var favorites = Set<String>()
    for index in 0..<assets.count {
      let asset = assets.object(at: index)
      if asset.isFavorite { favorites.insert(asset.localIdentifier) }
    }

    var measurements: [String: HighlightMeasurement] = [:]
    for day in trip.days {
      for stop in day.stops {
        var previous: (visual: Visual, minute: Int)?
        for photo in stop.photos {
          guard !Task.isCancelled, PhotoLibrary.access == access else { return nil }
          var image: UIImage?
          for await preview in PhotoLibrary.images(for: photo.id, size: 256) {
            if let preview { image = preview }
          }
          guard !Task.isCancelled else { return nil }
          let visual = image.flatMap { analyze($0) }
          let minute = minuteOfDay(photo.time)
          let duplicate: Bool
          if let previous, let visual, let minute {
            // A stop can span midnight. Compare only neighboring captures in the same moment.
            let gap = abs(minute - previous.minute)
            duplicate = min(gap, 1440 - gap) <= 15 && visual.isSimilar(to: previous.visual)
          } else {
            duplicate = false
          }
          if let visual, let minute {
            previous = (visual, minute)
          } else {
            previous = nil
          }
          measurements[photo.id] = HighlightMeasurement(
            quality: (visual?.quality ?? 0) + (favorites.contains(photo.id) ? 0.35 : 0),
            matchesPrevious: duplicate,
            visuallyAnalyzed: visual != nil)
        }
      }
    }
    guard !Task.isCancelled, PhotoLibrary.access == access else { return nil }
    return .select(from: trip, measurements: measurements)
  }

  private static func minuteOfDay(_ time: String) -> Int? {
    let pieces = time.split(separator: ":").compactMap { Int($0) }
    guard pieces.count == 2, (0..<24).contains(pieces[0]), (0..<60).contains(pieces[1]) else {
      return nil
    }
    return pieces[0] * 60 + pieces[1]
  }

  private struct Visual {
    let feature: VNFeaturePrintObservation?
    let luminance: [UInt8]
    let quality: Float

    func isSimilar(to previous: Self) -> Bool {
      if let feature, let earlier = previous.feature {
        var distance: Float = .infinity
        try? feature.computeDistance(&distance, to: earlier)
        if distance < 0.45 { return true }
      }
      guard luminance.count == previous.luminance.count, !luminance.isEmpty else { return false }
      let error = zip(luminance, previous.luminance).reduce(0) {
        $0 + abs(Int($1.0) - Int($1.1))
      }
      return Float(error) / Float(luminance.count * 255) < 0.035
    }
  }

  private static func analyze(_ image: UIImage) -> Visual? {
    guard let cgImage = image.cgImage else { return nil }
    let request = VNGenerateImageFeaturePrintRequest()
    request.revision = VNGenerateImageFeaturePrintRequestRevision2
    let aesthetics = VNCalculateImageAestheticsScoresRequest()
    let handler = VNImageRequestHandler(
      cgImage: cgImage, orientation: orientation(image.imageOrientation), options: [:])
    try? handler.perform([request])
    try? handler.perform([aesthetics])
    let value = aesthetics.results?.first
    let aestheticsScore: Float =
      value.map { ($0.overallScore + 1) / 2 - ($0.isUtility ? 0.2 : 0) } ?? 0.5
    let luminance = luminanceSample(cgImage)
    guard request.results?.first != nil || !luminance.isEmpty else { return nil }
    let clipped = luminance.filter { $0 <= 5 || $0 >= 250 }.count
    let detail = zip(luminance, luminance.dropFirst()).reduce(0) {
      $0 + abs(Int($1.0) - Int($1.1))
    }
    let count = Float(max(1, luminance.count))
    // Favor usable exposure and detail without making either an exclusion rule.
    let quality =
      aestheticsScore - Float(clipped) / count * 0.15
      + min(1, Float(detail) / count / 28) * 0.12
    return Visual(feature: request.results?.first, luminance: luminance, quality: quality)
  }

  private static func luminanceSample(_ image: CGImage) -> [UInt8] {
    let side = 16
    var pixels = [UInt8](repeating: 0, count: side * side)
    let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
      guard
        let context = CGContext(
          data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
          bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
          bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      context.interpolationQuality = .medium
      context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
      return true
    }
    return rendered ? pixels : []
  }

  private static func orientation(_ value: UIImage.Orientation) -> CGImagePropertyOrientation {
    switch value {
    case .up: .up
    case .down: .down
    case .left: .left
    case .right: .right
    case .upMirrored: .upMirrored
    case .downMirrored: .downMirrored
    case .leftMirrored: .leftMirrored
    case .rightMirrored: .rightMirrored
    @unknown default: .up
    }
  }
}

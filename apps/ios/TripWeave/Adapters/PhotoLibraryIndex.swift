import Foundation
import Photos

actor PhotoLibraryIndex {
  struct Result: Sendable {
    let trips: [Trip]
    let visiblePhotoIDs: Set<String>
  }

  private let store: PhotoIndexStore
  private var index: PhotoIndex?

  init(store: PhotoIndexStore) { self.store = store }

  func refresh(reconcile: Bool) throws -> Result {
    try Task.checkCancellation()
    let access = PhotoLibrary.access
    guard access.canRead else {
      index = nil
      try store.purge()
      return Result(trips: [], visiblePhotoIDs: [])
    }

    let cached = try index ?? store.load()
    var next = cached ?? PhotoIndex()
    let library = PHPhotoLibrary.shared()
    let limited = access == .limited
    let delta: Changes
    if !reconcile, !limited, !next.limited,
      let data = next.cursor,
      let token = try? NSKeyedUnarchiver.unarchivedObject(
        ofClass: PHPersistentChangeToken.self, from: data),
      let changes = try? changes(since: token, library: library)
    {
      delta = changes
    } else {
      // A token sampled before enumeration leaves subsequent edits available for replay.
      let baseline = library.currentChangeToken
      let resume = try cached == nil ? store.loadDraft() : next.photos
      let fresh = try reconcileVisiblePhotos(from: resume) { records in
        guard cached == nil else { return }
        try Task.checkCancellation()
        guard access == PhotoLibrary.access else { throw CancellationError() }
        try store.saveDraft(records)
      }
      var deltaFromScan = Changes(
        replacements: fresh, removed: Set(next.photos.keys).subtracting(fresh.keys), token: baseline
      )
      if !limited, let late = try? changes(since: baseline, library: library) {
        for id in late.removed { deltaFromScan.replacements[id] = nil }
        deltaFromScan.removed.formUnion(late.removed)
        deltaFromScan.replacements.merge(
          late.replacements, uniquingKeysWith: { _, updated in updated })
        deltaFromScan.token = late.token ?? baseline
      }
      delta = deltaFromScan
    }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let contentChanged =
      delta.removed.contains { next.photos[$0] != nil }
      || delta.replacements.contains { next.photos[$0.key] != $0.value }
      || next.timeZone != calendar.timeZone.identifier
    next.update(with: delta.replacements, removing: delta.removed, calendar: calendar)
    if let token = delta.token, !limited {
      next.cursor = try NSKeyedArchiver.archivedData(
        withRootObject: token, requiringSecureCoding: true)
    } else if limited {
      next.cursor = nil
    }
    next.limited = limited

    try Task.checkCancellation()
    guard access == PhotoLibrary.access else { throw CancellationError() }
    if cached == nil || contentChanged || cached?.cursor != next.cursor
      || cached?.limited != limited
    {
      try store.save(next)
    }
    if cached == nil || reconcile || limited != cached?.limited { try store.clearDraft() }
    index = next
    return Result(trips: next.trips, visiblePhotoIDs: Set(next.photos.keys))
  }

  private struct Changes {
    var replacements: [String: IndexedPhoto]
    var removed: Set<String>
    var token: PHPersistentChangeToken?
  }

  private func changes(since token: PHPersistentChangeToken, library: PHPhotoLibrary) throws
    -> Changes
  {
    var identifiers = Set<String>()
    var latest: PHPersistentChangeToken?
    for change in try library.fetchPersistentChanges(since: token) {
      try Task.checkCancellation()
      let detail = try change.changeDetails(for: .asset)
      identifiers.formUnion(detail.insertedLocalIdentifiers)
      identifiers.formUnion(detail.updatedLocalIdentifiers)
      identifiers.formUnion(detail.deletedLocalIdentifiers)
      latest = change.changeToken
    }
    guard !identifiers.isEmpty else {
      return Changes(replacements: [:], removed: [], token: latest)
    }
    let results = PHAsset.fetchAssets(withLocalIdentifiers: Array(identifiers), options: nil)
    var records: [String: IndexedPhoto] = [:]
    for i in 0..<results.count {
      try Task.checkCancellation()
      let asset = results.object(at: i)
      guard asset.mediaType == .image, !asset.isHidden else { continue }
      records[asset.localIdentifier] = record(asset)
    }
    return Changes(
      replacements: records, removed: identifiers.subtracting(records.keys), token: latest)
  }

  private func reconcileVisiblePhotos(
    from previous: [String: IndexedPhoto], checkpoint: ([String: IndexedPhoto]) throws -> Void
  ) throws -> [String:
    IndexedPhoto]
  {
    let options = PHFetchOptions()
    options.includeHiddenAssets = false
    let results = PHAsset.fetchAssets(with: .image, options: options)
    var records: [String: IndexedPhoto] = [:]
    for i in 0..<results.count {
      try Task.checkCancellation()
      let asset = results.object(at: i)
      let id = asset.localIdentifier
      if let cached = previous[id], let modified = asset.modificationDate,
        cached.modified == modified
      {
        records[id] = cached
      } else {
        records[id] = record(asset)
      }
      if (i + 1).isMultiple(of: 4096) { try checkpoint(records) }
    }
    return records
  }

  private func record(_ asset: PHAsset) -> IndexedPhoto {
    let modified = asset.modificationDate
    guard !asset.mediaSubtypes.contains(.photoScreenshot), let timestamp = asset.creationDate else {
      return IndexedPhoto(modified: modified, capture: nil)
    }
    let point = asset.location.flatMap { location -> StoryPoint? in
      let coordinate = location.coordinate
      guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
      return StoryPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
    return IndexedPhoto(
      modified: modified,
      capture: Capture(
        id: asset.localIdentifier, timestamp: timestamp, point: point, revision: modified))
  }
}

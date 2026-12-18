import Foundation
import Testing

@testable import TripWeave

@Test func batchCheckpointsResumeAndDoNotReplaceThePublishedSnapshot() throws {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let store = PhotoIndexStore(directory: folder)
  let old = IndexedPhoto(modified: Date(timeIntervalSince1970: 100), capture: nil)
  let new = IndexedPhoto(modified: Date(timeIntervalSince1970: 200), capture: nil)

  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let legacy = try JSONEncoder().encode(["legacy": old, "shared": old])
  try legacy.write(to: folder.appending(path: "initial-scan-v1.json"))
  try store.saveDraftBatch(["first": old, "shared": new], at: 0)
  try store.saveDraftBatch(["second": old], at: 4096)

  let restarted = PhotoIndexStore(directory: folder)
  #expect(try restarted.load() == nil)
  #expect(try restarted.loadDraft() == ["legacy": old, "first": old, "shared": new, "second": old])

  try restarted.save(PhotoIndex(cursor: Data([7]), photos: ["published": new]))
  try restarted.clearDraft()
  #expect(try restarted.loadDraft().isEmpty)
  #expect(try restarted.load()?.photos == ["published": new])
  #expect(try restarted.load()?.cursor == Data([7]))
}

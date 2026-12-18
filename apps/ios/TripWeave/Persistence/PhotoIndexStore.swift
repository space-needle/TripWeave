import Foundation

struct PhotoIndexStore: Sendable {
  let directory: URL

  static var standard: Self {
    var folder = "PhotoIndex"
    #if DEBUG
      if let value = ProcessInfo.processInfo.environment["TRIPWEAVE_UI_TEST_RUN"],
        let run = UUID(uuidString: value)
      {
        folder = "TestPhotoIndex-\(run.uuidString)"
      }
    #endif
    return Self(
      directory: URL.applicationSupportDirectory.appending(
        path: folder, directoryHint: .isDirectory))
  }

  private var file: URL { directory.appending(path: "snapshot-v1.json") }

  private var legacyDraft: URL { directory.appending(path: "initial-scan-v1.json") }
  private var batches: URL {
    directory.appending(path: "initial-scan-v2", directoryHint: .isDirectory)
  }

  private var storyEdits: URL { directory.appending(path: "story-edits-v1.json") }

  func loadStoryEdits() throws -> [UUID: StoryEdit] {
    do {
      return try JSONDecoder().decode([UUID: StoryEdit].self, from: Data(contentsOf: storyEdits))
    } catch CocoaError.fileReadNoSuchFile {
      return [:]
    }
  }

  func saveStoryEdits(_ edits: [UUID: StoryEdit]) throws { try write(edits, to: storyEdits) }

  func load() throws -> PhotoIndex? { try read(PhotoIndex.self, at: file) }

  func loadDraft() throws -> [String: IndexedPhoto] {
    var records = try read([String: IndexedPhoto].self, at: legacyDraft) ?? [:]
    let files: [URL]
    do {
      files = try FileManager.default.contentsOfDirectory(
        at: batches, includingPropertiesForKeys: nil)
    } catch CocoaError.fileReadNoSuchFile {
      return records
    }
    for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
    where file.pathExtension == "json" {
      try Task.checkCancellation()
      if let batch = try read([String: IndexedPhoto].self, at: file) {
        records.merge(batch, uniquingKeysWith: { _, newer in newer })
      }
    }
    return records
  }

  func saveDraftBatch(_ records: [String: IndexedPhoto], at offset: Int) throws {
    let filename = String(format: "%012d.json", offset)
    try write(records, to: batches.appending(path: filename))
  }

  func save(_ index: PhotoIndex) throws { try write(index, to: file) }

  func clearDraft() throws {
    try remove(batches)
    try remove(legacyDraft)
  }

  func purge() throws {
    try clearDraft()
    try remove(file)
  }

  private func read<Value: Decodable>(_ type: Value.Type, at url: URL) throws -> Value? {
    do {
      let data = try Data(contentsOf: url)
      return try? JSONDecoder().decode(type, from: data)
    } catch CocoaError.fileReadNoSuchFile {
      return nil
    }
  }

  private func write(_ value: some Encodable, to url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
    var folder = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try folder.setResourceValues(values)
    let data = try JSONEncoder().encode(value)
    try data.write(
      to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }

  private func remove(_ url: URL) throws {
    do {
      try FileManager.default.removeItem(at: url)
    } catch CocoaError.fileNoSuchFile {
      return
    }
  }
}

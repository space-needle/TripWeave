import Foundation

struct PhotoIndexStore: Sendable {
  let directory: URL

  static var standard: Self {
    Self(
      directory: URL.applicationSupportDirectory.appending(
        path: "PhotoIndex", directoryHint: .isDirectory))
  }

  private var file: URL { directory.appending(path: "snapshot-v1.json") }

  private var draft: URL { directory.appending(path: "initial-scan-v1.json") }

  func load() throws -> PhotoIndex? { try read(PhotoIndex.self, at: file) }

  func loadDraft() throws -> [String: IndexedPhoto] {
    try read([String: IndexedPhoto].self, at: draft) ?? [:]
  }

  func saveDraft(_ records: [String: IndexedPhoto]) throws { try write(records, to: draft) }
  func save(_ index: PhotoIndex) throws { try write(index, to: file) }
  func clearDraft() throws { try remove(draft) }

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
      at: directory, withIntermediateDirectories: true,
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

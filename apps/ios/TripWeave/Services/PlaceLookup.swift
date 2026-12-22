import Foundation

protocol PlaceLookup: Sendable {
  func resolve(_ point: StoryPoint) async throws -> ResolvedPlace?
}

import Foundation

struct Trip: Identifiable, Equatable, Codable, Sendable {
  var id: UUID
  var title: String
  let start: Date
  var days: [StoryDay] = []
  var discovery: TripDiscoveryEvidence?
  var usesEstimatedTime: Bool?
  var summary: String?
  var coverPhotoID: String?
}

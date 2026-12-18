import Foundation

struct Trip: Identifiable, Equatable, Codable, Sendable {
  var id: UUID
  let title: String
  let start: Date
  var days: [StoryDay] = []
  var discovery: TripDiscoveryEvidence?
}

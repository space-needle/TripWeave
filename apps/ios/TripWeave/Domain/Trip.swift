import Foundation

struct Trip: Identifiable, Equatable, Sendable {
  let id: UUID
  let title: String
  let start: Date
  var days: [StoryDay] = []
  var discovery: TripDiscoveryEvidence?
}

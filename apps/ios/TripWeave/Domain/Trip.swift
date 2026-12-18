import Foundation

struct Trip: Identifiable, Equatable {
  let id: UUID
  let title: String
  let start: Date
  var days: [StoryDay] = []
}

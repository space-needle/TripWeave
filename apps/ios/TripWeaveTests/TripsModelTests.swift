import Foundation
import Testing

@testable import TripWeave

private struct FixtureStore: TripStore {
  let items: [Trip]
  func trips() -> [Trip] { items }
}

@Test func emptyLibrary() {
  #expect(TripsModel(store: EmptyTripStore()).trips.isEmpty)
}

@Test func newestTripFirst() {
  let older = Trip(id: UUID(), title: "제주", start: .distantPast)
  let newer = Trip(id: UUID(), title: "부산", start: .now)
  let model = TripsModel(store: FixtureStore(items: [older, newer]))
  #expect(model.trips == [newer, older])
}

struct EmptyTripStore: TripStore {
  func trips() -> [Trip] { [] }
}

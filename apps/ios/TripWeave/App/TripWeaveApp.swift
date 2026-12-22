import SwiftUI

@main
struct TripWeaveApp: App {
  var body: some Scene {
    WindowGroup {
      TripsView(model: TripsModel(store: SampleTripStore()), placeLookup: ApplePlaceLookup())
    }
  }
}

import SwiftUI

@main
struct TripWeaveApp: App {
  @AppStorage("appLanguage") private var language = AppLanguage.korean

  var body: some Scene {
    WindowGroup {
      TripsView(
        model: TripsModel(store: SampleTripStore(language: language)),
        placeLookup: ApplePlaceLookup(),
        language: $language
      )
      .environment(\.locale, language.locale)
    }
  }
}

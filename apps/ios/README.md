# TripWeave for iPhone

Swift 6 · SwiftUI · iPhone · iOS 18.0+

Open `TripWeave.xcodeproj`, select the shared TripWeave scheme and an iPhone simulator, then use Run or Test. The project uses Xcode 16 project format and has no external package dependencies. No backend, credentials or signing team are needed for simulator runs.

The initial screen reads from EmptyTripStore. It requests no photo access and makes no network requests. [The v1 design](../../docs/ios/TripWeave-iPhone-v1.html) describes planned features. The first milestone is map and slideshow playback with synthetic trips.

## Checks

Run from apps/ios. Substitute an installed device and runtime from the first command if needed.

```sh
xcrun simctl list devices available
xcrun swift-format lint --strict -r TripWeave TripWeaveTests TripWeaveUITests
xcodebuild -project TripWeave.xcodeproj -scheme TripWeave -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.5' -parallel-testing-enabled NO test
```

The bundle identifier com.tripweave.ios is provisional. Verify ownership and configure an Apple development team before device distribution.

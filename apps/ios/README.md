# TripWeave for iPhone

Swift 6 · SwiftUI · iPhone · iOS 18.0+

Open `TripWeave.xcodeproj`, select the shared TripWeave scheme and an iPhone simulator, then use Run or Test. The project uses Xcode 16 project format and has no external package dependencies. No backend, credentials or signing team are needed for simulator runs.

Tap **사진 접근 허용** to discover trips from the photo library. With limited access, the scan includes only selected photos. The app reads capture dates and coordinates on the device, then loads local previews on demand. It does not write to Photos, request a download from iCloud, or upload photos. Apple Maps supplies the basemap. Tap **여행 다시 찾기** to rescan the accessible library. Trip candidates are kept in memory for this phase.

A candidate needs at least three geotagged photos and either a three-hour span or a change of story day. The detector estimates recurring areas from distinct dates and weeks around each capture. It labels candidates from sparse histories, uses the device timezone for the 04:00 story-day boundary, and skips photos without usable capture dates or coordinates. This phase uses numbered stops and chronological photos. Destination names, automated highlights and incremental scanning are later work.

Open **제주에서 보낸 이틀** to try the bundled two-day trip without photo access. Select a date or stop, switch between highlights and all photos, and play the slideshow from the current selection. Returning to the map restores the last scene's selection. See the [v1 design](../../docs/ios/TripWeave-iPhone-v1.html) for the remaining phases.

## Checks

Run from apps/ios. Substitute an installed device and runtime from the first command if needed.

```sh
xcrun simctl list devices available
xcrun swift-format lint --strict -r TripWeave TripWeaveTests TripWeaveUITests
xcodebuild -project TripWeave.xcodeproj -scheme TripWeave -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.5' -parallel-testing-enabled NO test
```

The bundle identifier com.tripweave.ios is provisional. Verify ownership and configure an Apple development team before device distribution.

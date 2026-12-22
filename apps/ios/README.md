# TripWeave for iPhone

Swift 6 · SwiftUI · iPhone · iOS 18.0+

Open `TripWeave.xcodeproj`, select the shared TripWeave scheme and an iPhone simulator, then use Run or Test. The project uses Xcode 16 project format and has no external package dependencies. No backend, credentials or signing team are needed for simulator runs.

Tap **사진 접근 허용** to discover trips from the photo library. The app reads capture dates and coordinates on the device and loads local previews on demand. It does not write to Photos, download photos from iCloud, or upload photos. Apple Maps supplies the basemap.

The first scan indexes the accessible photos and checkpoints metadata in batches. Later scans run on launch, when the app becomes active, or when Photos signals a change while the app is active. With full access, PhotoKit's saved change token lets TripWeave read only changed assets. With limited access, a changed permission scope, or unavailable history, the app reconciles visible identifiers and modification dates before updating the index. **사진 변경 확인** triggers this reconciliation on demand.

The local snapshot commits photo metadata, trip candidates and the change token together, with file protection and backup exclusion. Revoking access clears the snapshot. When dates or coordinates change, the detector reevaluates dependent dates within 90 days and includes the full connected sequences of photos around those dates. It uses a 48-hour gap to bound independent sequences, keeps unrelated trip results, and reuses trip IDs by photo overlap. A slideshow keeps its current story while regular updates are calculated. It closes if its trip disappears, any of its photos are removed, or the app must recheck limited access.

A candidate needs at least three geotagged photos and either a three-hour span or a change of story day. The detector estimates recurring areas from distinct dates and weeks around each capture. It labels candidates from sparse histories and skips photos without usable capture dates or coordinates. Initial candidates use the device time zone.

Enable **방문지 이름과 현지 시간 조회** to look up stop names and time zones when opening a discovered trip. The lookup sends stop coordinates to Apple. When a time zone is available, the story shows each capture in local time and starts the story day at 04:00 local time. Unresolved stops keep their numbered labels and use device time until a time zone is available. The protected photo index caches resolved places for offline reuse and drops places that no longer belong to accessible trips.

Open **제주에서 보낸 이틀** to try the bundled two-day trip without photo access. Select a day or stop by tapping its photo marker on the map. Switch between highlights and all photos, and play the slideshow from the current selection. The globe menu on the trips screen switches the app between Korean and English. Returning to the map restores the last scene's selection. See the [v1 design](../../docs/ios/TripWeave-iPhone-v1.html) for the remaining phases.

## Highlights and story edits

Opening a discovered trip starts highlight selection on the device. Vision and thumbnail luminance compare neighboring photos within each stop. Selection uses image aesthetics, exposure, detail and Photos favorites, presents at least one photo per stop, and fills remaining slots across the day up to 12 photos when possible. Photos unavailable locally use the chronological fallback. Results are cached in memory for the current app session and refreshed when the trip changes. Opening a trip in a new session runs selection again.

Tap **편집** to change the title or description. Each photo menu can restore automatic selection, include the photo, use it as the cover, or exclude it from both slideshow filters. Excluded photos remain visible in **전체 사진** and in the editor. Use the editor's **Reorder** control to reorder photos within a stop. **저장** writes a separate protected edit file. Edits are reapplied by trip and photo ID after a refresh. If regrouping produces a different trip ID, matching saved edits are available to import for review. Access changes remove references to inaccessible photos from saved edits while preserving the user's text.

## Checks

Run from apps/ios. Substitute an installed device and runtime from the first command if needed.

```sh
xcrun simctl list devices available
xcrun swift-format lint --strict -r TripWeave TripWeaveTests TripWeaveUITests
xcodebuild -project TripWeave.xcodeproj -scheme TripWeave -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.5' -parallel-testing-enabled NO test
```

Use the [photo library benchmarks](Benchmarks/README.md) to reproduce the 10,000- and 50,000-photo measurements. They include the metadata-only and PhotoKit paths.

The bundle identifier com.tripweave.ios is provisional. Verify ownership and configure an Apple development team before device distribution.

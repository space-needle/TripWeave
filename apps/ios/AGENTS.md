# TripWeave iOS

Follow the repository AGENTS.md and review docs/ios/TripWeave-iPhone-v1.html for the planned experience.

- Compose dependencies in App. Keep Domain independent of SwiftUI, PhotoKit, MapKit and storage implementations. Features own presentation state. Place service contracts in Services and local stores in Persistence.
- Keep v1 independent of web and backend services. Preserve original media and user edits. Do not log photo identifiers, precise coordinates or private metadata.
- Use synthetic fixtures in tests. Cover domain changes in TripWeaveTests and navigation changes in TripWeaveUITests. Run the checks in README.md.
- Keep the shared scheme tracked and developer-specific signing and Xcode state local.

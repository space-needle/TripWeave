# iOS photo library performance

See the [recorded measurements](RESULTS.md) for the baseline and optimized runs.

The fixture spans multiple years. It mixes repeated nearby locations, trips and photos without GPS. Fixture creation is outside the measured section.

## Metadata benchmark on macOS

Run from the repository root. The program compiles the production discovery and index code with Swift optimization enabled. The optional second argument points to a directory with the baseline domain sources.

```sh
bash apps/ios/Benchmarks/run-metadata.sh /tmp/tripweave-metadata
```

- **Cold** measures building the index and atomically writing its JSON snapshot. The synthetic input already exists when the timer starts.
- **Warm** measures reading that snapshot and applying an empty change set.
- **Delta** measures updating one historical photo's date and encoding the new snapshot. It starts with the index loaded and excludes the disk write.
- Every run uses a fresh process. Peak RSS is the process high-water mark from `getrusage`, including fixture allocation, Swift startup and any untimed snapshot load in that process.

## PhotoKit benchmark on an iPhone simulator

Use a disposable iPhone 16 simulator with iOS 18.5. The seeding mode creates synthetic JPEGs and must run only against the test simulator. Build and install the benchmark app from the repository root.

```sh
bash apps/ios/Benchmarks/build-simulator.sh /tmp/TripWeavePerf.app
xcrun simctl install "$TEST_SIMULATOR_ID" /tmp/TripWeavePerf.app
xcrun simctl launch "$TEST_SIMULATOR_ID" com.tripweave.performance-fixtures authorize 1 current
```

Grant full photo access in the test simulator. The app starts with the system photo library plus synthetic JPEGs up to the requested count. Run every 10,000-photo trial before seeding to 50,000.

```sh
xcrun simctl launch --terminate-running-process --console "$TEST_SIMULATOR_ID" com.tripweave.performance-fixtures seed 10000 fixtures
xcrun simctl launch --terminate-running-process --console "$TEST_SIMULATOR_ID" com.tripweave.performance-fixtures cold 10000 current
xcrun simctl launch --terminate-running-process --console "$TEST_SIMULATOR_ID" com.tripweave.performance-fixtures warm 10000 current
```

Use 50,000 in the same commands for the larger library. The `TRIPWEAVE` CSV row contains photo count, scenario, milliseconds, peak RSS in MiB and trip count. Each measured run validates the indexed photo count. The launcher can return success independently of the process, so check the CSV row and any reported failure.

Cold starts with the app's analysis index removed and includes PhotoKit metadata access, trip discovery, checkpoints and the final snapshot write. Warm starts a new process with that snapshot and checks the existing change token against the unchanged library. The timer excludes simulator boot, process launch, seeding and the post-run count assertion. Peak RSS includes process startup. The harness uses the production index adapter and a minimal screen. It does not measure rendering the trip list, map or slideshow, building highlights, battery use, or performance on a physical iPhone.

For a baseline comparison, copy `Trip`, `TripStory`, `TripDiscovery`, `PhotoIndex`, `StoryEdit`, `StoryHighlights`, `PhotoLibrary`, `PhotoLibraryIndex`, and `PhotoIndexStore` from the baseline commit into a single temporary directory. Pass that directory as the second argument to `build-simulator.sh`. Use a different final argument for baseline runs so the variants never share a snapshot. Benchmark the same photo library at each size.

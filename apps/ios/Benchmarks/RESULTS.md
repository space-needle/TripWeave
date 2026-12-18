# Photo library performance results

Measured on December 18, 2026, on an Apple M4 Pro Mac with 24 GB RAM, macOS 26.7.3, and Xcode 26.6. The baseline is `264bec3` and both variants were compiled with Swift `-O`. Results are medians of three separate process runs per size and scenario. Memory is the median of the three process peak RSS values.

## iPhone 16 simulator with iOS 18.5

| Photos | Scenario | Time before → after (ms) | Peak RSS before → after (MiB) |
|---:|---|---:|---:|
| 10,000 | Cold | 1,928.8 → 283.5 | 186.7 → 179.9 |
| 10,000 | Warm | 65.4 → 65.8 | 136.9 → 137.1 |
| 50,000 | Cold | 11,187.5 → 1,354.3 | 404.6 → 338.9 |
| 50,000 | Warm | 208.3 → 213.4 | 188.0 → 188.0 |

The PhotoKit path indexed exactly the requested library sizes. Indexed metadata and trip itineraries matched after excluding change tokens and newly assigned trip UUIDs. Both variants found 35 trips at 10,000 photos and 172 at 50,000. The six stock simulator photos are included in the library counts. These are optimized simulator-process measurements, so the RSS includes the harness and system frameworks and does not predict physical-device memory.

## macOS metadata benchmark

| Photos | Scenario | Time before → after (ms) | Peak RSS before → after (MiB) |
|---:|---|---:|---:|
| 10,000 | Cold | 708.2 → 60.1 | 37.4 → 34.7 |
| 10,000 | Warm | 36.5 → 37.4 | 18.7 → 23.4 |
| 10,000 | Historical date edit | 679.8 → 54.3 | 39.0 → 41.9 |
| 50,000 | Cold | 3,725.8 → 300.7 | 139.3 → 136.0 |
| 50,000 | Warm | 185.5 → 186.1 | 87.5 → 79.3 |
| 50,000 | Historical date edit | 3,725.3 → 283.5 | 168.3 → 155.4 |

The saved metadata and every generated trip, day, stop, caption and photo membership matched between variants at both sizes after ignoring newly generated trip UUIDs. There were 34 trips at 10,000 photos and 171 at 50,000. The optimized cold path ran about 12 times as fast, while the unchanged snapshot load stayed near baseline. Memory did not improve in every scenario.

See the [benchmark instructions](README.md) for what each timer and memory reading includes.

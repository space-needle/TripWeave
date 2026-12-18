#!/bin/bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
work="${1:?Usage: run-metadata.sh WORK_DIRECTORY [DOMAIN_SOURCE_DIRECTORY]}"
domain="${2:-$here/../TripWeave/Domain}"
mkdir -p "$work"
swiftc -module-cache-path "$work/modules" -swift-version 6 -O \
  "$here"/{MetadataFixture,MetadataBenchmark}.swift \
  "$domain"/{Trip,TripStory,TripDiscovery,PhotoIndex}.swift -o "$work/metadata-benchmark"
echo 'photos,scenario,milliseconds,peak_rss_mib,trips,trip_photos'
for count in 10000 50000; do
  for run in {1..3}; do
    for mode in cold warm delta; do
      "$work/metadata-benchmark" "$count" "$mode" "$work/$count.json"
    done
  done
done

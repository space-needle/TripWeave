#!/bin/bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
bundle="${1:?Usage: build-simulator.sh OUTPUT.app [FLAT_BASELINE_SOURCE_DIRECTORY]}"
if [[ "$bundle" != /*.app ]]; then
  echo "Use an absolute .app path for the simulator build." >&2
  exit 2
fi
if [[ -n "${2:-}" ]]; then
  source_dir="$2"
  sources=("$source_dir"/{Trip,TripStory,TripDiscovery,PhotoIndex,StoryEdit,StoryHighlights,PhotoLibrary,PhotoLibraryIndex,PhotoIndexStore}.swift)
else
  root="$here/../TripWeave"
  sources=("$root"/Domain/{Trip,TripStory,TripDiscovery,PhotoIndex,StoryEdit,StoryHighlights}.swift
           "$root"/Adapters/{PhotoLibrary,PhotoLibraryIndex}.swift
           "$root"/Persistence/PhotoIndexStore.swift)
fi
mkdir -p "$bundle"
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.tripweave.performance-fixtures</string>
<key>CFBundleExecutable</key><string>TripWeavePerf</string>
<key>CFBundleName</key><string>TripWeavePerf</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>18.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
<key>NSPhotoLibraryUsageDescription</key><string>Measure TripWeave with synthetic simulator photos.</string>
</dict></plist>
PLIST
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator swiftc -module-cache-path "$(dirname "$bundle")/tripweave-module-cache" -swift-version 6 -O -sdk "$sdk" \
  -target "$(uname -m)-apple-ios18.0-simulator" \
  "$here"/{MetadataFixture,PhotoKitBenchmark}.swift "${sources[@]}" -o "$bundle/TripWeavePerf"
codesign --force --sign - "$bundle"

#!/bin/bash
# Run in an isolated temporary folder with synthetic fixtures on macOS.
set -euo pipefail
dir="$(cd "$(dirname "$0")" && pwd)"
cd "$dir/../.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
xcrun --sdk macosx swiftc -swift-version 5 -module-cache-path "$tmp/modules" \
    Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift \
    Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift \
    Shared/HostPersistence.swift Shared/WidgetCache.swift App/ProjectBackup.swift \
    App/PackageImport.swift "$dir/ReviewChecks.swift" -o "$tmp/check"
"$tmp/check"

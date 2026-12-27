#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d "${TMPDIR:-/tmp}/sunwidget-bulk-delete.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
S=(Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift)
xcrun swiftc -O -swift-version 5 "${S[@]}" Tests/BulkLibraryDeletionChecks.swift -o "$WORK/check"
"$WORK/check" "$WORK/fixture"

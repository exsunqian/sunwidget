#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d "${TMPDIR:-/tmp}/sunwidget-storage-review.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
S=(Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift)
xcrun swiftc -O -swift-version 5 "${S[@]}" Tests/PersistenceTransactionChecks.swift -o "$WORK/storage"
"$WORK/storage" "$WORK/test-root"
xcrun swiftc -O -swift-version 5 "${S[@]}" Tests/BridgeStorageSafetyChecks.swift -o "$WORK/bridge"
"$WORK/bridge" "$WORK/test-bridge"

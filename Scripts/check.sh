#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
xcrun swiftc -swift-version 5 Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/DomainChecks.swift -o "$WORK/domain"
"$WORK/domain" "$WORK/domain-run"
xcrun swiftc -swift-version 5 Shared/WidgetModels.swift Shared/HostPersistence.swift App/PackageImport.swift App/Tests/ImportChecks.swift -o "$WORK/import"
"$WORK/import" App/Resources
xcrun swiftc -swift-version 5 Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/CompositionChecks.swift -o "$WORK/composition"
"$WORK/composition"

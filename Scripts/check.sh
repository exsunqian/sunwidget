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

# Source guardrails run before the optional SDK-specific typecheck; neither proves appearance.
python3 Scripts/check-glass-independent.py
sdk_version="$(xcrun --sdk iphonesimulator --show-sdk-version)"
major="${sdk_version%%.*}"
if (( major >= 26 )); then
  sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
  xcrun --sdk iphonesimulator swiftc -swift-version 5 -parse-as-library -typecheck \
    -DDEBUG -DSUNWIDGET_GLASS_B -target "arm64-apple-ios${major}.0-simulator" -sdk "$sdk" \
    Widget/GlassProbeForeground.swift Widget/IndependentGlassProbe.swift
  echo "B PASS: experimental views typechecked with iOS Simulator SDK $sdk_version (not physical rendering)."
else
  echo "B SKIP: isolated view typecheck needs simulator SDK 26 or newer."
fi

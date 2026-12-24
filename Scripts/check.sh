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

# Type-check the DEBUG widget and its actual foreground even if the runner is
# not new enough to compile the full iOS 27 project. No release target changes.
python3 Tests/GlassPublicProbeChecks.py
sim_version="$(xcrun --sdk iphonesimulator --show-sdk-version)"
if [[ "${sim_version%%.*}" -ge 18 ]]; then
  sim_sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
  xcrun swiftc -typecheck -parse-as-library -swift-version 5 -D DEBUG \
    -sdk "$sim_sdk" -target "$(uname -m)-apple-ios${sim_version}-simulator" \
    Widget/GlassProbeForeground.swift Widget/PublicGlassProbeWidget.swift
  echo "Typecheck: public glass experiment, iOS Simulator SDK $sim_version"
fi

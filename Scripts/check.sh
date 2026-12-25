#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 Scripts/check-animal-assets.py
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
xcrun swiftc -swift-version 5 Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/DomainChecks.swift -o "$WORK/domain"
"$WORK/domain" "$WORK/domain-run"
xcrun swiftc -swift-version 5 Shared/WidgetModels.swift Shared/HostPersistence.swift App/PackageImport.swift App/Tests/ImportChecks.swift -o "$WORK/import"
"$WORK/import" App/Resources
xcrun swiftc -swift-version 5 Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/CompositionChecks.swift -o "$WORK/composition"
"$WORK/composition"

# Separate source typecheck on the installed simulator SDK. This does not
# override the product deployment target, sign/install an app, build the
# Xcode project or substitute for the iOS 27 SDK gate in CI.
if sim="$(xcrun --sdk iphonesimulator --show-sdk-path 2>/dev/null)" && test -d "$sim"; then
    ver="$(xcrun --sdk iphonesimulator --show-sdk-version)"
    arch="$(uname -m)"
    flags=(-swift-version 5 -parse-as-library -sdk "$sim" -target "${arch}-apple-ios${ver}-simulator" -module-cache-path "$WORK/modules" -typecheck)
    echo "Source-only typecheck: iOS Simulator SDK $ver (no project build, no device run)"
    xcrun --sdk iphonesimulator swiftc "${flags[@]}" -module-name SunWidgetAppCheck Shared/*.swift App/*.swift
    xcrun --sdk iphonesimulator swiftc "${flags[@]}" -module-name SunWidgetExtensionCheck Shared/*.swift Widget/*.swift
fi

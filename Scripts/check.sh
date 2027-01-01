#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 Scripts/check-animal-assets.py
python3 Scripts/check-native-pet-motion.py
if python3 -c 'from PIL import Image' >/dev/null 2>&1; then
    python3 -B Tests/AICompanionPackChecks.py
else
    echo "AI companion installer checks NOT RUN: install Pillow in the Python environment."
fi
/bin/sh Scripts/check-personal-glass.sh
python3 -B Tests/FormalGlassIndependentChecks.py
xcrun swift Scripts/check-native-pet-shaping.swift Resources/NativePetMotion
./Scripts/check-workday.sh
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/DomainChecks.swift -o "$WORK/domain"
"$WORK/domain" "$WORK/domain-run"
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/AICompanionChecks.swift -o "$WORK/ai-companions"
"$WORK/ai-companions"
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/AICompanionDaySchedule.swift Tests/AICompanionDayScheduleChecks.swift -o "$WORK/ai-day-schedule"
"$WORK/ai-day-schedule"
if test -f App/Resources/GPTDayScenesPrivate/gptDragon/catalog.json && test -f Widget/Resources/GPTDayScenesPrivate/gptDragon/catalog.json; then
    xcrun swiftc -swift-version 5 Shared/GPTDaySceneAssets.swift Tests/GPTDayArtworkGeometryChecks.swift -o "$WORK/gpt-artwork-fit"
    "$WORK/gpt-artwork-fit" "$PWD"
    if python3 -c 'from PIL import Image' >/dev/null 2>&1; then
        python3 Scripts/check-gpt-artwork-fit.py
    fi
else
    echo "Private approved GPT pack absent; local artwork alpha verification skipped."
fi
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift App/ProjectBackup.swift Tests/ProjectBackupChecks.swift -o "$WORK/backup"
"$WORK/backup"
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift App/ProjectBackup.swift Tests/SharedWorkDefaultsChecks.swift -o "$WORK/shared-work-defaults"
"$WORK/shared-work-defaults"
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/GlobalParameterChecks.swift -o "$WORK/globals"
"$WORK/globals"
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/IndependentHostMigrationChecks.swift -o "$WORK/migration"
"$WORK/migration" "$WORK/migration-run"
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/EditableBuiltinChecks.swift -o "$WORK/editable-builtin"
"$WORK/editable-builtin" App/Resources
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/DesktopPlacementChecks.swift -o "$WORK/desktop-placement"
"$WORK/desktop-placement" App/Resources
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/MaterialIndependentChecks.swift -o "$WORK/material"
"$WORK/material"
python3 Tests/PreflightIndependentChecks.py .
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift App/PackageImport.swift App/Tests/ImportChecks.swift -o "$WORK/import"
"$WORK/import" App/Resources
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift App/PackageImport.swift Tests/PracticalThemeChecks.swift -o "$WORK/practical"
"$WORK/practical"
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift App/PackageImport.swift Tests/FeaturedIndependentChecks.swift -o "$WORK/featured"
"$WORK/featured" App/Resources
xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/CompositionChecks.swift -o "$WORK/composition"
"$WORK/composition"

xcrun swiftc -swift-version 5 Shared/WeatherReadout.swift Tests/WeatherChecks.swift -o "$WORK/weather"
xcrun swiftc -swift-version 5 Shared/WeatherReadout.swift App/HostWeatherPreview.swift Tests/HostWeatherPreviewChecks.swift -o "$WORK/weather-preview"
"$WORK/weather-preview"

xcrun swiftc -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift Tests/PetStateMotionChecks.swift -o "$WORK/petstates"
"$WORK/petstates" "$PWD/App/Resources/AnimalAssets"
"$WORK/weather"


# Separate source typecheck on the installed simulator SDK. This does not
# override the product deployment target, sign/install an app, build the
# Xcode project or substitute for the iOS 27 SDK gate in CI.
if sim="$(xcrun --sdk iphonesimulator --show-sdk-path 2>/dev/null)" && test -d "$sim"; then
    ver="$(xcrun --sdk iphonesimulator --show-sdk-version)"
    arch="$(uname -m)"
    flags=(-swift-version 5 -parse-as-library -sdk "$sim" -target "${arch}-apple-ios${ver}-simulator" -module-cache-path "$WORK/modules" -typecheck)
    echo "Source-only typecheck: iOS Simulator SDK $ver (no project build, no device run)"
    if [[ "${ver%%.*}" -lt 27 ]]; then
        # Never replace or shim SDK-27 AppIntent declarations to claim a build.
        # Check the real Foundation/SwiftUI subset with the installed SDK; the
        # workflow then reports its separate explicit iOS-27 build gate.
        if [[ "${ver%%.*}" -ge 26 ]]; then
            xcrun --sdk iphonesimulator swiftc "${flags[@]}" -module-name SunWidgetRendererCheck \
                Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift \
                Shared/HostPersistence.swift Shared/AICompanionDaySchedule.swift Shared/GPTDaySceneAssets.swift Shared/NativeRenderer.swift App/HostWeatherPreview.swift App/PackageImport.swift
        fi
        echo "Full native App/Widget typecheck NOT RUN: iOS 27+ SDK required, installed SDK $ver."
        exit 0
    fi
    xcrun --sdk iphonesimulator swiftc "${flags[@]}" -module-name SunWidgetAppCheck Prototypes/WorkdayDomain/WorkCalendar.swift Shared/*.swift App/*.swift
    xcrun --sdk iphonesimulator swiftc "${flags[@]}" -module-name SunWidgetExtensionCheck Prototypes/WorkdayDomain/WorkCalendar.swift Shared/*.swift Widget/*.swift
fi

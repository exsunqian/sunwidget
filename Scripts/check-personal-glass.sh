#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
v=Scripts/validate-personal-glass.sh
# A public build with neither flag is portable, even on a simulator/Release.
env -i PATH=/bin:/usr/bin /bin/sh "$v"
# Synthetic build settings only: no device IDs, credentials or signing identity.
candidate() {
  env -i PATH=/bin:/usr/bin SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG SUNWIDGET_GLASS_CANDIDATE" \
    GCC_PREPROCESSOR_DEFINITIONS="DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=1" CONFIGURATION=Debug SDK_NAME=iphoneos27.3 \
    SUNWIDGET_HOST_BUNDLE_ID=com.example.glassdescriptorlab.device20261226 SUNWIDGET_WIDGET_KIND=com.example.glassdescriptorlab.device20261226.sunwidget07.render \
    SUNWIDGET_PACKAGE_UTI=com.example.glassdescriptorlab.device20261226.sunwidget07.wpack PRODUCT_BUNDLE_IDENTIFIER=com.example.glassdescriptorlab.device20261226.widget \
    "$@" /bin/sh "$v"
}
candidate
for wrong in "SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG" "GCC_PREPROCESSOR_DEFINITIONS=DEBUG=1" CONFIGURATION=Release SDK_NAME=iphonesimulator27.3 \
    SUNWIDGET_HOST_BUNDLE_ID=com.example.sunwidget SUNWIDGET_WIDGET_KIND=wrong.render SUNWIDGET_PACKAGE_UTI=wrong.wpack PRODUCT_BUNDLE_IDENTIFIER=com.example.sunwidget.widget \
    "GCC_PREPROCESSOR_DEFINITIONS=DEBUG=1 SUNWIDGET_GLASS_CANDIDATE" "GCC_PREPROCESSOR_DEFINITIONS=DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=2" \
    "GCC_PREPROCESSOR_DEFINITIONS=SUNWIDGET_GLASS_CANDIDATE=1 SUNWIDGET_GLASS_CANDIDATE=1" "OTHER_CFLAGS=-DSUNWIDGET_GLASS_CANDIDATE=1" \
    "OTHER_SWIFT_FLAGS=-D SUNWIDGET_GLASS_CANDIDATE"; do
    if candidate "$wrong" 2>/dev/null; then
        echo "Unexpected allowed build: $wrong" >&2; exit 1
    fi
done
echo "PERSONAL GLASS PREFLIGHT: 15 PASS (public + exact candidate + 13 reject cases)"

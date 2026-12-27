#!/bin/sh
# Strictly reject accidental private experiment builds outside its dedicated
# physical-device Debug bundle. No private runtime call or device access here.
set -eu
swift=0
objc=0
swiftDebug=0
objcDebug=0
badDebug=0
reject(){ echo "error: Personal glass requires both exact opt-in flags, Debug, iPhone device SDK and its exact isolated test identity." >&2;exit 1; }
# Do not allow alternate define spellings (including a bare define or =2),
# duplicates, or hidden other compiler flags to bypass the explicit preflight.
case "${OTHER_SWIFT_FLAGS:-} ${OTHER_CFLAGS:-} ${OTHER_CPLUSPLUSFLAGS:-} ${GCC_PREPROCESSOR_DEFINITIONS_NOT_USED_IN_PRECOMPS:-}" in
  *SUNWIDGET_GLASS_CANDIDATE*) reject;; esac
for flag in ${SWIFT_ACTIVE_COMPILATION_CONDITIONS:-}; do
  case "$flag" in
    SUNWIDGET_GLASS_CANDIDATE) [ "$swift" = 0 ] || reject; swift=1;;
    *SUNWIDGET_GLASS_CANDIDATE*) reject;;
    DEBUG) swiftDebug=$((swiftDebug+1));;
    DEBUG=*) badDebug=1;;
  esac
done
for flag in ${GCC_PREPROCESSOR_DEFINITIONS:-}; do
  case "$flag" in
    SUNWIDGET_GLASS_CANDIDATE=1) [ "$objc" = 0 ] || reject; objc=1;;
    *SUNWIDGET_GLASS_CANDIDATE*) reject;;
    DEBUG=1) objcDebug=$((objcDebug+1));;
    DEBUG|DEBUG=*) badDebug=1;;
  esac
done
if [ "$swift" = 0 ] && [ "$objc" = 0 ]; then exit 0; fi
[ "$swift" = 1 ] && [ "$objc" = 1 ] || reject
# The Objective-C source requires defined(DEBUG) && DEBUG, while the
# Swift candidate requires DEBUG too. Flag mismatch cannot silently build
# a no-op private descriptor bridge while claiming the three-kind candidate.
[ "$swiftDebug" = 1 ] && [ "$objcDebug" = 1 ] && [ "$badDebug" = 0 ] || reject
case "${OTHER_SWIFT_FLAGS:-} ${OTHER_CFLAGS:-} ${OTHER_CPLUSPLUSFLAGS:-} ${GCC_PREPROCESSOR_DEFINITIONS_NOT_USED_IN_PRECOMPS:-}" in
  *DEBUG*) reject;; esac
[ "${CONFIGURATION:-}" = Debug ] || reject
case "${SDK_NAME:-}" in iphoneos*) ;; *) reject;; esac
[ "${SUNWIDGET_HOST_BUNDLE_ID:-}" = com.example.glassdescriptorlab.device20261226 ] || reject
[ "${SUNWIDGET_WIDGET_KIND:-}" = com.example.glassdescriptorlab.device20261226.sunwidget07.render ] || reject
[ "${SUNWIDGET_PACKAGE_UTI:-}" = com.example.glassdescriptorlab.device20261226.sunwidget07.wpack ] || reject
[ "${PRODUCT_BUNDLE_IDENTIFIER:-}" = com.example.glassdescriptorlab.device20261226.widget ] || reject
echo "Personal glass preflight: isolated physical Debug identity matched."

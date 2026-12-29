#!/bin/sh
# Strictly reject private material bridges outside their exact authorization.
# Both paths are local physical-device Debug only; default builds compile them out.
set -eu
swift=0
objc=0
formalSwift=0
formalObjc=0
swiftDebug=0
objcDebug=0
badDebug=0
reject(){ echo "error: Personal glass requires matching flags, Debug, the physical device SDK and exact approved identity." >&2;exit 1; }
# Do not allow alternate define spellings (including a bare define or =2),
# duplicates, or hidden other compiler flags to bypass the explicit preflight.
case "${OTHER_SWIFT_FLAGS:-} ${OTHER_CFLAGS:-} ${OTHER_CPLUSPLUSFLAGS:-} ${GCC_PREPROCESSOR_DEFINITIONS_NOT_USED_IN_PRECOMPS:-}" in
  *SUNWIDGET_GLASS_CANDIDATE*|*SUNWIDGET_GLASS_FORMAL*) reject;; esac
for flag in ${SWIFT_ACTIVE_COMPILATION_CONDITIONS:-}; do
  case "$flag" in
    SUNWIDGET_GLASS_CANDIDATE) [ "$swift" = 0 ] || reject; swift=1;;
    SUNWIDGET_GLASS_FORMAL) [ "$formalSwift" = 0 ] || reject; formalSwift=1;;
    *SUNWIDGET_GLASS_CANDIDATE*|*SUNWIDGET_GLASS_FORMAL*) reject;;
    DEBUG) swiftDebug=$((swiftDebug+1));;
    DEBUG=*) badDebug=1;;
  esac
done
for flag in ${GCC_PREPROCESSOR_DEFINITIONS:-}; do
  case "$flag" in
    SUNWIDGET_GLASS_CANDIDATE=1) [ "$objc" = 0 ] || reject; objc=1;;
    SUNWIDGET_GLASS_FORMAL=1) [ "$formalObjc" = 0 ] || reject; formalObjc=1;;
    *SUNWIDGET_GLASS_CANDIDATE*|*SUNWIDGET_GLASS_FORMAL*) reject;;
    DEBUG=1) objcDebug=$((objcDebug+1));;
    DEBUG|DEBUG=*) badDebug=1;;
  esac
done
if [ "$swift" = 0 ] && [ "$objc" = 0 ] && [ "$formalSwift" = 0 ] && [ "$formalObjc" = 0 ]; then
    case "${SUNWIDGET_FORMAL_GLASS_APPROVAL:-disabled}" in disabled) exit 0;; *) reject;; esac
fi
[ "$swift" = "$objc" ] && [ "$formalSwift" = "$formalObjc" ] &&
[ "$((swift+formalSwift))" = 1 ] || reject
# The Objective-C source requires defined(DEBUG) && DEBUG, while the
# Swift candidate requires DEBUG too. Flag mismatch cannot silently build
# a no-op private descriptor bridge while claiming the three-kind candidate.
[ "$swiftDebug" = 1 ] && [ "$objcDebug" = 1 ] && [ "$badDebug" = 0 ] || reject
case "${OTHER_SWIFT_FLAGS:-} ${OTHER_CFLAGS:-} ${OTHER_CPLUSPLUSFLAGS:-} ${GCC_PREPROCESSOR_DEFINITIONS_NOT_USED_IN_PRECOMPS:-}" in
  *DEBUG*) reject;; esac
[ "${CONFIGURATION:-}" = Debug ] || reject
case "${SDK_NAME:-}" in iphoneos*) ;; *) reject;; esac
if [ "$formalSwift" = 1 ]; then
    [ "${SDK_NAME:-}" = iphoneos27.3 ] || reject
    [ "${ACTION:-}" = build ] || reject
    # The wrapper verifies a previously signed formal app and extension, then
    # persists a local manifest and passes an approval bound to exact identity/version.
    [ -n "${SUNWIDGET_FORMAL_GLASS_PROOF:-}" ] || reject
    /usr/bin/python3 "$(dirname "$0")/personal-formal-glass.py" verify-build-settings
    echo "Personal glass preflight: formal local authorization matched."
    exit 0
fi
[ "${SUNWIDGET_FORMAL_GLASS_APPROVAL:-disabled}" = disabled ] || reject
[ "${SUNWIDGET_HOST_BUNDLE_ID:-}" = com.example.glassdescriptorlab.device20261226 ] || reject
[ "${SUNWIDGET_WIDGET_KIND:-}" = com.example.glassdescriptorlab.device20261226.sunwidget07.render ] || reject
[ "${SUNWIDGET_PACKAGE_UTI:-}" = com.example.glassdescriptorlab.device20261226.sunwidget07.wpack ] || reject
[ "${PRODUCT_BUNDLE_IDENTIFIER:-}" = com.example.glassdescriptorlab.device20261226.widget ] || reject
echo "Personal glass preflight: isolated physical Debug identity matched."

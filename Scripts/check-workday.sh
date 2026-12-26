#!/usr/bin/env bash
set -e
cd "$(dirname "$0")/.."
out="$(mktemp -d)" && trap 'rm -rf "$out"' EXIT
if command -v xcrun >/dev/null; then compiler=(xcrun swiftc); else compiler=("${SWIFTC:-swiftc}"); fi
flags=()
if [[ "$(uname -s)" == Linux ]] && command -v ld.lld >/dev/null; then flags=(-use-ld=lld); fi
"${compiler[@]}" "${flags[@]}" -swift-version 5 Prototypes/WorkdayDomain/{WorkCalendar,Checks}.swift -o "$out/check"
"$out/check"
"${compiler[@]}" "${flags[@]}" -swift-version 5 Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Tests/WorkdayBridgeChecks.swift -o "$out/bridge"
"$out/bridge"

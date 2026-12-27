#!/bin/bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
if [[ $# -lt 2 ]]; then
  echo "usage: $0 /path/to/Build42-source basic|crash|migration|capacity|lifecycle|all [path/to/synthetic-capacity-fixture]"
  exit 2
fi
PRODUCT="$(cd "$1" && pwd)"
MODE="$2"
FIXTURE="${3:-}"
if [[ -n "$FIXTURE" ]]; then FIXTURE="$(cd "$FIXTURE" && pwd)"; fi
TMPBASE="${TMPDIR:-/tmp}"
WORK="$(mktemp -d "${TMPBASE%/}/sunwidget-v2-probe.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
xcrun clang -c "$HERE/ProbeLockShim.c" -o "$WORK/shim.o"
cd "$PRODUCT"
xcrun swiftc -swift-version 5 -O -import-objc-header "$HERE/ProbeLockShim.h" \
  Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift \
  Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift \
  "$HERE/V2Protocol.swift" "$HERE/V2Checks.swift" "$HERE/V2Scenarios.swift" "$HERE/V2Capacity.swift" \
  "$HERE/V2Migration.swift" "$HERE/V2Lifecycle.swift" "$WORK/shim.o" -o "$WORK/probe"
if [[ "$MODE" == all ]]; then
  for m in basic crash migration; do "$WORK/probe" "$WORK/$m" "$m"; done
  if [[ -n "$FIXTURE" ]]; then "$WORK/probe" "$WORK/capacity" capacity "$FIXTURE"; else echo 'CAPACITY NOT RUN: provide synthetic fixture path'; fi
  "$WORK/probe" "$WORK/lifecycle" lifecycle
else
  if [[ "$MODE" == capacity ]] && [[ -z "$FIXTURE" ]]; then echo 'capacity requires explicit synthetic fixture path'; exit 2; fi
  "$WORK/probe" "$WORK/$MODE" "$MODE" "$FIXTURE"
fi

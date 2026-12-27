#!/bin/bash
# Start only on an explicit local command; no phone, signing, CI or real Keychain.
set -euo pipefail
SOURCE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$SOURCE/../.." && pwd)"
MODE="${1:-compat}"
if [[ "$MODE" != compat && "$MODE" != stage-b && "$MODE" != v2 && "$MODE" != all ]]; then
  echo "Usage: $0 {compat|stage-b|v2|all} [stage-b runner flags]" >&2; exit 2
fi
if [[ $# -gt 0 ]]; then shift; fi
TEMP_BASE="${TMPDIR:-/tmp}"
TEMP_BASE="${TEMP_BASE%/}"
SCRATCH="$(mktemp -d "$TEMP_BASE/sunwidget-storage-research.XXXXXX")"
SCRATCH="$(cd "$SCRATCH" && pwd -P)"
# Keep generated proof logs in a newly created scratch path for review. Our
# script never uses a caller-provided arbitrary writable/deletion path.
echo "Synthetic scratch directory: $SCRATCH"
mkdir -p "$SCRATCH/proof"
cp -R "$SOURCE/integration-stage-b-gate" "$SCRATCH/proof/"
if [[ -d "$SOURCE/stage-b-swift-proof" ]]; then cp -R "$SOURCE/stage-b-swift-proof" "$SCRATCH/proof/"; fi
if [[ -d "$SOURCE/v2-swift-probe" ]]; then cp -R "$SOURCE/v2-swift-probe" "$SCRATCH/proof/"; fi
cd "$REPO"
SHARED=(Prototypes/WorkdayDomain/WorkCalendar.swift Shared/WorkdayBridge.swift Shared/WeatherReadout.swift Shared/PetStateMotion.swift Shared/WidgetModels.swift Shared/HostPersistence.swift Shared/WidgetCache.swift)
X=(xcrun swiftc -O -swift-version 5)
G="$SCRATCH/proof/integration-stage-b-gate"
CAP="$G/capacity-fixture"
if [[ "$MODE" == compat || "$MODE" == all ]]; then
  "${X[@]}" "${SHARED[@]}" "$G/OldSchema1StageReadWrite.swift" -o "$SCRATCH/old-schema-probe"
  "$SCRATCH/old-schema-probe" "$SCRATCH/old-schema-synthetic" | tee "$G/compatibility.log"
  "${X[@]}" "${SHARED[@]}" "$G/LegacyQuarantineTest.swift" -o "$SCRATCH/legacy-quarantine-probe"
  "$SCRATCH/legacy-quarantine-probe" "$SCRATCH/legacy-synthetic" | tee "$G/legacy-quarantine.log"
fi
# Every other runner consumes freshly created, valid synthetic RenderPlan
# fixtures. No user project file, image asset, or secret is read.
python3 "$CAP/generate-synthetic-png.py"
"${X[@]}" "${SHARED[@]}" "$CAP/LegalNearCapFixture.swift" -o "$SCRATCH/legal-cap-probe"
"$SCRATCH/legal-cap-probe" "$CAP" | tee "$CAP/verified.log"
"${X[@]}" "${SHARED[@]}" "$CAP/ExactReceiverCap.swift" -o "$SCRATCH/exact-cap-probe"
"$SCRATCH/exact-cap-probe" "$CAP" | tee "$CAP/exact-verified.log"
if [[ "$MODE" == stage-b || "$MODE" == all ]]; then
  C="$SCRATCH/proof/stage-b-swift-proof"
  "${X[@]}" "${SHARED[@]}" App/ProjectBackup.swift "$C/StageBProof.swift" -o "$C/stage-b-proof"
  python3 "$C/run-proof.py" "$@" | tee "$C/run.log"
fi
if [[ "$MODE" == v2 || "$MODE" == all ]]; then
  V="$SCRATCH/proof/v2-swift-probe"
  bash "$V/run-isolated.sh" "$REPO" all "$CAP" | tee "$V/run.log"
fi
echo "Done. Generated test inputs and output are only in $SCRATCH."

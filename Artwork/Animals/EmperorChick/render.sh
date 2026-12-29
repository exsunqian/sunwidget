#!/bin/bash
# Run on macOS. Keep generated files separate from the reference media.
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$src/build"
cd "$src/build"
case "${1:-all}" in
  still|motion|all) mode="${1:-all}" ;;
  *) echo "Usage: bash render.sh [still|motion|all]" >&2; exit 2 ;;
esac
if [[ "$mode" != motion ]]; then
  xcrun clang++ -std=c++17 -O3 "$src/penguin.cpp" -lz -o penguin
  ./penguin 1200
  mkdir -p small
  (cd small && ../penguin 160)
  mv small/penguin.png preview-160.png
  mv small/penguin-alpha.png widget-160.png
fi
if [[ "$mode" != still ]]; then
  mkdir -p frames cache
  xcrun clang++ -std=c++17 -O3 -ffast-math "$src/motion.cpp" -lz -o draw
  xcrun swiftc -O -module-cache-path "$PWD/cache" "$src/encode.swift" -o encode
  # 25 fps. The next frame after 3960 ms wraps to the start.
  jot 100 0 99 | xargs -P "${JOBS:-5}" -n 1 bash -c '
    i=$1
    ./draw 1000 "$((40*i))" "$(printf "frames/%03d.png" "$i")" 1
  ' _
  ./encode
fi

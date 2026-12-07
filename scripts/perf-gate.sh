#!/bin/sh
# Builds the release, measures it and writes docs/perf-results.md. Replaces build/release. Takes about three minutes.
# Exit status 0 if nothing fails. Rows that need Accessibility access are skipped without it.
set -eu
cd "$(dirname "$0")/.."
OUT=build/release
RAW=build/perf.jsonl
mkdir -p build

SIGNED="Developer ID, not notarised"
if ! SKIP_APPCAST=1 scripts/release.sh --no-notarize; then
    echo "release.sh failed; measuring an ad hoc signed bundle instead" >&2
    SIGNED="ad hoc, as release.sh failed"
    rm -rf "$OUT" && mkdir -p "$OUT"
    BUNDLE_APP="$OUT/CleanerSnap.app" CODESIGN_IDENTITY=- BUILD_FLAGS="--arch arm64 --arch x86_64" scripts/bundle.sh
fi
swift build -c release --product SnapFixture
FIXTURE="$(swift build -c release --show-bin-path)/SnapFixture"

scripts/measure.sh "$OUT/CleanerSnap.app" "$FIXTURE" > "$RAW"
[ ! -f "$OUT/CleanerSnap.dmg" ] || echo "{\"bench\":\"dmg\",\"bytes\":$(stat -f %z "$OUT/CleanerSnap.dmg")}" >> "$RAW"
MACHINE="$(sysctl -n hw.model) ($(sysctl -n machdep.cpu.brand_string)), macOS $(sw_vers -productVersion)"
python3 -I scripts/tools/perf_gate.py "$RAW" docs/perf-results.md "$MACHINE" "$SIGNED"

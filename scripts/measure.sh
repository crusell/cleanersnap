#!/bin/sh
# Measures an app bundle with its hidden flags. Prints JSON lines.
# Usage: scripts/measure.sh <CleanerSnap.app> <SnapFixture>
# Rows that move windows need Accessibility access for the app this shell runs in; without it they are left out.
set -u
APP="$1" FIXTURE="$2"
BIN="$APP/Contents/MacOS/CleanerSnap"
# Says that updates were just checked, so no check and no update window comes in between.
NOW="<date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>"
run() { "$BIN" "$@" -SULastCheckTime "$NOW"; }

run --check-access
run --bench-launch > /dev/null  # the first launch is a cold one
for _ in 1 2 3 4 5 6 7 8 9 10; do run --bench-launch; done
run --bench-idle 60
run --bench-idle 1 --open-settings | sed 's/"bench":"idle"/"bench":"settings"/'
run --bench-handler
run --bench-preview
if "$BIN" --check-access | grep -q true; then
    run --bench-snap --fixture "$FIXTURE"
    run --bench-snap --hang --fixture "$FIXTURE" | sed 's/"bench":"snap"/"bench":"hang"/'
fi
echo "{\"bench\":\"bundle\",\"kb\":$(du -sk "$APP" | cut -f1)}"

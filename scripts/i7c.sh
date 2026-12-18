#!/bin/sh
# Compile an Inform 7 project to a Glulx story file, using the toolchain
# checked out next to this script's folder (see bootstrap-toolchain.sh).
# usage: scripts/i7c.sh path/to/Project.inform [out.ulx]
# The default output is Project.ulx next to the project folder.
# Exits non-zero, and leaves OUT untouched, if either compiler fails.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PROJ=$(cd "$1" && pwd)
OUT=${2:-"${PROJ%.inform}.ulx"}
case "$OUT" in /*) ;; *) OUT="$(pwd)/$OUT" ;; esac
cd "$ROOT/inform"
LOG=$(mktemp)
trap 'rm -f "$LOG"' EXIT
# -no-census-update: the census pass otherwise reports two bogus problems
# with the bundled Skeleton Keys extension.
if ! ./inform7/Tangled/inform7 -internal inform7/Internal -format=Inform6/32 \
        -no-census-update -project "$PROJ" >"$LOG" 2>&1 \
        || ! grep -q 'Translation succeeded' "$LOG"; then
    grep -vE '^\+\+ [0-9]+%' "$LOG" >&2
    echo "Inform 7 failed: $OUT not updated" >&2
    exit 1
fi
grep 'Ended:' "$LOG" || true
if ./inform6/Tangled/inform6 -wE2SDG "$PROJ/Build/auto.inf" "$OUT.tmp" >"$LOG" 2>&1 \
        && ! grep -q 'Error:' "$LOG"; then
    mv "$OUT.tmp" "$OUT"
    echo "Story file: $OUT"
else
    rm -f "$OUT.tmp"
    grep -B1 -A2 -E 'Error|Fatal' "$LOG" >&2
    echo "Inform 6 failed: $OUT not updated" >&2
    exit 1
fi

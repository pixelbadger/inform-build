#!/bin/sh
# Smoke-test the built games in a pseudo-terminal: each script types some
# commands and keys into glulxe-ansi, then checks the screen text at marks.
# usage: scripts/smoke-test.sh   (after 'make')
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
PTYRUN="python3 -I ansiglk/tools/ptyrun.py"
SHOT="python3 -I ansiglk/tools/ansishot.py"
fails=0

# expect CAPTURE MARK TEXT: the screen at MARK contains TEXT.
expect() {
    $SHOT "$OUT/$1.cap" 100 30 "$OUT/$1-$2" "$2" >/dev/null
    if grep -qF -- "$3" "$OUT/$1-$2.txt"; then
        echo "  ok    $1 @ $2: $3"
    else
        echo "  FAIL  $1 @ $2: expected \"$3\"; screen was:"
        grep -v '^$' "$OUT/$1-$2.txt" | sed 's/^/        | /'
        fails=$((fails + 1))
    fi
}

run() {   # name story steps...
    name=$1 story=$2
    shift 2
    $PTYRUN --cols 100 --rows 30 --out "$OUT/$name.cap" "$@" \
        -- ansiglk/glulxe-ansi "$story" >/dev/null
}

echo "Glk Probe"
run probe build/GlkProbe.ulx --step w1500 --step mdone --step kq --step w300
expect probe done "RGB:"

echo "Amiga menu, Boing, Invaders, Brass Halls"
run amiga build/Boing.ulx \
    --step w800 --step 'kswitch on amiga\r' --step w500 --step mmenu \
    --step k1 --step w1500 --step mboing --step kq --step w500 --step mboingq \
    --step 'kinvaders\r' --step w1500 --step minv --step 'k ' --step w300 \
    --step kq --step w500 --step minvq \
    --step 'kbrass\r' --step w2500 --step mbrass --step 'k\x1b[A' --step w300 \
    --step 'k ' --step w300 --step mfired --step kq --step w500 --step mbrassq
expect amiga menu "3. Brass Halls"
expect amiga boingq ">"
expect amiga inv "INVADERS  Score"
expect amiga invq "You quit INVADERS"
expect amiga brass "BRASS HALLS  F1"
expect amiga fired "Rivets 19"
expect amiga brassq "You power down BRASS HALLS"

if [ "$fails" -ne 0 ]; then
    echo "$fails check(s) failed"
    exit 1
fi
echo "all checks passed"

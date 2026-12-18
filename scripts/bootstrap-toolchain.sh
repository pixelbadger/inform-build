#!/bin/sh
# Fetch and build the Inform toolchain this repository uses, next to it:
#   inweb  (literate-programming tool that builds the others)
#   intest (Inform's test runner)
#   inform (inform7, inform6, and the Glulxe source AnsiGlk compiles)
#
# usage: scripts/bootstrap-toolchain.sh [fetch|build|all]   (default: all)
#   fetch  clone any missing checkout at its pinned tag
#   build  run each project's own first-build script
#
# Existing checkouts are left alone (their tag is checked and reported).
# Needs git, make, a C compiler and about 700 MB of disk.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

INWEB_TAG=v7.2.0
INTEST_TAG=v2.1.0
INFORM_TAG=v10.1.2

case "$(uname -s)" in
    Linux) PLATFORM=linux ;;
    Darwin) PLATFORM=macos ;;
    *) PLATFORM=unix ;;
esac

fetch_one() {   # dir tag
    if [ -d "$1/.git" ]; then
        have=$(git -C "$1" describe --tags --exact-match 2>/dev/null || echo "untagged")
        [ "$have" = "$2" ] || echo "warning: $1 is at $have, expected $2" >&2
        echo "($1 already present at $have)"
    else
        echo "(cloning $1 at $2)"
        git clone --depth 1 --branch "$2" "https://github.com/ganelson/$1.git" "$1"
    fi
}

fetch() {
    fetch_one inweb "$INWEB_TAG"
    fetch_one intest "$INTEST_TAG"
    fetch_one inform "$INFORM_TAG"
}

build() {
    # The first-build scripts expect to run from the folder holding all three.
    [ -x inweb/Tangled/inweb ] || bash inweb/scripts/first.sh "$PLATFORM"
    [ -x intest/Tangled/intest ] || bash intest/scripts/first.sh
    if [ ! -x inform/inform7/Tangled/inform7 ] || [ ! -x inform/inform6/Tangled/inform6 ]; then
        # Steps 1-3 of inform/scripts/first.sh. Its step 4 builds test
        # interpreters this repository doesn't use (AnsiGlk compiles its own
        # Glulxe), so it is skipped.
        (cd inform &&
         ../inweb/Tangled/inweb -prototype scripts/inform.mkscript -makefile makefile &&
         make makers &&
         make force)
    fi
    echo "(toolchain ready: inform/inform7/Tangled/inform7, inform/inform6/Tangled/inform6)"
}

case "${1:-all}" in
    fetch) fetch ;;
    build) build ;;
    all) fetch; build ;;
    *) echo "usage: $0 [fetch|build|all]" >&2; exit 2 ;;
esac

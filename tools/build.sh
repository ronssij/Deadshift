#!/bin/sh
# Builds Deadshift for macOS and Windows into the current version's folder:
#   build/Build v<V>/deadshift-v<V>-<timestamp>-mac.zip
#   build/Build v<V>/deadshift-v<V>-<timestamp>-mac.dmg       (drag to Applications)
#   build/Build v<V>/deadshift-v<V>-<timestamp>-windows.zip   (Deadshift.exe inside)
# Every build of a version goes in the same folder, told apart by its Unix timestamp (seconds).
# VERSION changes only on a release; bump it by hand when one ships.
# Needs Godot 4.8 and its export templates (Editor > Manage Export Templates).
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mkdir -p build
touch build/.gdignore  # keep Godot from importing the builds
VERSION=1
STAMP=$(date +%s)
DIR="build/Build v$VERSION"
NAME="deadshift-v$VERSION-$STAMP"
mkdir -p "$DIR"
# the game compares this number with the latest GitHub release (scripts/updates.gd); only builds carry it
trap 'rm -f build_number.txt' EXIT
echo "$STAMP" > build_number.txt
"$GODOT" --headless --export-release "macOS" "$DIR/$NAME-mac.zip"
./tools/make_dmg.sh "$DIR/$NAME-mac.zip"
# Windows: export the .exe into a temp folder, then zip it
mkdir -p "$DIR/$NAME-windows"
"$GODOT" --headless --export-release "Windows Desktop" "$DIR/$NAME-windows/Deadshift.exe"
(cd "$DIR/$NAME-windows" && zip -q -9 "../$NAME-windows.zip" Deadshift.exe)
rm -rf "$DIR/$NAME-windows"
ls -lh "$DIR"

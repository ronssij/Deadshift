#!/bin/sh
# Turns a Mac build zip into a .dmg next to it: open it, drag Deadshift onto Applications.
#   ./tools/make_dmg.sh "build/Build v1/deadshift-v1-<timestamp>-mac.zip"
# Called by build.sh. Uses only macOS's own hdiutil and ditto.
set -e
ZIP="$1"
[ -f "$ZIP" ] || { echo "usage: $0 <mac build .zip>" >&2; exit 1; }
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto -x -k "$ZIP" "$STAGE"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname "Deadshift" -srcfolder "$STAGE" -fs HFS+ -format UDZO "${ZIP%.zip}.dmg"

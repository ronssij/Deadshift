#!/bin/sh
# Builds a test copy of Deadshift for an Android phone:
#   build/Build v<V>/deadshift-v<V>-<timestamp>-android-test.apk
# It is a debug build for trying on your own phone, not for the store or for players.
# Needs Godot 4.8 with its export templates, and the Java and Android SDK paths in the editor's settings (Export > Android).
#   put it on a phone with USB debugging on:  adb -s <phone> install -r <the .apk>
set -e
cd "$(dirname "$0")/.."
VERSION=1
STAMP=$(date +%s)
DIR="build/Build v$VERSION"
OUT="$DIR/deadshift-v$VERSION-$STAMP-android-test.apk"
mkdir -p "$DIR"
touch build/.gdignore
SHORT="$(./tools/version.sh $VERSION) Beta"
trap 'rm -f build_number.txt; [ ! -f export_presets.cfg.bak ] || mv export_presets.cfg.bak export_presets.cfg' EXIT
printf '%s\n%s\n' "$STAMP" "$SHORT" > build_number.txt
# Android's own app info shows the version too, and a newer number installs over an older one; put back afterwards
sed -i.bak -e "s|^version/code=.*|version/code=$STAMP|" -e "s|^version/name=.*|version/name=\"$SHORT\"|" export_presets.cfg
"${GODOT:-godot}" --headless --export-debug "Android" "$OUT"
ls -lh "$OUT"

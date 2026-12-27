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
# the version players see in Settings: what the changelog adds up to, then the commits since the last release
git fetch -q --tags origin || echo "Offline: counting from the releases this copy knows."
last=$(git tag -l "v$VERSION-*" | sort | tail -1)
[ -z "$last" ] || grep -q "^## \[$last\]" CHANGELOG.md || { echo "CHANGELOG.md has no section for $last: move its lines out of [Unreleased] first." >&2; exit 1; }
SHORT="$(./tools/version.sh $VERSION).$(git rev-list --count "${last:+$last..}HEAD") Beta"  # Beta until the game is finished; the title screen has the tag too (_draw_beta in scripts/main.gd)
echo "Deadshift $SHORT, build $STAMP"
[ -z "$GITHUB_ENV" ] || echo "SHORT=$SHORT" >> "$GITHUB_ENV"  # for the release's title
# the game compares the number with the latest GitHub release and shows the version (scripts/updates.gd); only builds carry these
trap 'rm -f build_number.txt' EXIT
printf '%s\n%s\n' "$STAMP" "$SHORT" > build_number.txt
"$GODOT" --headless --export-release "macOS" "$DIR/$NAME-mac.zip"
./tools/make_dmg.sh "$DIR/$NAME-mac.zip"
# Windows: export the .exe into a temp folder, then zip it
mkdir -p "$DIR/$NAME-windows"
"$GODOT" --headless --export-release "Windows Desktop" "$DIR/$NAME-windows/Deadshift.exe"
(cd "$DIR/$NAME-windows" && zip -q -9 "../$NAME-windows.zip" Deadshift.exe)
rm -rf "$DIR/$NAME-windows"
ls -lh "$DIR"

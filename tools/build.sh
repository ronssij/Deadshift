#!/bin/sh
# Builds Deadshift for macOS and Windows, each build in its own folder:
#   build/Build v<N>/deadshift-v<N>-<YYYY-MM-DD_HHMM>-mac.zip
#   build/Build v<N>/deadshift-v<N>-<YYYY-MM-DD_HHMM>-windows.zip   (Deadshift.exe inside)
# The build number counts up by one each run (kept in build/BUILD_NUMBER, not in git).
# Needs Godot 4.8 and its export templates (Editor > Manage Export Templates).
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mkdir -p build
touch build/.gdignore  # keep Godot from importing the builds
N=$(( $(cat build/BUILD_NUMBER 2>/dev/null || echo 0) + 1 ))
STAMP=$(date +%Y-%m-%d_%H%M)
DIR="build/Build v$N"
NAME="deadshift-v$N-$STAMP"
mkdir -p "$DIR"
"$GODOT" --headless --export-release "macOS" "$DIR/$NAME-mac.zip"
# Windows: export the .exe into a temp folder, then zip it
mkdir -p "$DIR/$NAME-windows"
"$GODOT" --headless --export-release "Windows Desktop" "$DIR/$NAME-windows/Deadshift.exe"
(cd "$DIR/$NAME-windows" && zip -q -9 "../$NAME-windows.zip" Deadshift.exe)
rm -rf "$DIR/$NAME-windows"
echo "$N" > build/BUILD_NUMBER
ls -lh "$DIR"

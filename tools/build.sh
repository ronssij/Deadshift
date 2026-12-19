#!/bin/sh
# Builds Deadshift for macOS and Windows into build/, named by build number and date/time:
#   build/Deadshift-b<N>-<YYYY-MM-DD_HHMM>-mac.zip  and  ...-windows.zip (Deadshift.exe inside)
# The build number counts up by one each run (kept in build/BUILD_NUMBER, not in git).
# Needs Godot 4.8 and its export templates (Editor > Manage Export Templates).
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mkdir -p build
touch build/.gdignore  # keep Godot from importing the builds
N=$(( $(cat build/BUILD_NUMBER 2>/dev/null || echo 0) + 1 ))
STAMP=$(date +%Y-%m-%d_%H%M)
NAME="Deadshift-b$N-$STAMP"
"$GODOT" --headless --export-release "macOS" "build/$NAME-mac.zip"
# Windows: export the .exe into a temp folder, then zip it
mkdir -p "build/$NAME-windows"
"$GODOT" --headless --export-release "Windows Desktop" "build/$NAME-windows/Deadshift.exe"
(cd "build/$NAME-windows" && zip -q -9 "../$NAME-windows.zip" Deadshift.exe)
rm -rf "build/$NAME-windows"
echo "$N" > build/BUILD_NUMBER
ls -lh "build/$NAME"-*

#!/bin/sh
# Builds Deadshift for macOS and Windows into build/, named by build number and date/time:
#   build/Deadshift-b<N>-<YYYY-MM-DD_HHMM>-mac.zip  and  ...-windows.exe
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
"$GODOT" --headless --export-release "Windows Desktop" "build/$NAME-windows.exe"
echo "$N" > build/BUILD_NUMBER
ls -lh "build/$NAME"-*

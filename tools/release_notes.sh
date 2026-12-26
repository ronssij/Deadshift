#!/bin/sh
# Prints the GitHub release text for one build, with what's under [Unreleased] in CHANGELOG.md as what's new.
#   ./tools/release_notes.sh v<V>-<timestamp> [changelog]
set -e
[ -n "$1" ] || { echo "usage: $0 v<V>-<timestamp> [changelog]" >&2; exit 1; }
log=${2:-$(dirname "$0")/../CHANGELOG.md}
new=$(awk '/^## \[Unreleased\]/ { on = 1; next } /^## / || /^\[.*\]: / { on = 0 } on' "$log" | sed '/./,$!d')
printf '%s\n' "$new" | grep -q '^- ' || { echo "Nothing under [Unreleased] in $log: write what's new there first." >&2; exit 1; }
cat <<TEXT
Deadshift is an isometric pixel-art zombie survival game. Scavenge the town by day, defend your base by night.

This is an early build.

## New in this build

$new

## Download

- **Mac** (Apple silicon and Intel): \`deadshift-$1-mac.dmg\`
- **Windows**: \`deadshift-$1-windows.zip\`

## Opening it on a Mac

1. Open the \`.dmg\` and drag Deadshift onto Applications. If you have an older build, choose Replace; your saves stay.
2. Open Deadshift. macOS blocks it the first time, because this build is not notarized by Apple.
3. Go to System Settings > Privacy & Security and click **Open Anyway**.

## Opening it on Windows

Unzip the file and run \`Deadshift.exe\`. The build is not signed, so Windows may show a warning first. This Windows build has not been tested yet.
TEXT

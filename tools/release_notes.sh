#!/bin/sh
# Prints the GitHub release text for one build.
#   ./tools/release_notes.sh v<V>-<timestamp> "First new thing | Second new thing"
set -e
[ -n "$1" ] && [ -n "$2" ] || { echo "usage: $0 v<V>-<timestamp> \"new thing | new thing\"" >&2; exit 1; }
cat <<TEXT
Deadshift is an isometric pixel-art zombie survival game. Scavenge the town by day, defend your base by night.

This is an early build.

## New in this build

$(printf '%s\n' "$2" | tr '|' '\n' | sed -e 's/^ *//' -e 's/ *$//' -e '/^$/d' -e 's/^/- /')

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

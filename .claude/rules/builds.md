# Builds

- Build with `./tools/build.sh`. It exports macOS and Windows into `build/Build v<V>/` as `deadshift-v<V>-<timestamp>-mac.zip`, `-mac.dmg` and `-windows.zip` (the Windows `.exe` is always zipped).
- Installed Mac games update themselves from the release: keep the file name `deadshift-v<V>-<timestamp>-mac.dmg`, `Deadshift.app` at the top of the `.dmg`, and a "## New in this build" list in the release text (the game shows about the first 8 lines). `tools/release_notes.sh` makes that text from `[Unreleased]` in `CHANGELOG.md`, so put what matters most first.
- Name builds by Unix timestamp (seconds, `date +%s`), never by date and time, for example `deadshift-v1-1797746400-mac.zip`. The Mac and Windows files of one build share the same timestamp.
- Stay on version 1. Every build goes into `build/Build v1/`, told apart by its timestamp. Never create a new version folder or bump `VERSION` in `tools/build.sh` unless the user says to: the version goes up only when a release ships.
- Builds never carry local test data. Exported builds keep saves in their own folder (Application Support/Deadshift on macOS, %APPDATA%/Deadshift on Windows), apart from the Godot editor's test saves.
- When publishing a build on GitHub, tag the release `v<V>-<timestamp>` with that build's own timestamp and make it the latest. Installed games compare that number with theirs to show the update alert.
- The Release workflow on GitHub (`.github/workflows/release.yml`) builds and publishes the same way. Run it with Publish on only when the user asks for a release.

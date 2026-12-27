# Regenerating sprites

The art is drawn by code in `lookdev/index.html`. To re-export after changing it:

1. `python3 tools/export_server.py lookdev assets` (serves the look-dev page on http://127.0.0.1:8765 and saves POSTed files into `assets/`)
2. Open http://127.0.0.1:8765/index.html, wait for the town to draw, then paste `tools/export.js` into the browser console.
3. `godot --headless --import --path .` to re-import.
The server also serves `assets/` at `/assets/`, so the page can play the game's own sounds in the character sheets.

4. If the export wrote fewer props than before, delete the leftover `assets/props/p<N>.png` and `p<N>_sh.png` files past the new count.

The town layout is the `TOWN` table in `lookdev/index.html`: one place per block, `a|b` for two half-block places, `town` for a block filled with ordinary buildings (two rows fronting south with back yards between, side yards between houses, now and then an empty lot, plus a little yard clutter). Shop, police and fire halves get neighbours along the same street. Nothing may stand in the strip in front of a searchable building. `map.json` carries a `town` number; raise it in `tools/export.js` whenever the layout changes, so older saves stop restoring loot that now belongs to other buildings. `BURNING` in `scripts/main.gd` names the burning buildings and cars by their spot in the town, so check it too after a layout change (`tests/smoke_clicks.gd` fails if a spot is gone). Each supply spot carries its place's kind (`lk` in `props.json`, set by `lootK(...)`); quests and themed loot read it. The jail's spots use their own `jail` kind, not `police`.

Character sheets: 80x64 cells, anchor (40,42), rows S,SW,W,NW,N,NE,E,SE, one column per frame. Rook has three sets with the same moves: `hero`, `hero_vest` and `hero_riot` (`HERO_ARMOR` in the page). The people at the base are `folk0` to `folk5` (`FOLK` in the page) with only the moves they use (`FOLK_MOVES` in `tools/export.js`).

Scale: `WS` at the top of `tools/export.js` sets screen pixels per world unit for the town (the game reads it from `map.json`), `CS` the size of characters and the parked bike. The export also draws `chars/bike.png`.

## Title music and logo

- `python3 tools/make_music.py` synthesizes `assets/music/title.wav`, a 48 s seamless loop (drone, pad, music box, wind). No samples.
- `python3 tools/make_logo.py` draws `assets/ui/logo.png` from the game's own pixel font. `python3 tools/make_logo.py PAUSED paused.png` draws the pause menu's title the same way.
- `python3 tools/make_brand.py` makes `branding/` from the in-game logo: `logo.png` (transparent, 6x), `logo_card.png` (1920x1080 on dark) and `icon.png` (1024 app icon).

Re-import in Godot after running either (`godot --headless --import --path .`).

## Builds

- `./tools/build.sh` exports macOS and Windows into `build/Build v<V>/`, named `deadshift-v<V>-<timestamp>-mac.zip` (Unix timestamp) / `-mac.dmg` / `-windows.zip`. The `.dmg` is made from the Mac zip by `tools/make_dmg.sh`. `VERSION` in the script changes only on a release. Needs the Godot 4.8 export templates.
- **Release from GitHub**: Actions > Release > Run workflow (`.github/workflows/release.yml`, from `main` only). It runs the tests, builds with `tools/build.sh` on a Mac and publishes the `.dmg` and the Windows zip as the latest release, which shows the update alert to every player. What's new comes from `[Unreleased]` in `CHANGELOG.md` (`tools/release_notes.sh` turns it into the release text), so the run stops early if nothing is listed there. Afterwards, move those lines to the new build's own section. Untick **Publish** for a trial: the files stay on the run's page and nobody is alerted.

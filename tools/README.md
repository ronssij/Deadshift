# Regenerating sprites

The art is drawn by code in `lookdev/index.html`. To re-export after changing it:

1. `python3 tools/export_server.py lookdev assets` (serves the look-dev page on http://127.0.0.1:8765 and saves POSTed files into `assets/`)
2. Open http://127.0.0.1:8765/index.html, wait for the town to draw, then paste `tools/export.js` into the browser console.
3. `godot --headless --import --path .` to re-import.

Character sheets: 80x64 cells, anchor (40,42), rows S,SW,W,NW,N,NE,E,SE, one column per frame.

## Title music and logo

- `python3 tools/make_music.py` synthesizes `assets/music/title.wav`, a 48 s seamless loop (drone, pad, music box, wind). No samples.
- `python3 tools/make_logo.py` draws `assets/ui/logo.png` from the game's own pixel font.
- `python3 tools/make_brand.py` makes `branding/` from the in-game logo: `logo.png` (transparent, 6x), `logo_card.png` (1920x1080 on dark) and `icon.png` (1024 app icon).

Re-import in Godot after running either (`godot --headless --import --path .`).

## Builds

- `./tools/build.sh` exports macOS and Windows into `build/Build v<V>/`, named `deadshift-v<V>-<timestamp>-mac.zip` (Unix timestamp) / `-windows.zip`. `VERSION` in the script changes only on a release. Needs the Godot 4.8 export templates.

## Crawl sheet fix-up

- After re-exporting sprites, run `python3 tools/make_prone_ns.py`: it redraws the straight-up and straight-down rows of `hero_crawl.png` (the look-dev page draws those head-on, so they look like a standing figure).

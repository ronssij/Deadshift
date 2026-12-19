# Regenerating sprites

The art is drawn by code in `lookdev/index.html`. To re-export after changing it:

1. `python3 tools/export_server.py lookdev assets` (serves the look-dev page on http://127.0.0.1:8765 and saves POSTed files into `assets/`)
2. Open http://127.0.0.1:8765/index.html, wait for the town to draw, then paste `tools/export.js` into the browser console.
3. `godot --headless --import --path .` to re-import.

Character sheets: 80x64 cells, anchor (40,42), rows S,SW,W,NW,N,NE,E,SE, one column per frame.

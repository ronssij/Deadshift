# Town rebuild Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild the 6×6-block town with 10 building kinds and new landmarks (gas, shops, malls, parks, police, fire, city hall, schools, amusement park, jail), with themed loot.

**Architecture:** All art is drawn in `lookdev/index.html` (voxel primitives `Bx/Cp/Cy/El`, placed with `gp`, ground zones with `Z`). `tools/export.js` writes `assets/props/*` and `assets/ground.png`; `scripts/main.gd` reads `props.json` and builds collisions, cover, occluders, lights and loot from it.

**Tech Stack:** JS in the look-dev page (rendered in the built-in browser), Godot 4.8 GDScript.

**Spec:** `docs/superpowers/specs/2026-12-20-town-rebuild-design.md`

## Global Constraints

- Map size stays 2340; roads `AV`/`STR` unchanged; base at block (2,2) unchanged; edge haze stays.
- Fronts can only face y+ or x+ (use `swapXY` for x+).
- Wasteland look: every new prop gets weathered by the existing `weather()` pass; add rubble, burn, broken windows, dead plants.
- No names, logos or lookalikes from the TV series. Signs carry generic words or none.
- Changing gameplay numbers means updating `docs/TUNING-AND-BEHAVIOUR.md`.

## Review Focus

- Every loot spot must be reachable on foot from the base (no spot sealed inside a footprint or a walled yard). Pinned by the reachability check in Task 5.
- A walled place (jail, schools, amusement park) must leave a gap zombies and Rook can path through. Same check.
- Old saves: a save from the old map loads with fresh loot, not with the wrong spots searched. Pinned in Task 5.
- Bikes still export (`export.js` currently drops the `bike` field). Pinned in Task 1.
- Stale `assets/props/p*.png` beyond the new prop count must be deleted, or Godot imports dead files. Task 4.

---

### Task 1: Export carries bikes and loot kind

**Files:** Modify `tools/export.js`

**Interfaces:** Produces `props.json` fields `bike: 0|1|2` (2 = `by` set, turned) and `lk: string|null` (loot kind from `gp(..., {loot:1, lk:"police"})`).

- [ ] Add `bike:o.bike?(o.by?2:1):0, lk:o.lk||null` to the pushed prop.
- [ ] Add `town:2` to `map.json`.

### Task 2: New layout and 10 building kinds

**Files:** Modify `lookdev/index.html` (the block-placement section after `const ctr`, and the old row/landmark placements from `// north row` to the filler loop)

**Interfaces:** Produces builder functions `bungalow(w,r,s) twoStorey(w,r,s) rowHouses(w,r,s) apartmentBlock(w,s) officeTower(w,s) motel(w,s) church(w,s) diner(w,sign,s) garage(w,s) factory(w,s)`, each returning a prop list with its front on y+; a block table `TOWN` (6×6 of place keys) and `face(P,x,y)` that swaps to x+ when the nearest visible street is east.

- [ ] Remove the old hand-placed rows, hospital, hotel, courts, old parks, old malls and old gas placements; keep base, lamps, road wrecks, bikes, rubble/tree scatter, weather pass.
- [ ] Write the 10 builders and the `TOWN` table; fill ordinary blocks with 3–6 of the 10 kinds.
- [ ] Check: render the page in the built-in browser; the town draws with no console errors; screenshot.

### Task 3: Gas, shops, malls, parks

**Files:** Modify `lookdev/index.html`

**Interfaces:** `gasStation(v)` v=0..4, `shopKind(k)` k in `pharmacy|hardware|grocery|gun|liquor`, `bigMall(v)` v=0..1, `stripMall(v)` v=0..2, `park(v,big)` v=0..4. Loot kinds: `gas`, `pharmacy`, `hardware`, `grocery`, `gun`, `liquor`, `mall`.

- [ ] Draw and place them per `TOWN`; check in the browser; screenshot.

### Task 4: Civic places, then export

**Files:** Modify `lookdev/index.html`; regenerate `assets/`

**Interfaces:** `policeStation(v)`, `fireStation(v)`, `cityHall()`, `school(v)`, `amusementPark()`, `jail()`. Loot kinds `police`, `fire`, `school`, `civic`.

- [ ] Draw and place them; check; screenshot.
- [ ] Export: `python3 tools/export_server.py lookdev assets`, open the page, run `tools/export.js`; delete `assets/props/p<N>*.png` for N ≥ new prop count; `godot --headless --import --path .`.

### Task 5: Themed loot and old saves in the game

**Files:** Modify `scripts/main.gd` (`_build_props` loot append, `loot_items`, save/load), `docs/TUNING-AND-BEHAVIOUR.md`

**Interfaces:** loot entries gain `kind: String`; save writes `"town": map_info.get("town", 1)`.

- [ ] `loot_items(kind)` leans: police ×2 rounds and +shells chance; pharmacy/fire meds 80%; gas/garage/hardware ×2 scrap.
- [ ] Load: if the save's `town` differs from `map_info.town`, skip restoring `loot`.
- [ ] Check (temporary `tools/_dbg.gd`): every loot spot has an A* path from the base; loot kinds counted; a save with `town:1` loads with all loot unsearched. Back up and restore saves around it.

### Task 6: Docs, relaunch

- [ ] Update `docs/TUNING-AND-BEHAVIOUR.md` (loot leaning, places) and `tools/README.md` (export notes); relaunch the game.

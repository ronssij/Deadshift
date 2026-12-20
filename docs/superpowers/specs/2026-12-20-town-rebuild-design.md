# Town rebuild: more kinds of buildings

Approved by the user on 2026-12-20 ("go ahead").

## Intent

The town feels samey: the same few houses, shops and ruins fill most blocks. The user wants many more kinds of places, laid out "creatively, randomly", so the town is worth exploring. It must still read as a post-apocalyptic wasteland (ruined, abandoned, overgrown, dusty, burnt) and use nothing from the TV series that inspired the game.

## Goals

- Rebuild the whole 6×6-block town (map size unchanged, 2340 world units).
- New places, all drawn in code in `lookdev/index.html` like the existing art:
  - 10 kinds of ordinary building: bungalow, two-storey house, row houses, apartment block, office tower, motel, church, diner, garage, factory. A few colourways each; each turns its front to the nearest street it can show.
  - 5 gas station designs, 5 shops (pharmacy, hardware, grocery, gun shop, liquor), 5 malls (2 big with parking, 3 strip malls), 5 parks (2 big, 3 pocket parks).
  - 2 police stations, 2 fire stations, 1 city hall, 2 schools, 1 amusement park, 1 jail.
- Loot leans by place: police more ammo, pharmacy and fire station more meds, gas stations and garages more scrap.

## Non-goals

- No bigger map, no new roads, no enterable interiors.
- The base stays where it is (block 2,2) and unchanged.
- The hospital, hotel resort and basketball courts are removed (user chose "rebuild the town").

## Constraints

- Isometric view shows only the x+ and y+ faces of a prop. A building's front (door, signs) can only face one of those two sides; `swapXY` turns a y+ front into an x+ front. Lots on a block's north or west edge show their side or back wall.
- Every prop goes through the existing export (`tools/export_server.py` + `tools/export.js`), so collision rects, cover (`BUILDING_H`/`BUILDING_AREA`), occluders, lights and loot spots come out automatically.
- Old saves store loot as a list in map order. A save made on the old map must not mark the wrong spots as searched: saves carry a map id, and a mismatch resets the loot list (the rest of the save loads).
- Bikes, lamps, road wrecks and edge haze stay.

## Approaches

1. **Draw in lookdev code (chosen).** Same voxel-pixel look, same export, automatic collisions and loot.
2. Generated images. Rejected: the look would not match and nothing would get collisions or loot.
3. Bigger 9×9 map keeping the old town. Rejected by the user in favour of rebuilding.

## Layout

Blocks are (bx, by), 0..5. Full = the place takes the block; half blocks share with ordinary buildings. The placement is the builder's call, scattered so no two of a kind sit side by side; a fixed seed keeps it the same every run.

## Left to the builder

Exact block assignment, colourways, prop details, loot weights (written into `docs/TUNING-AND-BEHAVIOUR.md`).

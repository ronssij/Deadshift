# Backlog

Features that are built or started but switched off, and ideas for later.

## Fog of war (switched off)

Drifting dust haze over far parts of the map. Thick where Rook has never been, thinner where he has explored. Zombies out in the fog are hidden, and loot markers show only in explored areas. The fog darkens with the time of day and closes in at night.

- Code: `scripts/fog.gdshader` and the fog section of `scripts/main.gd`.
- Turn on: set `FOG_ON := true` in `scripts/main.gd`.
- Why it's off: it didn't feel right in play. Rethink the look and how much it hides before turning it back on.

## Drivable motorcycle and car (not started)

Bikes can already be ridden (get on / off with E or A). Next: the same for a motorcycle and a car.

- Motorcycle: faster than the bike but loud (engine noise draws zombies from far), needs fuel found while looting.
- Car: fastest, can run over walkers, very loud, takes damage, needs fuel and maybe a battery or keys.
- Reuse the bike pieces: a riding pose drawn together with the vehicle in `lookdev/index.html`, an 8-direction parked sheet, and `mount` / `dismount` in `scripts/main.gd`.

## Going inside the mall and stores (not started)

Rook can walk into the mall and the shops instead of only looting at the front door.

- Interiors: aisles, shelves, checkout counters, back rooms. Dark inside, so the flashlight matters (and gives Rook away).
- More and better loot inside, but zombies trapped indoors and tight spaces to fight in.
- Entering: walk through a door; the roof and the walls facing the camera fade out, or the view switches to a separate interior scene.
- The large mall gets several shops off one hall; small stores are a single room.

# Backlog

What is switched off, designed but not built, or still an idea. Quest ideas are in [docs/QUESTS-BACKLOG.md](docs/QUESTS-BACKLOG.md); what has been released is in [CHANGELOG.md](CHANGELOG.md).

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

## Finding more people (designed, not built)

Step 2 of [Survivors at the base](docs/superpowers/specs/2026-12-27-base-survivors-design.md). Step 1, living and working at the base, is in the game.

- **At the gate:** from day 2, with a free bed, a 35% chance at dusk that someone waits outside.
- **Hiding in buildings:** a 6% chance on going in, once a day at most and only with a free bed.

## Ideas (not designed yet)

- **New weapons:** fire axe, machete, molotov.
- **The unburied rise:** a body left too long comes back as a zombie.
- **An ending**, then an endless mode.
- **A guide for the first day.**
- **Night music.**
- **An Android version:** two people asked for it under the Facebook post.
- **Release:** an Apple Developer membership so macOS stops warning about the game, an itch.io page, and Steam.

## Done

- **Going inside the mall and stores:** in the game since the first public build, together with the hospital, police stations, schools, the jail and more.

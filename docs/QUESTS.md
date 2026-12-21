# Quests

The quests built into the game. Rules live in `scripts/quests.gd`; numbers and behaviour are in [TUNING-AND-BEHAVIOUR.md](TUNING-AND-BEHAVIOUR.md#quests). Quests 6 to 20 are not built yet: see [QUESTS-BACKLOG.md](QUESTS-BACKLOG.md).

## How quests work

- Each save slot gets all 5 quests in a random order. **First light** always comes first.
- Only one quest shows at a time, and only its next task. Tasks are done in order.
- Quests marked `[pool]` get a random task at the quest's level (see [Pool tasks](#pool-tasks)). Places marked "random" are picked from the town when the quest starts, a ring and an icon badge mark them on screen, the badge sits on the screen edge with the distance when they're off screen, and the minimap shows them as an amber diamond.
- Finishing a quest earns points: **easy 10, medium 25, hard 50**. For now points are only a score.
- If Rook dies, the current quest starts over at task 1 with the same targets. Finished quests and points are kept.
- If "get back before dark" or "survive the night" fails while Rook is alive, the game asks: **Load last saved** or **Restart quest**.

## The five quests

### 1. First light: easy, 10 points, 5 tasks
Always the first quest. A first look around town.
1. Go to the city hall.
2. Search 2 houses.
3. `[pool]`
4. Kill 3 walkers.
5. Get back to the base before dark.

### 2. Running on empty: easy, 10 points, 5 tasks
1. Ride a bike to a gas station (random).
2. Search a gas station.
3. `[pool]`
4. `[pool]`
5. Get back to the base before dark.

### 3. Medicine run: medium, 25 points, 6 tasks
1. Go to a fire station (random).
2. Search a pharmacy.
3. `[pool]`
4. Search a pharmacy or a fire station.
5. `[pool]`
6. Get back to the base before dark.

### 4. Hold the line: medium, 25 points, 6 tasks
1. Search a hardware store or a garage.
2. Carry 8 scrap.
3. Build 3 barricades.
4. `[pool]`
5. `[pool]`
6. Survive the night with the generator above half.

### 5. The armoury: hard, 50 points, 7 tasks
1. Reach a police station (random) without being chased.
2. Search a police station.
3. Search the jail.
4. Kill a riot zombie with the bat. Riot zombies only come out from night 2.
5. `[pool]`
6. `[pool]`
7. Survive the night.

## Pool tasks

A quest never draws a pool task of a type it already has, unless no other type is left.

| Task | Levels | Range |
|---|---|---|
| Go to a random place | easy, medium | 1 place |
| Ride a bike to a random place | easy, medium | 1 place |
| Search a random kind of place | easy, medium, hard | 1–3, never more than the town has |
| Kill walkers or crawlers | easy, medium, hard | 3–8 |
| Kill runners (night only) | easy, medium, hard | 2–4 |
| Kill bloaters (night only) | easy, medium, hard | 1–2 |
| Kill zombies with the bat, pistol or shotgun | medium, hard | 3–6 |
| Carry scrap or meds | easy, medium | 6–12 scrap, or 2 meds |
| Build barricades | medium, hard | 2–4 |
| Reach a random place without being chased | hard | 1 place |

Random places come from houses, gas stations, police and fire stations, pharmacies, garages, hardware stores, schools, cemeteries, grocery, gun and liquor stores, malls and parks, whichever the town has.

## Task rules

| Task | Done when |
|---|---|
| Go to | Rook is within 40 units of the marked spot. |
| Ride to | As above, while riding a bike. |
| Reach without being chased | Rook gets there with no zombie chasing him. If one chases him, he has to leave the spot, lose them and come back. |
| Search | Rook searches spots of that kind. If every spot of that kind is searched, the HUD says "restocks at dawn". |
| Kill | That type of zombie dies. Any weapon counts. |
| Kill with | The killing blow is from that weapon (pistol, shotgun, bat; explosions count as "blast"). |
| Carry | Rook is holding that much scrap or meds at once. |
| Build | Each barricade Rook builds counts (not ones rebuilt from a save). |
| Get back before dark | Rook reaches the inside of the base before night falls; it finishes the moment he is in. Still outside at dusk, the task fails. |
| Survive the night | Dawn comes. With "generator above half", the task fails if the generator ends the night below half (or, if it was already under half at dusk, below half of what it had). |

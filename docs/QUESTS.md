# Quests

The quests built into the game. Rules live in `scripts/quests.gd`; numbers and behaviour are in [TUNING-AND-BEHAVIOUR.md](TUNING-AND-BEHAVIOUR.md#quests). Ideas for later are in [QUESTS-BACKLOG.md](QUESTS-BACKLOG.md).

## How quests work

- Each save slot gets all 21 quests in a random order. **First light** always comes first. A slot started before some of them existed gets the missing ones at the end.
- Only one quest shows at a time, and only its next task. Tasks are done in order.
- Quests marked `[pool]` get a random task at the quest's level (see [Pool tasks](#pool-tasks)). Places marked "random" are picked from the town when the quest starts, a ring and an icon badge mark them on screen, the badge sits on the screen edge with the distance when they're off screen, and the minimap shows them as an amber diamond.
- Finishing a quest earns points: **easy 10, medium 25, hard 50**. The slot's difficulty multiplies them: Easy ×1, Normal ×1.5, Hard ×2 (the points listed below are the plain ones). Points are never spent: reaching 50, 100 and 200 opens the steel barricade, the spike strip and the floodlight for good.
- If Rook dies, the current quest starts over at task 1 with the same targets. Finished quests and points are kept.
- If "get back before dark" or "survive the night" fails while Rook is alive, the game asks: **Load last saved** or **Restart quest**.

## The quests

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
4. Search the hospital or a fire station.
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

### 6. Still inside: medium, 25 points, 6 tasks
1. Get inside the marked building: the hospital, a school, police station, grocery store, pharmacy, fire station or mall (random, one the town has).
2. Find the survivor hiding in its farthest room (E). The dead inside are kept at least 30 units from them.
3. Bring the survivor back to the base. They follow Rook (12 units behind, running to catch up), through doors and across town. They have 60 HP and the dead hurt them on contact; if they die, the task fails. Saves don't keep them: loading a save during this task puts them back in hiding.
4. `[pool]`
5. `[pool]`
6. Survive the night.

Once home, the survivor takes a free bed and lives at the base, or moves on at dawn when there is none (see "People at the base" in [TUNING-AND-BEHAVIOUR.md](TUNING-AND-BEHAVIOUR.md)).

### 7. Dead letters: easy, 10 points, 5 tasks
1. Go to a school (random).
2. Search a school.
3. `[pool]`
4. Kill 4 crawlers.
5. Get back to the base before dark.

### 8. Corner store: easy, 10 points, 5 tasks
1. Go to a grocery store (random).
2. Search a grocery store.
3. Search 2 houses.
4. `[pool]`
5. Get back to the base before dark.

### 9. Quiet streets: easy, 10 points, 5 tasks
1. Ride a bike to a park (random).
2. Kill 5 walkers with the bat.
3. `[pool]`
4. `[pool]`
5. Get back to the base before dark.

### 10. Last orders: medium, 25 points, 6 tasks
1. Reach the liquor store without being chased.
2. Search the liquor store.
3. `[pool]`
4. Kill 3 runners (night only).
5. `[pool]`
6. Get back to the base before dark.

### 11. Iron and stone: medium, 25 points, 6 tasks
1. Go to a cemetery (random).
2. Search a cemetery.
3. Kill a bloater (night, or inside the hospital).
4. `[pool]`
5. Build 2 barricades.
6. Survive the night.

### 12. Mall rats: medium, 25 points, 6 tasks
1. Go to a mall (random).
2. Search 2 malls.
3. Kill 6 walkers.
4. `[pool]`
5. `[pool]`
6. Get back to the base before dark.

### 13. Open season: medium, 25 points, 6 tasks
1. Search the gun shop.
2. Carry 2 meds.
3. Kill 4 zombies with the shotgun.
4. `[pool]`
5. `[pool]`
6. Survive the night.

### 14. Siren song: hard, 50 points, 7 tasks
1. Reach a fire station (random) without being chased.
2. Search a fire station.
3. Kill a screamer before it shrieks.
4. `[pool]`
5. `[pool]`
6. Build 3 barricades.
7. Survive the night.

### 15. Lockdown: hard, 50 points, 7 tasks
1. Reach the jail without being chased.
2. Search the jail.
3. Kill 2 riot zombies with the bat.
4. `[pool]`
5. `[pool]`
6. Carry 12 scrap.
7. Survive the night with the generator above half.

### 16. Long way round: hard, 50 points, 7 tasks
1. Ride a bike to the gas station farthest from the base.
2. Search a gas station.
3. Ride a bike to a police station (random).
4. Search a police station.
5. `[pool]`
6. `[pool]`
7. Get back to the base before dark.

### 17. The fair: medium, 25 points, 6 tasks
1. Go to the amusement park.
2. Search the amusement park.
3. `[pool]`
4. Kill 5 crawlers.
5. `[pool]`
6. Get back to the base before dark.

### 18. Town hall meeting: medium, 25 points, 6 tasks
1. Go to the city hall.
2. Search the city hall.
3. Search a school.
4. `[pool]`
5. `[pool]`
6. Survive the night.

### 19. Night shift: hard, 50 points, 7 tasks
1. Search a police station at dusk or later.
2. Kill 8 zombies at night.
3. Survive the night with the generator above half.
4. `[pool]`
5. `[pool]`
6. Build 4 barricades.
7. Survive another night.

### 20. Clean sweep: hard, 50 points, 7 tasks
1. Kill one of every kind of zombie: walker, crawler, runner, bloater, screamer and riot.
2. `[pool]`
3. `[pool]`
4. Search 3 houses.
5. Carry 2 meds.
6. Build 2 barricades.
7. Survive the night.

### 21. Last light: hard, 50 points, 7 tasks
1. Go to every police station in town, in any order.
2. Search the gun shop.
3. Kill a riot zombie with the shotgun.
4. `[pool]`
5. `[pool]`
6. `[pool]`
7. Survive the night with the generator above half.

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
| Rescue a survivor | medium, hard | 1 person, once a quest at most |

A rescue is one draw that makes three tasks: get inside the marked building (a hospital, school, police or fire station, grocery store, pharmacy or mall), find the survivor hiding in its farthest room, and bring them back to the base. So a quest with one is two tasks longer. It pays the same. It works like the rescue in "Still inside", and that quest never draws a second one.

Random places come from houses, gas stations, police and fire stations, pharmacies, garages, hardware stores, schools, cemeteries, grocery, gun and liquor stores, malls, parks and the amusement park, whichever the town has.

## Task rules

| Task | Done when |
|---|---|
| Go to | Rook is within 40 units of the marked spot. |
| Ride to | As above, while riding a bike. |
| Go to every | Rook has been within 40 units of each place of that kind. The marker shows the nearest one left. |
| Reach without being chased | Rook gets there with no zombie chasing him. If one chases him, he has to leave the spot, lose them and come back. |
| Search | Rook searches spots of that kind. If every spot of that kind is searched, the HUD says "restocks at dawn". |
| Kill | That type of zombie dies. Any weapon counts. |
| Kill at night | As above, but only kills made between nightfall and dawn count. |
| Kill before it shrieks | The screamer dies without ever having screamed. It screams when it is hunting Rook from under 100 units. |
| Kill one of each | One of every type dies. The HUD lists the ones left. |
| Search at dusk | As a search, but only in the last 3 minutes of daylight or at night. |
| Kill with | The killing blow is from that weapon (pistol, shotgun, bat; explosions count as "blast"). |
| Carry | Rook is holding that much scrap or meds at once. |
| Build | Each barricade Rook builds counts (not ones rebuilt from a save). |
| Get back before dark | Rook reaches the inside of the base before night falls; it finishes the moment he is in. Still outside at dusk, the task fails. |
| Survive the night | Dawn comes. With "generator above half", the task fails if the generator ends the night below half (or, if it was already under half at dusk, below half of what it had). |

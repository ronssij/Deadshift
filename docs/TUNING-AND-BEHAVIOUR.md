# Deadshift tuning and gameplay behaviour

How the game behaves and every tuning value (balance number) behind it, with where each lives in the code. Distances are in world units (Rook walks 40 units a second; one map cell is 8 units). Times are in seconds.

When you change a number in the code, change it here too.

## Gameplay behaviour

How the game plays, system by system. The numbers behind each rule are in the tables further down; this part says what happens and when.

### The run

- A run lives in one of three save slots. It starts on the morning of day 1 at the base, in the block beside the city-centre crossroads, with a pistol, a little scrap and one meds.
- Days and nights alternate. Rook scavenges the town by day and defends the base by night.
- The run ends when Rook dies or the generator at the heart of the base is destroyed. Either way the slot's save is deleted and "Try again" starts a fresh run in the same slot.
- The town ends in a wall of drifting dust: the haze thickens over the last stretch of the map and is solid past its edge, so the map border and the dead ends of the roads never show. Rook and the dead can't walk out into it.
- The game saves itself at every dawn. The player can also save from the pause menu at any time, and "Restart from last save" (with a confirmation) goes back to it.

### Difficulty

- Picking an empty slot on the home page asks how hard the game should be: **Easy**, **Normal** (chosen by default) or **Hard**. Back or Esc returns without starting.
- The choice belongs to the slot and survives death and "Try again". The slot's card on the home page shows it.
- **Switching.** The pause menu's Difficulty row changes it at any time (left/right, or a click on its arrows); Enter, A or a click on the rest of the row goes back to the game. Hits, senses, noise and the daytime crowd change at once; tonight's horde, the dead in the building Rook is in and caches already looked into stay as they were.
- A quest pays at the easiest level it was played on, so switching up just before the end earns nothing extra; the pause menu says so. Flipping through the levels in the menu doesn't count, and restarting a quest or starting the next one clears it.
- Normal is the plain game: every number in this file is the Normal one. Easy and Hard multiply some of them, listed under "Difficulty levels" below.
- Easy has fewer dead that hit softer and notice Rook later, and more supplies. Hard is the opposite. Zombie health and speed, day length and the 21 quests are the same in every level.
- Harder levels pay more quest points. Slots from before difficulty existed count as Normal; points they already had stay as they were.

### Day

- Messages show at the top centre, between the stat panel and the clock, wrapped to fit; inside a building they sit under its name.
- **Quest done.** Finishing a quest plays a 5-second celebration in the top centre, above Rook, without stopping play: "QUEST DONE!" springs in letter by letter with light rays and confetti, the points count up, a line praises the player by name (warmer for harder quests), then the next quest is named, or that every quest is done. A short, low guitar phrase plays with it (minor, ending warm: relief, not a party) (`main.gd` `_celebrate`, `CHEER_LEN`; `assets/sfx/quest.wav`).
- **Quest failed.** The sad twin of quest done, for a task that fails while Rook is alive. The game stands still, the screen darkens and ash falls; "QUEST FAILED" fades in and its letters sag, then the quest's name, a line for the player by name that depends on what was lost, and a reminder that earned points stay. After 2 seconds the two choices come up (**Load last saved**, **Restart quest**); input before that is ignored, so a click meant for a fight can't pick one. The same guitar plays a falling phrase that never resolves (`main.gd` `_draw_quest_fail`, `FAIL_CHOICE`, `FAIL_WORDS`; `assets/sfx/quest_fail.wav`).
- The day lasts 16 minutes. 20 seconds before dusk a message warns that night is coming. In the last 5 minutes of the day the player can jump straight to nightfall by holding N (D-pad left on the controller) for 0.8 seconds; a hint under the clock shows it. The night itself can't be skipped (`main.gd` `SKIP_LEN`, `SKIP_HOLD`).
- Zombies trickle in one at a time somewhere on the map, never near Rook and never inside the base, until a cap is reached. By day they are mostly walkers, with some crawlers.
- With nothing to chase, a zombie wanders: it picks a nearby open spot, shambles there, and picks another.
- The flashlight doesn't work in daylight. It comes on only in the last 20 seconds of dusk and at night.

### Night

- The night lasts 4 minutes. The horde for the night is set at dusk: a base size plus more for every day survived. Every type can appear (riot zombies from night 2), picked by spawn weight.
- The horde arrives in packs of 3 to 5 that gather in the dark 380 to 600 units from the base, out of Rook's sight. All packs arrive within the first half of the night.
- Night zombies are tougher and faster for every day survived.
- A night zombie that hasn't noticed Rook marches on the generator. One that has noticed him hunts him instead.
- Supply spots can't be searched at night.
- At dawn the night ends, any zombies still alive stay where they are, every supply spot restocks, and the game saves.

### Rook

- **Moving.** Click (or hold) to walk somewhere, or use WASD, the arrow keys or the left stick. Two keys at once (up and right, say) walk along the roads' diagonals; the stick goes exactly where it's pushed. Clicking a supply spot walks to it. Where the way is clear he goes in a straight line, in any direction, on foot and on the bike; otherwise he takes the shortest way round buildings and barricades. Walking is silent.
- **Running.** Running is fast and loud: every half second it makes a noise that draws nearby zombies. Running always stands Rook up; if he started running from a crouch or a crawl, he drops back to a crouch when he stops.
- **Stances.** Standing, crouched and crawling. Each step down is slower and harder to spot. While crouched or crawling, nothing Rook does is heard except gunfire. Attacking or reloading from a crawl brings him up to a crouch. Crawling, he faces all 8 directions, like walking. Straight up and straight down have their own pose, elbows and knees spread, so he doesn't look like he's standing.
- **Aiming.** Holding fire aims the equipped gun; Rook slows to a walk while aiming or busy. Rook starts selected, on keyboard and mouse as well as controller: while selected he turns to face the nearest zombie and aims at it, but only once it's close; farther ones aren't highlighted, and he faces the way he walks and aims with the mouse or crosshair. Clicking him (or R3) turns this off and on. With a controller, pushing the crosshair over a zombie locks onto it.
- **Flashlight.** Off by default, toggled by the player, and only usable when it's dark. A zombie caught in the beam sees Rook from far away; others notice the glow from a little further than usual.
- **Bike.** Rook can get on a bike next to him and ride much faster than he runs. Riding makes a little noise. Taking a hit knocks him off.
- **Healing.** Using meds restores some health, if he has any and isn't at full health.
- **Getting hurt.** Each zombie hit costs health by the zombie's type. At zero, Rook dies and the run ends.

### Touch controls

- The first finger on the screen shows a stick and buttons; on a phone they are there from the start. A key, the mouse or a controller hides them, and the next touch brings them back. They press the same actions as the keys and count as a controller for aiming, so all numbers in this document hold (`touch.gd`).
- **Stick:** appears where the thumb lands in the left 45% of the screen (30% while building). Pushed 38 units or more (`STICK_R`), Rook runs. **Duck:** tap crouches, hold for 0.4 seconds crawls.
- **Attack:** hold to use the weapon in hand; Rook aims at the nearest zombie by himself. Dragging more than 40 units off it and letting go picks the next zombie that way, up to 240 away.
- **Use** only shows where something can be used and says what: Search, Enter, Ride, Get off, Talk, Help, Bury or Bench.
- **Building:** dragging a finger moves the outline; Place, Turn and Done take the place of the fight buttons. Tapping the ground does nothing otherwise.
- **Bag:** a tap only picks an item; Use and Drop do the rest. The minimap hides and shows with a tap, holding the clock jumps to nightfall, two fingers zoom.
- **On a phone:** switching to another app pauses and saves, the Back button works like Esc, and the game doesn't look for updates (a store does that).
- Every button is at least 36 of the screen's 360 units. To try it on a computer, with the mouse as the finger: `DEADSHIFT_TOUCH=1 godot --path .`

### People at the base

- Somebody Rook rescues and brings home takes a free bed and stays, with a name and a look of their own. Without a free bed they rest until dawn and move on. The base starts with one bed; two more are made at the workbench.
- E next to somebody opens their job box. Jobs change by day only. **Guards** stand inside the gate and shoot at night. **Mechanics** repair at dawn, after quests have judged the night. **Scavengers** leave in the morning and return before dusk (or the moment Rook jumps to nightfall), leaving a sack by the beds; they may come back hurt, or never.
- At night, zombies that come close to somebody go for them before the generator. Noticing Rook still comes first. By day the dead leave the people at the base alone.
- At zero health they go down, and the dead lose interest. Rook holds E next to them to help, which uses one meds; the countdown waits while he helps. If nobody comes in time they die.
- Death is for good: they are taken out of the last save too, and nothing else in it changes. The body lies where they fell until Rook holds E next to it to bury them; then a grave with their name goes up by the west wall. Nothing happens if he leaves them. A scavenger who never returns leaves no body, so their cross goes up by itself. Somebody who dies outdoors on the way home can be buried where they fell; inside a building there is no body to bury. When Rook dies the run ends for everybody.
- A guard's kills count for "kill" tasks, but not for "kill with" a weapon.

### Weapons

- **Pistol.** Accurate to a long range, fast to fire, 12 rounds a magazine. Each shot is loud enough to draw zombies from far around.
- **Shotgun.** Found while searching. Fires a wide cone of pellets: devastating up close, weak far away. The loudest thing in the game.
- **Bat.** Hits zombies in an arc in front of Rook. Barely makes a sound, never runs out. Also the quick-swing button with any weapon.
- **Reloading** takes a moment and makes a small noise. An empty gun reloads by itself when there are spare rounds, but not while Rook crawls or runs. Swinging the bat breaks a reload off; it starts over after the swing.
- **Armor.** The scrap vest or the riot armor. It shows on Rook in every move and in the inventory until it's torn up, and as a blue bar under his health. Riot zombies take far less damage from bullets and pellets than from the bat.
- Weapons are switched with 1 / 2 / 3, Y on the controller, or from the inventory. A quick bar at the bottom centre always shows the three weapons (1 / 2 / 3) and meds (H) with their counts. The inventory (Tab / LB) opens as a panel over the right half of the screen and pauses the game: Rook, his three weapons (click to equip), HP and kills, then the bag grid; pointing at anything says what it is. Every bag slot can be picked with a click or the D-pad + A: meds heal, pistol rounds ready the pistol, shells ready the shotgun, scrap closes the inventory and starts building. The minimap and quick bar hide while it is open; the quick bar also hides while the game is paused.
- The bag has 15 slots. Pistol rounds stack 30 to a slot, shotgun shells 12, scrap 25, meds 3. The bigger backpack from the workbench adds 5. Taking loot takes only what fits; the rest stays in the cache (it stays marked) for a later trip. Only the first search of a cache counts for quests. A found shotgun takes no bag slot.
- **Dropping.** With the bag open, R (X on the controller) or a right click drops everything in one slot. It lands in a sack at Rook's feet, or on the nearest free ground if E already does something there; drops within 16 units go into the same sack. A sack opens like a supply spot, day or night, never counts as a search for quests, and stays until it's emptied, also in a building and in saves. Weapons can't be dropped. The bag also opens over a cache (Tab / LB) to make room for what's in it.

### Searching supplies

- Supply spots are spread through the town. Standing at one shows a loot window with exactly what's inside before searching.
- Holding search for a moment opens it: ammo, scrap, sometimes meds, and once Rook has the shotgun, sometimes shells. A box lists what is inside and the game stands still while the player picks: TAKE ALL, one kind at a time, or LEAVE THE REST. Opening it is what counts as the search, so quest markers skip caches opened that day. The shotgun itself turns up early, by the 7th search at the latest.
- Searching rattles every half second and thuds when it opens. How loud depends on what's inside: scrap and a shotgun are loud, ammo and shells rattle, meds barely make a sound. A ring and a QUIET / NOISY / LOUD tag on screen show how far it carried.
- A searched spot stays empty until the next dawn.
- What a spot holds depends on the place: police stations, the jail and the gun shop hold more rounds and shells; the hospital almost always holds meds; pharmacies and fire stations more often do; gas stations, garages, factories and the hardware store hold more scrap. Houses, shops, malls, schools, parks, cemeteries and the rest give the normal mix.
- A save made on an older town layout keeps the run but starts every supply spot unsearched, since the spots belong to different buildings now.

### Going inside buildings

- The hospital, pharmacies, the liquor store, the gun shop, the hardware store, grocery stores, police stations, fire stations, city hall, schools, malls and the jail can be entered. Their supplies are inside: E at the old supply spot walks in. Houses, gas stations, garages, parks and cemeteries stay outdoor spots.
- Inside is a cut-away floor plan: rooms split by low walls with doorways, furniture by kind (shelves, desks, lockers, beds and so on), dried blood. The same door always gives the same layout. Walking back out the front door (south wall) leaves.
- Inside is dark at any hour (`interior.ambient`). Rooms on the outer walls get dim daylight through windows by day. Each room has one of: a generator lamp, a dying fluorescent tube that cuts out in bursts, a fire barrel, or nothing (weights per kind in `interior.gd` `STYLES`). Walls block light, so the flashlight throws real shadows. The flashlight works indoors by day too.
- **Fires.** Six buildings and five cars around town burn all the time, with flames, a leaning smoke column and soot on the walls (`main.gd` `BURNING`). At night they light the street around them. They are scenery: the fire hurts nobody and draws no zombies, the burning buildings hold no supplies, and no quest goes there.
- The dead inside (counts and types per kind in `STYLES`, riot zombies in police stations and the jail, bloaters in the hospital's wards) stand asleep. They wake when Rook comes within 34 units (less crouched or crawling) or the beam lands on them, with a groan, a jolt and a "!". They don't wander or head for the base at night.
- Zombies chasing Rook lose him at the door and wait around outside it.
- Caches inside work like supply spots outside (same contents by kind, same bag rules). Emptying every cache in a building puts out its door marker. Caches restock and the dead come back at dawn. Leaving a building keeps what was searched and who was killed for the rest of that day.
- Saving inside saves Rook at the door, outside.

### Building

- In build mode (B, or RB with a controller) the player places one of three things, picked with 1 / 2 / 3, a click on the row above the quick bar, or D-pad right: a **barricade**, a **steel barricade** or a **spike strip**. Pressing B (RB) again rotates it, and so does T / D-left. Esc, or B on the controller, closes build mode. So does anything else Rook does except walking and running: attacking, reloading, E, meds, crouching, crawling, the flashlight, switching weapon with Y or opening the bag. The action still happens, and a build he was walking to is dropped. On a controller RT builds, so it doesn't close it. Rook walks to the spot and builds it there. While build mode is open, supply spots don't show their box and can't be searched.
- Each costs scrap. It can't overlap buildings, barricades or strips, and a barricade can't go on Rook.
- **Unlocks.** Quest points open the plated vest, the steel barricade, the spike strip and the floodlight for good. Points are never spent, and unlocks survive death; what was built goes with the run. The "Quest done" celebration names what a quest opened.
- **Spike strips** lie flat. Every half second each zombie on one takes damage and wears it down by one hit; on it they walk at half speed. They don't avoid it, and it doesn't turn them on Rook. It doesn't hurt him. Nearly worn out, it looks bent and bloody; then it breaks.
- Barricades block zombies and their paths. A zombie that walks into one stops and attacks it, hitting harder than it hits Rook. A destroyed barricade falls apart and frees the way.

### Zombies

Each zombie rethinks its target a few times a second, in this order:

1. **Sees Rook?** If he's within its sight distance, it starts chasing. Sight is longer at night and in a frenzy, shorter when Rook crouches or crawls. By day, crouching or crawling doesn't hide him from a zombie that's close.
2. **Chasing and lost him?** If Rook is further away than the escape distance, or dead, it stops chasing and walks to where it last saw him to search for a few seconds.
3. **Still chasing?** It follows Rook.
4. **Attacking a barricade?** It keeps at it while the barricade stands.
5. **Searching a spot?** It walks there; once there it sniffs around nearby and moves on.
6. **Night?** It marches on the generator.
7. **Otherwise** it wanders.

Other rules:

- **Hearing.** Every noise Rook makes has a radius. Any zombie inside it (not busy with a barricade) starts chasing him, wherever it was going.
- **Getting hit.** A hit zombie turns on Rook and staggers back a step, except riot zombies, which only stagger from very heavy hits.
- **Moving.** Zombies follow paths around buildings and barricades. Walkers speed up while chasing but stay slower than Rook's walk; every other type keeps its own pace.
- **Attacking.** Within reach of Rook, a barricade or the generator, a zombie swings, deals its damage partway through the swing if still in reach, then rests briefly before the next swing.
- **Groaning.** Zombies groan now and then, more often at night, and only when close enough to hear. Overlapping groans are capped so a horde doesn't drown out everything.
- **Dying.** A dead zombie stays on the ground for a few seconds, then fades away.

The types:

- **Walker:** the common one. Slow, speeds up on the chase.
- **Runner:** fast, sprinting in bursts with short pauses. Frail.
- **Crawler:** very slow, low and frail.
- **Bloater:** slow and tough. Bursts when killed, hurting Rook, zombies and barricades close by.
- **Riot:** slow and very tough, armoured against bullets and pellets. Not seen on the first night.
- **Screamer:** when it's chasing Rook and gets close, it shrieks every few seconds. Every zombie near it goes into a frenzy: faster, seeing Rook from much further, and all on the chase.

### The base

- The base is a fenced block holding the generator. Night zombies head for it; each hit costs it health, and at zero the run ends.
- The base is kept clear of day spawns, so it's the safe place to be by day.
- **Repairs.** The workbench has two tabs, GEAR and BASE (left / right or a click). BASE repairs the generator and mends every damaged barricade in and around the base for scrap, as far as the scrap goes. Neither works at night.
- **Floodlight.** Bought once per run on the BASE tab, it goes on the watchtower and lights the gateway from dusk to dawn. Rook aims at zombies standing in it from farther away than usual.

## Day and night

| Parameter | Value | Code |
|---|---|---|
| Day length | 960 s (16 min) | `main.gd` `DAY_LEN` |
| Night length | 240 s (4 min) | `main.gd` `NIGHT_LEN` |
| Dusk warning | 20 s before night | `main.gd` `_process` |
| A new run starts | morning of day 1 | `main.gd` |
| At dawn | supply spots restock, game autosaves | `main.gd` `_start_day` |

## Difficulty levels

Multipliers on the Normal numbers. Code: `main.gd` `DIFF`, read through `df()`; points in `quests.gd` `DIFF_POINTS`; saved as `diff` in the slot's quest file, with the current quest's paying level as `pay` (`quests.gd` `pays_at`).

| What | Easy | Normal | Hard | Applies to |
|---|---|---|---|---|
| Damage from zombies (`dmg`) | ×0.6 | ×1 | ×1.4 | hits and bloater blasts on Rook, hits on barricades |
| Damage to the generator (`core`) | ×0.6 | ×1 | ×1.3 | the generator keeps 500 health, each hit takes less or more |
| Number of zombies (`count`) | ×0.7 | ×1 | ×1.3 | daytime cap (15 / 22 / 29), night horde (17 / 24 / 31 on night 1), the dead inside buildings |
| Sight and hearing (`sense`) | ×0.8 | ×1 | ×1.2 | sight distance, close sight by day, waking indoors, every noise radius; not the flashlight beam, a scream's frenzy or the escape distance |
| Supplies (`loot`) | ×1.4 | ×1 | ×0.7 | rounds, scrap, shells and the chance of meds; not the shotgun |
| Quest points | ×1 | ×1.5 | ×2 | easy quest 10 / 15 / 20, medium 25 / 38 / 50, hard 50 / 75 / 100 |

These are first guesses and haven't been playtested yet.

## Rook (the hero)

| Parameter | Value | Code |
|---|---|---|
| Health | 100 | `hero.gd` `_ready` |
| Walk speed (standing / crouched / crawling) | 40 / 24 / 12 | `hero.gd` `STANCE_SPEED` |
| Walk speed while aiming or busy | at most 26 | `hero.gd` `tick` |
| Run speed | 62 | `hero.gd` `tick` |
| Bike speed | 80 (about 36 km/h; Rook sprints at 62) | `hero.gd` `BIKE_SPEED` |
| Meds heal | +40 health | `main.gd` `_use_meds` |
| Auto heal | 50% by default; the player picks off or 10% to 90% in steps of 10 (Settings > General; A / Enter switches it off, or on at 50%); at that health or less uses one med, at most one a second; leaves meds alone while the current task is to carry them (healing by hand still works) | `hero.gd` `tick`, `main.gd` `auto_heal`, `meds_wanted` |
| Scrap vest | 50 armor; takes the whole hit, after the difficulty's damage, until the armor is gone; only then does health drop | `hero.gd` `hurt`, `main.gd` `VEST_ARMOR` |
| Riot armor | 100 armor, works the same; worn instead of the vest from the moment it's found | `main.gd` `RIOT_ARMOR` |
| Starting supplies | 30 scrap, 1 meds, pistol with 12 + 36 rounds | `main.gd`, `hero.gd` |
| Turns to and highlights the nearest zombie within | 70 (keeps it to 85); one picked with the controller crosshair stays until 240 | `main.gd` `LOCK_RANGE`, `_update_lock` |
| How far zombies notice him (share of normal), standing / crouched / crawling | 1.0 / 0.6 / 0.35 | `hero.gd` `stealth()` |

## Weapons

| | Pistol | Shotgun | Bat |
|---|---|---|---|
| Damage | 20 per shot | 16 per pellet, 7 pellets | 35 |
| Range | 210 | 120 | 22 (in front) |
| Spread | none | ±0.26 rad cone | ±63° arc |
| Time between shots or swings | 0.22 | 0.85 | 0.55 |
| Magazine | 12 | 6 | — |
| Spare ammo | 36 at the start | 6 when found (plus 6 loaded) | — |
| Reload time | 1.2 | 1.2 | — |
| Noise radius | 130 | 220 | 35 |

Code: `hero.gd` (`MAG`, `FIRE_CD`, `RANGE`, `BULLET_DMG`, `MELEE_DMG`, `SG_MAG`, `_shotgun`, `_shoot`); the bat's hit test is `main.gd` `melee`. Riot zombies take 0.4× bullet and pellet damage.

## Zombies

| Type | Speed | Health | Damage | Spawn weight |
|---|---|---|---|---|
| Walker | 19 (30 while chasing) | 55 | 10 | 50 |
| Runner | 56, slows to 30% one second in three | 35 | 8 | 18 |
| Bloater | 12 | 120 | 15 | 8 |
| Riot | 18 | 160 | 15 | 8 (none on day 1) |
| Crawler | 9 | 30 | 7 | 10 |
| Screamer | 22 | 40 | 5 | 7 |

Code: `main.gd` `ZT`; spawn weights apply to the night horde (`_pick_type`, `_weight`).

| Behaviour | Value | Code |
|---|---|---|
| Damage to a barricade | 1.5× the type's damage | `zombie.gd` `_deal_damage` |
| Time between attacks | about 1.1 (0.6 swing + 0.5 rest) | `zombie.gd` `tick` |
| Bloater death blast | radius 30, 30 damage to Rook, zombies and barricades | `main.gd` `remove_zombie` |
| Screamer scream | when chasing Rook within 100, every 9 s at most | `zombie.gd` `tick` |
| Scream effect | zombies within 170 go into a frenzy for 7 s: 1.35× speed, see Rook from 400, chase him | `main.gd` `scream` |
| Night horde growth | +20% health and +6% speed per day after the first | `main.gd` `spawn_zombie` |

## Zombie perception (sight, hearing, escape)

| Parameter | Value | Code |
|---|---|---|
| Sight distance, day / night | 80 / 170, times Rook's stealth share | `zombie.gd` `_choose_target` |
| Close sight by day | 55: crouching or crawling doesn't hide Rook this close (at night it does) | `zombie.gd` `DAY_SIGHT` |
| Flashlight beam | a zombie in the beam within 300 sees Rook from 300; others see him from 1.15× as far | `zombie.gd` `_choose_target` |
| Escape distance, day / night | 190 / 250: a chaser further away than this loses Rook | `zombie.gd` `LOSE_DIST`, `LOSE_DIST_NIGHT` |
| After losing Rook | searches near where it last saw him for 8 s | `zombie.gd` `_choose_target` |
| Walker chase speed | 1.6× | `zombie.gd` `WALKER_CHASE` |
| How often a zombie rethinks its target | every 0.4 s | `zombie.gd` `tick` |

Any zombie within a noise's radius chases Rook. While Rook is crouched or crawling, none of his noises are heard except gunfire.

Pressed against a building wall, Rook is in cover: no zombie can see him, and any zombie already chasing him loses him and searches the spot instead. His noises are still heard, but zombies only come to the sound and sniff around; they never attack him while he stays against the wall, even right after he shoots one. Buildings also stop bullets: a shot ends at the first building wall in its path.

| Parameter | Value | Code |
|---|---|---|
| What counts as a building | solid prop at least 30 tall with a footprint of 1200 or more (not cars, lamps or fences) | `main.gd` `BUILDING_H`, `BUILDING_AREA` |
| Hugging distance | Rook within 6 units of a building wall | `main.gd` `HUG_DIST` |
| Searching a sound heard in cover | 8 s | `main.gd` `noise` |

| Noise | Radius | Code |
|---|---|---|
| Walking | silent | `hero.gd` |
| Running, every 0.5 s | 110 | `hero.gd` `tick` |
| Riding the bike, every 0.5 s | 30 | `hero.gd` |
| Bat swing | 35 | `hero.gd` |
| Reload | 40 | `hero.gd` `_start_reload` |
| Pistol shot | 130 | `hero.gd` `_shoot` |
| Shotgun shot | 220 | `hero.gd` `_shotgun` |
| Searching, every 0.5 s | (8 + 32 × loudness) × random 0.4 to 1.2 | `main.gd` `loot_rummage` |
| Opening a cache | 15 | `main.gd` `open_loot` |

## Spawning

| Parameter | Value | Code |
|---|---|---|
| Day | one zombie every 2 s while fewer than 22 are alive; 80% walkers, 20% crawlers | `main.gd` `_process` |
| Night horde size | 24 + 14 per day after the first | `main.gd` `_start_night` |
| Night packs | 3 to 5 from one edge, all spawned in the first half of the night | `main.gd` `_process` |

## People at the base

| Parameter | Value | Code |
|---|---|---|
| Beds | 1, up to 3; 40 scrap each | `folk.gd` `beds`, `MAX_BEDS`, `BED_COST` |
| Health | 60; a hit does the zombie type's damage times the difficulty (this also goes for somebody Rook is bringing home) | `survivor.gd` `init`, `hurt` |
| Guard | 12 damage every 4 s within 110, never misses, less against riot armor like bullets; night only (720 damage a night at most) | `survivor.gd` `SHOT_*` |
| Mechanic | at dawn 60 generator health and 100 barricade health in all | `folk.gd` `REPAIR`, `MEND` |
| Scavenger | leaves 30 s into the day (by half the day at the latest), back 3 min before night; 10 to 20 scrap, 60% for 4 to 8 rounds, 25% for 1 meds | `folk.gd` `come_back`, `LEAVE_AT`, `BACK_BEFORE` |
| Scavenger's risk, each trip | 5% never returns, 15% returns with 30 less health (never below 10) | `folk.gd` `LOST`, `HURT` |
| Zombies go for people | within 60, at night | `folk.gd` `PREY` |
| Down | 20 s to reach them, E held 2 s, 1 meds, back up with 30 health | `folk.gd` `DOWN_LEN`, `HELP_LEN`, `HEAL` |
| Burying | E held 3 s within 16 of the body, day or night; letting go starts over | `folk.gd` `BURY_LEN`, `body_near` |
| Rest | 30 health at dawn | `folk.gd` `HEAL` |

## Art scale and camera

| Parameter | Value | Code |
|---|---|---|
| Town scale | 1.3 screen pixels per world unit for buildings, props and ground (world units, speeds and ranges are unchanged) | `tools/export.js` `WS`, written to `map.json` `scale`, read as `main.gd` `WS` |
| Character scale | Rook, zombies and the parked bike drawn at 0.75 (Rook about 20 px tall, a house door about 27 px) | `tools/export.js` `CS` |
| Vehicle size | built to Rook's scale (about 8 units a metre): sedan 0.6, pickup 0.62, sports car 0.58, motorcycle 0.75, ambulance 0.7, bus and fire engine 0.85 of their drawn models | `lookdev/index.html` `scaleP` in each vehicle function |
| Camera follow | eases toward Rook at rate 8/s at full screen resolution; 2D pixel snapping is off, since snapping to the 640×390 grid made the map jump unevenly at crouch and crawl speeds | `main.gd` `_update_camera`, `cam_smooth`; `project.godot` |

## Map edge

| Parameter | Value | Code |
|---|---|---|
| Walk limit | nobody gets closer than 8 units to the map edge (loot sits right up to it) | `main.gd` `EDGE_WALK`, `walk_clamp` |
| Edge haze | starts 230 units inside the edge, solid 60 units past it | `main.gd` `EDGE_FOG`, `edge_fog.gdshader` `solid` |

## Supplies

| Parameter | Value | Code |
|---|---|---|
| Search range | 16 | `main.gd` `loot_near` |
| Search time | 1.5 s (day only) | `hero.gd` `tick` |
| One search gives | 6 to 18 rounds, 5 to 15 scrap, meds 30% of the time | `main.gd` `loot_items` |
| Shotgun | 20% a search, certain by the 7th search | `main.gd` `loot_items` |
| Shells (once you have the shotgun) | 2 to 6, half the time (90% at police and gun places) | `main.gd` `loot_items` |
| Riot armor (until you have it) | 15% a police supply spot, nowhere else; takes no bag slot | `main.gd` `RIOT_CHANCE` |
| Police station, jail, gun shop | rounds × 2 | `main.gd` `loot_items` |
| Pharmacy, fire station | meds 80% of the time | `main.gd` `loot_items` |
| Gas station, garage, factory, hardware store | scrap × 2 | `main.gd` `loot_items` |
| Loudness (0 to 1) | 0.03 × scrap + 0.01 × rounds + 0.025 × shells + 0.02 × meds + 0.3 for a shotgun | `main.gd` `loot_loudness` |

## Base

| Parameter | Value | Code |
|---|---|---|
| Generator health | 500; the run ends when it reaches 0 | `main.gd` `CORE_MAX`, `damage_core` |
| Workbench | within 28 of the generator, E (A) opens it; the game stands still while it's open | `main.gd` `BENCH_DIST`, `_bench_pick` |
| Scrap vest | 40 scrap; patching it gives 2 armor per scrap (25 scrap from empty), as far as the scrap goes | `main.gd` `VEST_COST`, `VEST_PATCH` |
| Reinforced vest | 60 scrap, once per run, needs the scrap vest; 50 to 65 armor. The added armor is whole, old damage stays | `main.gd` `VEST_UP` |
| Plated vest | 100 scrap, once per run, needs the reinforced vest and 25 quest points; 65 to 80 armor | `main.gd` `VEST_UP`, `UNLOCK` |
| Riot armor | can't be made or upgraded; patched like the vest (50 scrap from empty) | `main.gd` `_patch_cost` |
| Bigger backpack | 60 scrap, once per run; 5 more bag slots (15 to 20) | `main.gd` `PACK_COST`, `PACK_SLOTS` |
| Repair the generator | 1 scrap per 5 health (100 scrap from nothing), by day only | `main.gd` `REPAIR_HP` |
| Mend barricades | 1 scrap per 15 health, all damaged ones in the base or within 80 of it, by day only | `main.gd` `MEND_HP`, `_to_mend` |
| Unlocks (quest points) | plated vest 25, steel barricade 50, spike strip 100, floodlight 200; the same at every difficulty | `main.gd` `UNLOCK` |
| Barricade | 10 scrap, 150 health | `main.gd` `BUILDS` |
| Steel barricade | 25 scrap, 400 health, same footprint; counts for build tasks | `main.gd` `BUILDS` |
| Spike strip | 20 scrap, 40 × 16; 15 damage to each zombie on it every 0.5 s, half speed, breaks after 30 hits; its kills count for kill tasks but for no weapon; not a barricade for build tasks | `main.gd` `BUILDS`, `SPIKE_*` |
| Floodlight | 80 scrap, once per run; lights 90 around the gateway; Rook aims at zombies in it from 140 (70 elsewhere) | `main.gd` `FLOOD_*` |
| Drawing order by walls | next to a long thin prop (wall, fence, gate door; over 16 long, 6 or less thick; and built barricades) a character or a newly built barricade is drawn just behind it when on its far side and just in front when on its near side, so the end of a wall no longer draws over or under the wrong side | `main.gd` `sort_y`, `thin_props` |
| Seen-through outline | when a prop drawn in front of Rook or a zombie covers any of 15 points over the body (3 across, 5 down), a tinted outline is drawn above it (Rook teal, zombies red) | `main.gd` `_occluded` |
| Barricade placement | lamp posts, poles, trash, tires and crates (no side longer than 16) don't stop it; fences, walls and gate doors do; a blocked spot slides to the nearest free one up to 16 units away; the ghost shows where it will go, or turns red and says why (scrap, blocked, Rook in the way, barricade already there) | `main.gd` `_place_why`, `_free_spot`, `PLACE_CLUTTER`, `PLACE_SNAP` |
| Barricade size | 40 × 9 units footprint, about 1 m tall (8 units; a jersey barrier) | `main.gd` `_barricade_rect`, `lookdev/index.html` `jersey` |
| Walls and fences | corrugated walls and gate doors 20 units tall (about 2.5 m), chain-link fences 16 (about 2 m); they block movement, not sight | `lookdev/index.html` `wallSeg`, `gate`, `chain` |
| Gate | 80-unit gateway in the north wall; its two doors stand open on the gateway's edges and block like walls | `main.gd` `GATE_DOORS` |

## Saving and settings

| Parameter | Value | Code |
|---|---|---|
| Save slots | 3 (`user://save1.json` to `save3.json`) | `main.gd` `SLOTS` |
| Death | deletes that slot's save | `main.gd` `end_game` |
| Music | 0 to 10, can be switched off; default 7 | `main.gd` `music_level` |
| Sounds | 1 to 10, never off; default 8 | `main.gd` `sound_level` |
| Music level under play | −15 dB (−6 dB on the home page) | `main.gd` `MUSIC_GAME_DB`, `MUSIC_HOME_DB` |
| Profile (name, audio, minimap, update check, auto heal) | `user://profile.cfg` | `main.gd` `PROFILE_PATH` |
| Update check | on by default; at launch and every 30 minutes until it finds one, gives up after 10 s | `main.gd` `_check_update`, `UPDATE_EVERY`, `update_check` |

- **Version.** Settings shows it next to its title, for example `Version 1.8.0 Beta`, and the release's title has the same. It counts itself: version (`VERSION` in `tools/build.sh`), releases that added or changed something, releases since then with only fixes (both from `CHANGELOG.md`, by `tools/version.sh`). The build number tells two builds of one version apart. Run from the project it says `Version: dev`.
- When a built game opens, it asks GitHub for the latest release. If that release's number is higher than its own, the home page shows **NEW UPDATE AVAILABLE** above the logo; picking it offers the update.
- **While playing** it keeps asking. When a newer build comes out, a message says so, a small "Update available" stays above the corner hints, and the pause menu gets a **NEW UPDATE AVAILABLE** row. Picking that row saves the run first, then opens the update screen on the main menu ("Later" stays there; the run is in its slot). Where the game can't update itself, it opens the download page and the run stays paused.
- **On a Mac** the game updates itself (`scripts/updater.gd`): what's new and the size, then a progress bar with Cancel, then "Restart to finish". It downloads the release's `.dmg`, checks it against the fingerprint GitHub lists, unpacks the new app beside the old one and swaps them on restart. Until then the installed app isn't touched, and saves are never touched. It gives up after 30 s without a byte; on any trouble it says nothing was changed and offers the download page.
- **On Windows**, or when the app's folder can't be written to (opened straight from Downloads or from the `.dmg`), picking the notice opens the download page in the browser and the player installs it by hand.
- No internet or an odd reply shows nothing. The switch is in Settings > General. Runs from the project have no build number, so they never ask.
- The alert depends on the release tag: `v<V>-<timestamp>`, with the same timestamp as the build's files.

## Quests

Rules in `scripts/quests.gd`; wiring and HUD in `main.gd` (`_quest_*`, `_draw_quest`). Every quest: `docs/QUESTS.md`.

| What | Value | Where |
|---|---|---|
| Quests per slot | 21, dealt in random order; First light always first | `Quests.QUESTS`, `deal` |
| Tasks per quest | easy 5, medium 6, hard 7 (written tasks plus random pool tasks) | `QUESTS`, `POOL` |
| Points | easy 10, medium 25, hard 50, times the slot's difficulty (×1, ×1.5, ×2); never spent; they open base upgrades (see Base) | `Quests.POINTS`, `DIFF_POINTS` |
| Dusk (for "at dusk" tasks) | the last 180 s of daylight, and all night | `DUSK_LEN` |
| Same place | supply spots of one kind within 200 units count as one place for "go to every" | `Quests.SAME_PLACE` |
| Reach radius | 40 world units from the marked supply spot | `Quests.REACH` |
| Pool ranges | search 1–3 (never more than the town has), kill walkers or crawlers 3–8, runners 2–4, bloaters 1–2 (night-only types ask for fewer), kill with a weapon 3–6, carry scrap 6–12 or 2 meds, build 2–4 | `POOL`, `roll_task` |
| Survive with generator | fails if the generator ends the night below half, or below half of what it had at dusk if that was already under half | `event("dusk"/"dawn")` |

- Only the next task of the current quest shows and counts; doing a later task early does nothing.
- "Reach unseen" is spoiled while any zombie chases Rook; he must leave the spot, lose them and come back.
- Kills count by the weapon that dealt the last hit: pistol, shotgun, bat or blast.
- Riot zombies only appear from night 2, and runners, bloaters and riot zombies only at night; the task line says so.
- Only barricades Rook builds count for build tasks, not ones rebuilt from a save.
- A search task whose places are all searched says "restocks at dawn". A spot counts once a day; after dawn it counts again.
- Slots dealt before a quest existed get it added at the end of their order.
- The generator level at dusk is remembered whatever the current task, so a "survive" task that comes up mid-night is judged by it.
- The quest panel is as wide as the stat panel above it; a long task wraps and makes it taller.
- Quest progress lives in `user://quests<slot>.json` and survives death. Death restarts the current quest at task 1 with the same targets; finished quests and points stay.
- A run save also records which quest it was on, and its task and progress, so loading it puts the quest back there (only if that quest is still the current one). Nothing is saved while a failed task waits for an answer, and pause and inventory are closed then. Saves from before quests leave the quest as it is.
- "Get back before dark" fails if Rook is outside the base at dusk; a "survive" task can fail at dawn. Then a prompt offers **Load last saved** (greyed out with no save) or **Restart quest** (the run carries on).
- The HUD shows the quest, its task and progress, and the points under the survivor panel; the task's place (the marked place, the nearest spot still to search, the nearest unsearched cache for a carry task, or the base; kill tasks have no marker) gets a marker: on screen, a pulsing ring on the ground with a badge above it showing the task's icon (flag: go to, crate: search, skull: kill, scrap or meds: carry, shack: home, build or survive); off screen, the same badge sits on the screen edge with a notch toward the place and the distance under it (8 world units = 1 m, `M_UNITS`).
- Minimap, top right under the clock: about 40% of the map (`MINI_SPAN` 0.4) centred on Rook, showing streets, the base outline, the quest's place (held on the minimap's edge when outside it), what the camera shows and Rook. **M** (keyboard) or **Share** (controller) shows and hides it; the choice is kept in the profile. Clicking a place on it walks Rook there; a click inside a building stops him beside it. Slot cards on the home page show the slot's difficulty and points. Deleting a slot deletes its quests too.

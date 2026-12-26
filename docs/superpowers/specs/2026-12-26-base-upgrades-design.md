# Base upgrades and generator repair: design

Date: 2026-12-26. Status: approved and built.

## Intent

Make scrap and quest points matter. By day the player gathers scrap to put the base back together and make it stronger; finished quests open up better things to build. A bad night should hurt, not doom the run.

Today:

- The generator's health only ever goes down.
- The one thing to build is a barricade (10 scrap, 150 health). The base has one way in, an 80-unit gateway that two barricades close.
- The horde grows by 14 zombies a night on Normal (24, 38, 52...), and they get tougher too.
- Quest points are only a score.

## Goals

- Damage to the generator and barricades can be repaired.
- Three new things to build, each solving a different problem at the gate.
- Quest points unlock them, and unlocks survive death.
- Works on keyboard, mouse and controller.

## Non-goals (for now)

- Survivors living at the base, a longer generator health bar, gun turrets, moving or widening the walls.
- New zombie behaviour. Zombies treat the new builds the way they treat barricades today, and don't avoid spikes.

## Anti-goals

- **A base that plays itself.** Rook still has to fight every night.
- **Grind.** Fixing a bad night should take part of a day, not all of it.

## Approaches considered

1. **Points unlock, scrap builds (recommended).** Reaching a number of points opens an upgrade for good; scrap pays for it each run. Points are never spent, so the score keeps its meaning, and a death still leaves the player better off.
2. **Points are money.** Spent at the workbench. More choice, but the score shrinks when used, and a player can waste points and get stuck.
3. **Scrap only.** Simplest, but quests still lead nowhere.

## What the player can do

A search gives 11.7 scrap on average on Normal (measured over 2,000 rolls). "Searches" below uses that.

| What | Unlocks at | Cost | What it does |
|---|---|---|---|
| **Repair the generator** | from the start | 1 scrap per 5 health; 100 scrap (about 9 searches) from almost nothing | Fixes as much as the scrap allows. Daytime only. |
| **Mend barricades** | from the start | 1 scrap per 15 health, the same rate as building | Fixes every damaged barricade in and around the base, as far as the scrap goes. Daytime only. |
| **Steel barricade** | 50 points | 25 scrap (about 2 searches) | 400 health in the same space as a 150-health barricade. |
| **Spike strip** | 100 points | 20 scrap (about 2 searches) | A 40 × 16 strip on the ground. Every half second, each zombie on it takes 15 damage and is slowed to half speed. Breaks after 30 hits (450 damage, about 8 first-night walkers). Doesn't hurt Rook. |
| **Floodlight** | 200 points | 80 scrap (about 7 searches), once per run | A light on the watchtower, on at night, over the gateway. Rook spots and aims at zombies standing in it from 140 away, instead of 70. |

A quest pays 15 / 38 / 75 points on Normal (easy / medium / hard), so the steel barricade usually comes after two or three quests. All 21 quests pay 625 points on Easy, 938 on Normal and 1,250 on Hard, so everything can be unlocked at every level.

All numbers are first guesses, to be tuned after playing.

## How it works

### The workbench

It gets two tabs, **GEAR** (vest and backpack, as now) and **BASE**, switched with left / right or a click:

    +--------------------------------------+
    |        GEAR     [ BASE ]             |
    |  REPAIR THE GENERATOR      34 scrap  |
    |  Health 330 / 500.                   |
    |  MEND BARRICADES            8 scrap  |
    |  2 damaged.                          |
    |  FLOODLIGHT               200 pts    |
    |  Locked. You have 105 points.        |
    |  CLOSE                               |
    +--------------------------------------+

- At night the two repair rows are greyed out and say "Wait for daylight". This keeps "survive the night" quests honest.
- A locked row shows the points it needs and how many the player has.

### Build mode

- B (RB) works as now. A small row shows the three things to place: barricade, steel barricade, spike strip, with cost, and a lock on what isn't open yet.
- 1 / 2 / 3 or a click picks one; D-pad right moves to the next on a controller.
- The preview, snapping, rotating and "why not here" messages stay the same for all three.
- Spike strips can't overlap barricades or other strips. Zombies and Rook walk over them.

### Unlocking

- When a quest's points pass 50, 100 or 200, a line joins the "Quest done" celebration: "Unlocked: spike strip".
- Unlocks come straight from the points total, so nothing new is saved for them. Slots that already have the points get them at once.

### Quests

- Steel barricades count for "build barricades" tasks. Spike strips don't.
- A zombie killed by spikes counts for "kill" tasks, but not for "kill with the bat, pistol or shotgun".

### Death and saving

- What was built goes with the run, like barricades today. Unlocks stay with the slot.
- The save adds each barricade's kind, spike strips with the hits they have left, and the floodlight. Older saves load as before: their barricades are plain ones.

### Difficulty

- Costs and unlock points are the same at every level. Easy already finds more scrap, and Hard pays more points.

## Look

Drawn in `lookdev/index.html` like the rest and exported to `assets/`: a barricade of welded car doors and road signs, a strip of planks with nails and rebar, and a lamp rig wired to the watchtower. Rusty and improvised. A nearly worn-out strip looks bent and bloody.

## Testing

- **Automatic:** repair and mend cost and limits, no repair at night, each unlock on both sides of its limit, steel barricade health, spike damage, slowing and wear, spike kills in quests, floodlight aiming range, saving and loading, an old save, and all of it by keyboard, mouse and controller.
- **By eye:** pictures of the workbench, build mode and the gateway at night.
- **By playing:** whether nights 3 to 5 feel hard but fair. Only a person can judge that.
- `docs/TUNING-AND-BEHAVIOUR.md` and `docs/QUESTS-BACKLOG.md` are updated with it.

## Left to the builder

Exact art, sounds and wording, and where the build row sits on screen.

# Quests: design

Date: 2026-12-20. Status: ready for your review.

## Intent

Give the player something to go out into the town for by day. Quests send Rook to the town's named places (gas stations, pharmacies, police stations, cemeteries and so on), ask him to fight, search, build and survive, and pay out points. The player always knows exactly one next thing to do.

## What the user decided

- **5 quests for now**, room for 20 later.
- **At least 5 tasks per quest.**
- **Easy to hard.** Each quest has a difficulty level, and points by difficulty.
- **Random.** Every quest should feel random.
- **One quest visible.** The player only sees the quest they're on; the next appears when it's done.
- **Death keeps progress.** If Rook dies, completed quests (and their points) stay completed. Only the current quest restarts.
- **Shape:** written quests with random targets, combined with tasks drawn from a pool (see Approaches).

## Goals

- A quest chain that survives deaths, per save slot.
- Five written quests, each with a story backbone plus random filler tasks, so no two runs play the same.
- A HUD line that always says what to do next and how far along it is, plus a pointer to where.
- Points shown on the HUD and on the save slot.

## Non-goals (for now)

- Spending points. Points are a score only; spending them at the base (upgrades) is a later feature.
- Quest-giving characters, dialogue or cutscenes. Quests are announced by the HUD and a message.
- Quests 6 to 20. The system must make adding them cheap, but only 5 ship now.
- New map content. Quests use the places, zombies and actions that already exist.

## Anti-goals

- **Grind.** No task should be "kill 50" or "search 20". Tasks are short steps from place to place.
- **Unfair restarts.** A quest must be finishable in one to three in-game days, so losing it to a death doesn't throw away an evening.
- **Impossible tasks.** A task must never point at something that can't be done (an already searched spot with no other target, a zombie type that can't appear yet).
- **Show IP.** Quest names and text are original (see CLAUDE.md).

## Approaches considered

1. **Written quests, random targets.** Fixed, named task lists; random order, places and counts. Reads as real errands, easy to balance, but players learn the five shapes.
2. **Quests from a task pool.** Each quest draws 5 to 7 random tasks of its difficulty. Endless variety, cheap to extend, but reads as a random checklist.
3. **Combined (chosen).** Each quest has a written backbone of 3 to 4 story tasks with random targets, and its remaining 2 to 3 tasks come from the pool, matched to its difficulty. Keeps the story shape, varies every run, and quests 6 to 20 can be added by writing a backbone or adding pool tasks.

The user picked 3.

## How it plays

### Order and difficulty

- When a slot starts its first run, the 5 quests are dealt into an order: an easy quest always first, the rest shuffled.
- Every quest's tasks, targets and counts are rolled at the moment it becomes current, then kept fixed (saved) until it's completed. A death doesn't re-roll them.

| Level | Tasks | Points |
|---|---|---|
| Easy | 5 | 10 |
| Medium | 6 | 25 |
| Hard | 7 | 50 |

### Tasks

- Tasks are done **in order**, one at a time. The HUD shows the quest name, the current task, its progress and "Task 3 / 6". *(Builder's call made in the design: in-order keeps the one-thing-to-do rule and lets the pointer aim at one target.)*
- A task completes the moment its condition is met; the next one shows with a short sound and message.
- Pool tasks are slotted between backbone tasks, never after a task marked **last** (get home, survive the night).
- Progress only counts once its task is current: killing walkers during task 1 doesn't fill a later "kill 4 walkers".

### Task types

The same types serve backbones and the pool. Ranges are rolled per quest; the level column says which difficulties may draw it from the pool.

| Type | Done when | Target / count | Pool levels |
|---|---|---|---|
| Reach | Rook is within 40 of the place's supply spot | a random place of a kind | easy, medium |
| Reach unseen | Rook reaches the place without any zombie chasing him on the way. If one starts chasing, the task resets where he is: he must shake it off, then reach the place unseen *(builder's call)* | a random place of a kind | hard |
| Search | Rook finishes searching N supply spots of a kind | kind; N 1 to 3 | all |
| Kill | N zombies of a type die by Rook's hand | type; N 3 to 8 | all |
| Kill with | N zombies die to a given weapon | bat / pistol / shotgun; N 3 to 6 | medium, hard |
| Collect | Rook holds at least N scrap (or meds) | N scrap 6 to 12, or 2 meds | easy, medium |
| Build | N barricades are built | N 2 to 4 | medium, hard |
| Ride | Rook rides a bike to a place | a random place of a kind | easy, medium |
| Home before dusk | Rook is inside the base before night starts (last) | none | backbone only |
| Survive the night | dawn comes with Rook alive (last) | optional: generator above half | backbone only |

Kinds come from the supply spots' existing place kinds (police, pharmacy, fire, gas, garage, hardware, gun, grocery, liquor, cemetery, school and so on); "a house" means a supply spot with no kind. *(Builder's calls:)* the city hall is the one `civic` spot; the jail gets its own `jail` kind in the export (its loot themed like police), since today it shares `police`. "Search N of a kind" caps N at how many spots of that kind exist, since pharmacy, hardware, gun and liquor have only one each. Zombie types limited to those that can appear by then (no riot zombie before night 2; a riot kill task waits for night if needed).

### The five quests

Names and backbones; `[pool]` slots are drawn at random from the table above for that level.

1. **First light** (easy, always first): reach the city hall · search 2 houses · `[pool]` · kill 3 walkers · home before dusk.
2. **Running on empty** (easy): ride a bike to a gas station · search it · `[pool]` · `[pool]` · home before dusk.
3. **Medicine run** (medium): reach a fire station · search a pharmacy · `[pool]` · search a second pharmacy or fire station · `[pool]` · home before dusk.
4. **Hold the line** (medium): search a hardware store or garage · collect 8 scrap · build 3 barricades · `[pool]` · `[pool]` · survive the night with the generator above half.
5. **The armoury** (hard): reach a police station unseen · search it · search the jail · kill a riot zombie with the bat · `[pool]` · `[pool]` · survive the night.

### A task failed while Rook lives

Two tasks can fail without a death: **home before dusk** (night falls and Rook isn't in the base) and **survive the night with the generator above half** (dawn comes with it lower). **Reach unseen** never fails outright; a chase only resets it in place. *(User's decision:)* when a task fails, the game pauses and asks the player to choose:

- **Load last save.** Goes back to the last save (dawn, or a manual save) with the quest exactly as it was then, so the failed stretch is played again.
- **Restart quest.** The run carries on from where it is; the current quest goes back to task 1 with the same rolled tasks. *(Builder's call: the run itself isn't reset.)*

To make "load last save" restore the quest too, every run save also records the current quest's task index and progress; the quest file keeps the rest.

### Death and saving

- Quest state is kept **per slot in its own file** (e.g. `quests<N>.json`), apart from the run save, so it survives the run save being deleted on death.
- It holds: the dealt order, how many quests are done, total points, and the current quest's rolled tasks plus which task it's on.
- On death, the current quest goes back to task 1 with the same rolled tasks; completed quests and points stay.
- Deleting a slot from the home screen deletes its quest file too (a deleted slot is a fresh start). A slot with quest progress but no run save (died, then quit) can still be deleted. *(Builder's call.)*
- A death restarts the run from day 1 (no shotgun, little scrap, fresh supply spots). So a restarted task that needs a riot zombie waits for night 2 again; that's accepted.
- The quest file is written when a task or quest completes and whenever the game saves.

### On screen

- **HUD line**, top of the screen: quest name, difficulty, current task with progress, "Task n / N". Small, readable, hidden in menus.
- **Pointer**: when the task has a place, an arrow at the screen edge points to it while it's off screen, and a marker sits on it when it's on screen.
- **Messages**: "New quest: Medicine run" when one starts; "+25 points" when one completes; a different note when Rook dies mid-quest ("Medicine run starts over").
- **Points total** on the HUD next to scrap, meds and kills, and on the save slot card.
- **All done**: after quest 5, the HUD says the quests are done for now (until more are added).

## Constraints

- Godot 4.8, GDScript, the existing `scripts/main.gd` structure.
- Gameplay numbers (task ranges, points, radii) go in `docs/TUNING-AND-BEHAVIOUR.md`, per CLAUDE.md.
- Hooks already exist where tasks need them: kills (`kills += 1`), finished searches (`searches_done += 1`), barricade placed, bike mounted, night start / day start, game over.
- Quest data (backbones and pool) should live in data, not scattered code, so quests 6 to 20 are additions to a table.

## Left to the builder

- Where the quest code lives (a new script or a section in main.gd) and the exact file format.
- Exact HUD layout, pointer art and sounds, within the game's existing pixel style.
- How "reach unseen" detects a chase (any zombie in the chasing state is the expected rule).
- Tie-breaking when picking a random place: prefer one Rook can reach and, for search tasks, one not already searched today.

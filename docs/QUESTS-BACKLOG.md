# Quests backlog

Quests 6 to 20, not built yet. The first five ship with the quest system (`scripts/quests.gd`, design in `docs/superpowers/specs/2026-12-20-quests-design.md`).

Each entry is a written backbone in the same shape as the shipped quests. `[pool]` slots are drawn at random at the quest's level. Easy quests have 5 tasks, medium 6 and hard 7. Points are 10, 25 and 50.

**Adding one:** quests marked **ready** use only existing task types and places, so adding them means adding an entry to `QUESTS` in `scripts/quests.gd`. Quests marked **needs** depend on something the game doesn't have yet, which is named in the entry.

| # | Quest | Level | Backbone (targets random) | Status |
|---|---|---|---|---|
| 6 | Dead letters | easy | reach a school · search the school · `[pool]` · kill 4 crawlers · get home before dark | ready |
| 7 | Corner store | easy | reach a grocery store · search it · search 2 houses · `[pool]` · get home before dark | ready |
| 8 | Quiet streets | easy | ride a bike to a park · kill 5 walkers with the bat · `[pool]` · `[pool]` · get home before dark | ready |
| 9 | Last orders | medium | reach the liquor store unseen · search it · `[pool]` · kill 3 runners · `[pool]` · get home before dark | ready |
| 10 | Iron and stone | medium | reach a cemetery · search it · kill a bloater · `[pool]` · build 2 barricades · survive the night | ready |
| 11 | Mall rats | medium | reach a mall · search 2 malls · kill 6 walkers · `[pool]` · `[pool]` · get home before dark | ready |
| 12 | Open season | medium | search the gun shop · carry 2 meds · kill 4 zombies with the shotgun · `[pool]` · `[pool]` · survive the night | ready |
| 13 | Siren song | hard | reach a fire station unseen · search it · kill a screamer before it shrieks · `[pool]` · `[pool]` · build 3 barricades · survive the night | needs a "killed before it shrieked" event from the screamer |
| 14 | Lockdown | hard | reach the jail unseen · search the jail · kill 2 riot zombies with the bat · `[pool]` · `[pool]` · carry 12 scrap · survive the night with the generator above half | ready |
| 15 | Long way round | hard | ride to the farthest gas station · search it · ride to a police station · search it · `[pool]` · `[pool]` · get home before dark | needs "farthest from the base" target picking |
| 16 | The fair | medium | reach the amusement park · search it · `[pool]` · kill 5 crawlers · `[pool]` · get home before dark | needs the amusement park to have its own supply kind (`fair`) |
| 17 | Town hall meeting | medium | reach the city hall · search it · search a school · `[pool]` · `[pool]` · survive the night | ready |
| 18 | Night shift | hard | search a police station at dusk · kill 8 zombies at night · keep the generator above half · `[pool]` · `[pool]` · build 4 barricades · survive the night | needs "at dusk" and "at night" conditions on tasks |
| 19 | Clean sweep | hard | kill one of every zombie type · `[pool]` · `[pool]` · search 3 houses · carry 2 meds · build 2 barricades · survive the night | needs a "one of each type" kill task |
| 20 | Last light | hard | reach every police station · search the gun shop · kill a riot zombie with the shotgun · `[pool]` · `[pool]` · `[pool]` · survive the night with the generator above half | needs a "visit several places" reach task |

## Pool tasks to add later

- **Rescue:** walk a survivor back to the base. Needs survivor characters.
- **Clear a place:** kill every zombie within a radius of a place.
- **Light the way:** reach a place at night with the flashlight on.
- **No guns:** finish the rest of the quest using only the bat.

## Also later

- **Spending points** at the base (upgrades). The shipped design keeps points as a score only.

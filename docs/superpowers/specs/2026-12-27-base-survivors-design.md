# Survivors at the base: design

Date: 2026-12-27. Status: approved; step 1 built, step 2 not yet.

## Intent

Give the player people to protect, not only a generator. Bringing someone home should change the base: they work, they can be hurt, and when they die they are gone for good.

Today:

- A rescued survivor walks to the base and stands there. They do nothing, nothing can hurt them, and saves don't keep them.
- Rescues come from the quest "Still inside" and, now, from random tasks in medium and hard quests.

## Decided so far

- **Death is for good.** (User)
- **All three ways of finding people are combined:** quests, people hiding in buildings, and people at the gate. (User, from my proposal)
- Everything else here is my proposal.

## Goals

- Up to three people live at the base, each with a name, a look and a job.
- Each job helps with something the player already cares about: the night, repairs, supplies.
- Losing someone hurts, but never ends the run.
- Works on keyboard, mouse and controller.

## Non-goals (for now)

- Food, moods, levels, giving orders in a fight, romance, long talks, thieves and traitors.

## Anti-goals

- **A base that plays itself.** One guard must not be able to hold a night.
- **Babysitting.** People look after themselves. The player picks a job and gets on with the day.
- **Anyone from a TV show.** Names and looks are our own.

## Approaches considered

1. **Two steps (recommended).** First the people already rescued live and work at the base. Then the two new ways of finding them. Each step can be played and tuned by itself.
2. **All at once.** One bigger release, but if nights turn out too easy, it's harder to tell why.
3. **People only as bonuses in a menu.** Quick to build, but nobody to protect, which misses the point.

## Step 1: people live and work at the base

### Beds

- The base has one bed from the start. Two more can be made at the workbench for 40 scrap each.
- Someone brought home takes a free bed. With none free, they rest until dawn and move on, and the quest still counts.

### Jobs

Walk up to someone and press E (A) to see their name, health and job, and to change the job by day.

    +--------------------------------------+
    |  MARA              health 60 / 60    |
    |  > GUARD       shoots at the gate    |
    |    MECHANIC    repairs every dawn    |
    |    SCAVENGER   leaves in the morning |
    |  CLOSE                               |
    +--------------------------------------+

| Job | What they do | Limit |
|---|---|---|
| **Guard** | Shoots at zombies near the gate at night: 12 damage every 4 seconds, from 110 away | 720 damage in a whole night at the very most, about 13 first-night walkers of a horde of 24 |
| **Mechanic** | At dawn, repairs 60 generator health and mends 100 barricade health, for free | Saves about 19 scrap a day |
| **Scavenger** | Leaves in the morning and is back before dusk with 10 to 20 scrap, often some rounds, sometimes one meds | Less than two searches. Each trip has a 15% chance they come back hurt and a 5% chance they don't come back |

Before the first trip the game says that a scavenger may not return.

### Getting hurt

- Each has 60 health. Night zombies that come close to someone attack them. Mechanics and scavengers stay by the generator at night.
- At zero health they go down instead of dying. Rook has 20 seconds to reach them and hold E for 2 seconds, which uses one meds. Otherwise they die.
- They heal 30 health each night they get through.
- A marker on the screen's edge shows where someone is down.

### Death

- The body stays where they fell until Rook buries them (hold E for 3 seconds). Then a small grave with their name goes up by the fence and stays for the rest of the run. (Burying: user, after step 1 was built.)
- The death is written into the last save at once, so loading doesn't bring them back. Nothing else in that save changes.
- If Rook dies, the run ends for everyone, as it does today for what was built.

### Names and looks

About 20 first names of our own. Looks come from Rook's drawings with other hair and hats, clothes and skin tones, so no two people at the base look the same.

## Step 2: finding more people

- **At the gate.** From day 2, when a bed is free, there is a 35% chance at dusk that someone waits outside the gate. E lets them in or turns them away. Some arrive hurt. Anyone left waiting is gone after dark.
- **Hiding in buildings.** Going into a building has a 6% chance, once a day at most and only with a free bed, that someone is hiding there. They follow Rook home the way rescued survivors do.
- **Quests** keep working as they do now.

## Saving

The save adds each person (name, look, job, health, whether they're out scavenging), the number of beds and the graves. Older saves load with one empty bed.

## Difficulty

Zombie damage to people follows the slot's difficulty, like damage to Rook. Everything else is the same at every level.

## Testing

- **Automatic:** beds and their limit, each job, going down, help in time and too late, death written into the save, graves, saving and loading, an old save, and all panels by keyboard, mouse and controller. For step 2, how often people turn up, and never without a free bed.
- **By eye:** pictures of the people, the job panel, someone down, and a grave.
- **By playing:** whether nights with one, two and three guards are still hard. Only a person can judge that.

All numbers are first guesses, to be tuned after playing.

## Left to the builder

Exact art, sounds and wording, where people stand, and where the beds go.

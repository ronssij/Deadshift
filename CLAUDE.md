# Deadshift

Deadshift (this folder) is an original isometric pixel-art zombie survival game made in Godot 4: scavenge the town by day, defend the base at night. The art is drawn by code in `lookdev/index.html` and exported into `assets/` (see `tools/README.md`).

## Inspiration: tone and themes only

- Deadshift is heavily inspired by the TV series The Walking Dead, in tone and themes: a survivor group, a fortified base, other survivors as dangerous as the dead, makeshift weapons like a barbed-wire bat.
- Never use anything that belongs to the show: its name, character names, the bat's name, its logo, or characters that look like the show's. Keep such things unnamed or original. The game is meant for a Steam release.

## Look: post-apocalyptic wasteland

- Make the map, buildings, places and roads look like a post-apocalyptic wasteland as much as possible: ruined, abandoned, overgrown, dusty, burnt.

## Tuning numbers

- Gameplay numbers (speeds, damage, noise, sight, spawns, loot) and how the game behaves are written in `docs/TUNING-AND-BEHAVIOUR.md` (tuning and gameplay behaviour). When you change either in the code, update that file too.

## Changelog

- `CHANGELOG.md` follows Keep a Changelog 1.1.0. When a change is one players notice, add a line under `[Unreleased]` (Added, Changed, Deprecated, Removed, Fixed or Security), in plain words. The next release shows these lines to players.
- After a build is published, move those lines to a section named after its release tag, with its date, and update the links at the bottom.

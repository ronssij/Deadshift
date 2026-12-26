# Changelog

All notable changes to Deadshift are written here, newest first.

The format is based on [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/). Builds are not numbered with Semantic Versioning: each one is named `v<version>-<Unix timestamp>`, like its release on GitHub.

## [Unreleased]

### Added

- Repair the generator and mend barricades with scrap, by day, on the workbench's new BASE tab.
- Steel barricades, opened by 50 quest points: 400 health instead of 150.
- Spike strips, opened by 100 quest points: they hurt and slow zombies until they break.
- A floodlight on the watchtower, opened by 200 quest points: it lights the gateway at night, and Rook aims at zombies in it from farther away.
- "Quest done" says what a quest opened. Points are never spent, and what they open survives death.

### Changed

- Build mode lets you pick what to place: 1 / 2 / 3 or a click, or D-pad right on a controller.
- Pressing B (RB on a controller) again in build mode rotates what you're placing instead of closing it. Esc (B on a controller) closes build mode.
- Supply spots can't be searched while build mode is open.

### Fixed

- The quest marker no longer covers the supply box, the quick bar or the hints in the corner.

## [v1-1798264771] - 2026-12-26

### Added

- The Mac game can update itself from the home page, with a progress bar.

## [v1-1798263694] - 2026-12-26

### Added

- Auto heal: Rook uses a med by himself when his health gets low. It is on at 50%; change the level or switch it off in Settings > General. Meds a quest asks you to carry are left alone.
- A workbench by the base generator that turns scrap into gear: a scrap vest (40 scrap) that takes half of each hit until its 50 armor is gone, and a bigger backpack (60 scrap) with 5 more bag slots.

### Changed

- Searching a cache lets you take everything, one kind at a time, or leave the rest for later.

## [v1-1798177257] - 2026-12-25

### Added

- The home screen tells you when a newer build is out. Switch the check off in Settings > General.

### Fixed

- Changing your name no longer resets the music, sound and minimap settings.

## [v1-1798176483] - 2026-12-25

### Changed

- Deadshift's own logo replaces the engine's startup screen.

## [v1-1798091663] - 2026-12-24

First public build, for Mac and Windows.

### Added

- A ruined town to scavenge by day and a walled base to defend at night.
- Zombies that hunt by sight and by noise.
- 21 quests that earn points, with a marker and a minimap to find the way.
- Buildings to enter, some dark, with zombies inside and survivors to rescue.
- Easy, Normal and Hard difficulty levels.
- An inventory with limited bag space, a bike to ride, and barricades to build.
- Save slots, and keyboard, mouse and controller support.

[Unreleased]: https://github.com/ronssij/Deadshift/compare/v1-1798264771...HEAD
[v1-1798264771]: https://github.com/ronssij/Deadshift/releases/tag/v1-1798264771
[v1-1798263694]: https://github.com/ronssij/Deadshift/releases/tag/v1-1798263694
[v1-1798177257]: https://github.com/ronssij/Deadshift/releases/tag/v1-1798177257
[v1-1798176483]: https://github.com/ronssij/Deadshift/releases/tag/v1-1798176483
[v1-1798091663]: https://github.com/ronssij/Deadshift/releases/tag/v1-1798091663

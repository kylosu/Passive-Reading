# Changelog

<!-- Agent read route: read only the newest relevant release; locate older versions by searching `^## ` headings. -->

## 0.2.0 - 2026-12-29

### Added

- Added a sandbox option to read skill books for levels your character has already passed. It's off by default. Turn it on if you use a mod that rewards you for finishing those books, such as Exp Recovery. Your current XP bonus for the skill stays as it is.

### Fixed

- Fixed the pages read not going up on multiplayer servers when you hover over a skill book. This covers reading by hand too.

## 0.1.1 - 2026-12-29

### Changed

- Stopped reading seed packets. They skipped ahead of skill books and filled the screen with messages.

### Fixed

- Fixed reading speed for unhappy and drunk characters. They now slow down as much as they do when reading by hand.
- Fixed recipe magazines being read over and over while the Know All Recipes cheat is on.
- Fixed two likely problems on multiplayer servers: losing your place in a magazine, and reading the last page again after finishing a book by hand.

### Internal

- Grouped the code that depends on the game's `ISReadABook` action.

## 0.1.0 - 2026-12-29

### Added

- Added passive reading. While you're awake, your character reads the skill books and recipe magazines in their inventory and bags, one at a time.
- Added reading order by favourites. Star a book to switch to it. The old one keeps its place.
- Added messages over your character when they start or finish something, and at 25%, 50% and 75% of a skill book.
- Added sandbox options to turn passive reading on or off and set its speed. The default is 50% of normal reading speed.

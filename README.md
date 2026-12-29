# Passive Reading

Your character reads the skill books and recipe magazines they carry while you do other things. For Project Zomboid Build 42.

## Local installation

1. Use Project Zomboid 42.23.0 or later in the Build 42 series.
2. Copy the [PassiveReading](Contents/mods/PassiveReading) folder into `%USERPROFILE%\Zomboid\mods\`. Keep the `42` folder inside it.
3. Enable **Passive Reading** for your save.

## What gets read

Your character reads one item at a time from the inventory and the bags in it, whenever they're awake and not reading by hand, even in the dark. The order is:

1. Favourited items
2. Whatever they're already reading
3. Recipe magazines
4. The lowest-level skill book they can use
5. Skill books for levels they've already passed, if you turn that setting on

Books above their level are skipped. Novels, comics, newspapers and seed packets are never read this way, and characters with the Illiterate trait can't read this way.

## Settings

The **Passive Reading** page in the sandbox options has three settings:

| Setting | Default | Effect |
| --- | --- | --- |
| Read while doing other things | On | Turns the mod on or off |
| Reading speed (percent) | 50 | Speed compared with reading by hand, from 1 to 1000 |
| Read skill books below your level | Off | Also reads skill books for levels your character has already passed. Use it with mods that reward you for finishing them, such as Exp Recovery |

Reading time, level limits, traits, the slowdown from unhappiness or drink, and XP multipliers come from the game's own `ISReadABook` action, so mods that change its reading time affect this one too. In multiplayer, the server keeps each player's progress.

## License

Released under the **GNU General Public License v3.0**. See [`LICENSE`](LICENSE) for the complete terms.

Commercial use is allowed. Distributed modified versions must remain under GPLv3 and make corresponding source available as required by the license.

## Links

Support me on Ko-fi.

[![Support me on Ko-fi](https://img.shields.io/badge/Support_me_on_Ko--fi-72a4f2?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/I7L525WMJ6)

# Dungeons (`bun run dungeons`)

`tools/dungeons.ts` writes `modules/map/dungeons/data.lua` and the drawn maps' textures, `modules/map/dungeons/media/*.blp`. Its header details every source below; the tables to edit are in it (`ENCOUNTERS`, `PINS`, `MINIMAPS`) and in `tools/dungeons/` (`DRAWN` in `drawn.ts`, `SPOTS` in `spots.ts`).

## What it reads

- `encyclopedia/npcs.lua` and `encyclopedia/quests.lua`: run `bun run encyclopedia` first.
- The Forever client's tables: instances, encounters (bosses, in order), group finder levels.
- Cataclysm Classic's map tables, pinned at `CATACLYSM_BUILD` in `tools/dungeons.ts`.
- CMaNGOS's creature spawns (`CMANGOS_COMMIT`, `tools/cmangos.ts`).

## Where the maps come from

Forever's client has no dungeon maps (no dungeon `UiMap` rows: inside an instance the world map opens on the zone around the entrance, or on Azeroth). A dungeon gets the first of these it has:

1. Cataclysm Classic's map of it: its floors' tiles, drawn in game by file ID. Forever's client holds those files, their labels in the client's language (measured in game on the Deadmines and old Scholomance, build 1.60.1.71139), so no art ships.
2. Forever's own dungeons: Santiago Reyes' drawn maps, `DRAWN` in `tools/dungeons/drawn.ts`. His pictures, downloaded from his site by their hash, reduced to 1024 px and written to `modules/map/dungeons/media/`, a DXT1 BLP a level, on every run; a floor's `tiles` names it. A `.blp` no level names any more is deleted.
3. The others (Season of Discovery's): the client's own minimap of the instance, by file ID too. The tiles its map's WDT names (`tools/dungeons/minimap.ts`), cut to the crop `MINIMAPS` gives in `tools/dungeons.ts` (cells: left, top, right, bottom; a floor's `left` and `top`), chosen by eye on a preview.

- `MINIMAPS` keeps a crop for the dungeons with drawn maps too, should those have to go.
- A dungeon whose minimap shows nothing of it, only the ground above (underground: Karazhan Crypts), stays without a map.
- A level is named by the game where it has a name for it: a floor's `name` (a global string) or its `area`. Else by a string of ours, `label`: `map.dungeons.levels.<label>` in `modules/map/dungeons/locales.lua`, both languages, the name written on the map itself.

## Where the boss positions come from

- Computed from CMaNGOS's spawns, not Blizzard's. A boss whose floor can't be told has no pin.
- CMaNGOS has no spawns of Forever's own dungeons. On their drawn maps the bosses are where the Forever Dungeon Routes addon's default routes stop: `SPOTS` in `tools/dungeons/spots.ts`, DungeonEncounter ID to level, x, y across the picture. Placed by eye from videos by that addon's author: approximate, none checked in game.
- `PINS` in `tools/dungeons.ts` (NPC to floor, x, y) places a boss by hand and wins over both: use it for a boss without a pin, and to correct one seen wrong in game. Have the user check it in game.

## Other people's work

State these to the user whenever a change touches them; never work around them.

- The drawn maps are Santiago Reyes' ("Atlas de Azeroth: Forever", sreyesmaps.com), used as he allows addons to: credit him, leave his watermark and credits as they are, make no money from the maps (`modules/map/dungeons/media/CREDITS.txt`).
  - Never crop or retouch them. The generator only reduces them.
  - His watermark and his name stay as they are on the pictures. No credit line of ours over them.
  - They are not ours to relicense: all rights stay his, the addon's licence doesn't cover them. Keep `CREDITS.txt` beside them.
  - Before adding a dungeon's map or taking a newer version of one, check with the user that he still allows it.
- The spots are Checkov23's (the Forever Dungeon Routes addon, GPL-3.0), not ours.
  - Release them only with their author's agreement: ask the user whether it was given.
  - Emptying `SPOTS` takes them all out; the bosses stay listed, without a pin.
  - Before adding or refreshing any, check with the user that the author agreed, and name the commit they come from (`SPOTS_SOURCE` and the header of `spots.ts`).

## Adding a dungeon

1. `bun run dungeons`. An instance appears once one of its encounters has an NPC. Read the summary: `without a map`, `encounters left out`, `not placed`.
2. Encounters left out because no NPC bears their name: add them to `ENCOUNTERS` (encounter name, lower case, to its NPCs' names; an empty list skips an event without a boss). Forever's own NPCs must be in the encyclopedia first.
3. Its map, when Cataclysm Classic has none:
   - A drawn map exists: with the user's word that the artist allows it, take each level's picture address from the map's page on his site and add the instance to `DRAWN`: the hash in the address, the texture's name, and what names the level (`name`, `area` or `label`), in the order of the artist's own list. A `label` needs its strings.
   - A minimap crop, for a dungeon without a drawn map and as a fallback for one with:
     1. `bun run dungeons --preview <instance map ID>` writes `tools/.cache/dungeons/preview/<ID>.png`: the whole minimap under a grid (a magenta line a cell, a yellow one a tenth; the first cell is printed).
     2. Read the crop on the grid and add it to `MINIMAPS`.
     3. Run the preview again and check `<ID>.crop.png`, the crop alone.
4. Its bosses' places: on a drawn map, `SPOTS` (see Other people's work); else `PINS` for the ones `not placed`.
5. What players call it: add it to `modules/map/dungeons/aliases.lua`, written by hand.
6. `bun run dungeons`, compare (below), `bun run test`. Tell the user what to check in game: the map of each level, its name, the pins.

## What to compare after a run

Against the previous run's summary (SKILL.md, "Reviewing a regenerated diff"):

- Instances and how many have maps; bosses and how many are placed.
- The drawn maps: how many, their size.
- `without a map`: the instances with none.
- `not placed, their floor unknown`: `PINS` places them, checked in game.
- `encounters left out (no NPC of that name)`: `ENCOUNTERS` names the NPCs of the ones a name can't give.
- `git status modules/map/dungeons/media`: one `.blp` per level of `DRAWN`, and `CREDITS.txt`.

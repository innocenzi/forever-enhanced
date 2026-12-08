# Dungeons (`bun run dungeons`)

`tools/dungeons.ts` writes `modules/map/dungeons/data.lua` and the drawn maps' textures, `modules/map/dungeons/media/*.blp`. Its header details every source below; the tables to edit are in it (`ENCOUNTERS`, `PINS`, `BOSS_FLOORS`, `PICTURES`, `MINIMAPS`, `ARRIVAL_FLOORS`, `OPEN_AIR`) and in `tools/dungeons/` (`DRAWN` and `DRAWN_ARRIVALS` in `drawn.ts`, `SPOTS` in `spots.ts`, `EXTRA_ENTRANCES` in `entrances.ts`).

## What it reads

- `encyclopedia/npcs.lua` and `encyclopedia/quests.lua`: run `bun run encyclopedia` first.
- The Forever client's tables: instances, encounters (bosses, in order), group finder levels.
- Cataclysm Classic's map tables, pinned at `CATACLYSM_BUILD` in `tools/dungeons.ts`, and that build's models of the dungeons with several floors (`tools/dungeons/rooms.ts`), a few hundred files downloaded on the first run.
- EG Link's encounters (`EGLINK_COMMIT`, `tools/eglink.ts`): the bosses players' combat logs saw fought in each, and where pulls began.
- CMaNGOS's creature spawns (`CMANGOS_COMMIT`, `tools/cmangos.ts`).
- QuestieDB's dungeon entrances (`tools/dungeons/entrances.ts`): two files of the download the encyclopedia pins (`QUESTIEDB_COMMIT`), read as text, never run. The entrances QuestieDB's audit doesn't vouch for are left out, as the encyclopedia leaves them out (`UNVERIFIED_ENTRANCES`). A dungeon QuestieDB's list lacks gets its entrance from `EXTRA_ENTRANCES`, written by hand from guides, with where it was read (The Crystal Vale's: approximate).

## Where the maps come from

Forever's client has no dungeon maps (no dungeon `UiMap` rows: inside an instance the world map opens on the zone around the entrance, or on Azeroth). A dungeon gets the first of these it has:

1. Cataclysm Classic's map of it: its floors' tiles, drawn in game by file ID. Forever's client holds a file under each, its labels in the client's language (measured in game on the Deadmines, build 1.60.1.71139), so no art ships.
   - The file is retail's, not Cataclysm Classic's (the two builds' files, compared). For most floors the same picture, but for a boss's skull or a room's colour.
   - Where retail rebuilt the dungeon it is another dungeon's picture: Scholomance. `PICTURES` in `tools/dungeons.ts` names the tiles Forever's client holds the old picture under (retail's "Legacy of Scholomance").
   - Blackrock Spire's are the lower spire's alone, titled "Lower Blackrock Spire": the upper spire's bosses stand over the building's outline, and retail names no other tiles for the rooms Cataclysm Classic draws there (its Upper Blackrock Spire maps are the rebuilt dungeon's).
   - `bun run dungeons --preview <instance map ID>` writes its floors as Forever's client holds them, under their pins (`tools/.cache/dungeons/preview/<ID>-<floor>.png`; the pins' colours are printed). Look at them whenever a dungeon's floors or pins change: nothing else shows a wrong picture.
2. Forever's own dungeons: Santiago Reyes' drawn maps, `DRAWN` in `tools/dungeons/drawn.ts`. His pictures, downloaded from his site by their hash, reduced to 1024 px and written to `modules/map/dungeons/media/`, a DXT1 BLP a level, on every run; a floor's `tiles` names it. A `.blp` no level names any more is deleted.
3. The others (Season of Discovery's): the client's own minimap of the instance, by file ID too. The tiles its map's WDT names (`tools/dungeons/minimap.ts`), cut to the crop `MINIMAPS` gives in `tools/dungeons.ts` (cells: left, top, right, bottom; a floor's `left` and `top`), chosen by eye on a preview.

- `MINIMAPS` keeps a crop for the dungeons with drawn maps too, should those have to go.
- A dungeon whose minimap shows nothing of it, only the ground above (underground: Karazhan Crypts), stays without a map.
- A level is named by the game where it has a name for it: a floor's `name` (a global string) or its `area`. Else by a string of ours, `label`: `map.dungeons.levels.<label>` in `modules/map/dungeons/locales.lua`, both languages, the name written on the map itself.

## Where the boss positions come from

- Computed, not Blizzard's: where its encounter's pulls began (EG Link: the median of their x and of their y), else its spawn (CMaNGOS). The spawn stays first when the pull point is farther than `WANDER` (40 yards) from it: the boss walks before it's fought (a patrol, an event). The run lists those bosses and how many pins each source gave. A boss whose floor can't be told has no pin.
- A boss CMaNGOS doesn't spawn but summons (an event, a script, another creature: most of the bosses with an event) has for its spawn where its path ends (`creature_movement_template`: it walks to where it's fought, Nefarian from the sky outside his lair's map), else where it's summoned. Read from CMaNGOS's database (`collectSummons`: the `dbscripts_on_*` tables' command 10, `creature_ai_summons`), else from its core's C++ scripts (`SCRIPTED_SUMMONS` in `tools/dungeons.ts`: read by hand in github.com/cmangos/mangos-classic, each value with its file and constant). Its pull point stays first however far: a summoned boss comes to the players.
- A pull point has no height: it takes its spawn's. A boss without a spawn or a summon is placed only where one floor alone holds its pull point; the others are listed under `not placed, their floor unknown`, for `BOSS_FLOORS`.
- The floor, where several floors' rectangles hold the spawn: the one Cataclysm Classic gives the spawn's room to. The room is read in that build's model of the dungeon (`tools/dungeons/rooms.ts`: the group whose ground is under the spawn), never in Forever's, which numbers its rooms otherwise. Seen right on a preview (`--preview`, above): Shadowfang Keep's and Scholomance's bosses stand in the rooms bearing their skulls.
- A boss in a room no floor has (Blackwing Lair's drakes, Upper Blackrock Spire's, Rend and Lord Valthalak included) gets its floor from `BOSS_FLOORS` in `tools/dungeons.ts` (NPC to floor; its place on it stays computed), chosen on a preview.
- CMaNGOS has no spawns of Forever's own dungeons. On their drawn maps the bosses are where the Forever Dungeon Routes addon's default routes stop: `SPOTS` in `tools/dungeons/spots.ts`, DungeonEncounter ID to level, x, y across the picture. Placed by eye from videos by that addon's author: approximate, none checked in game.
- EG Link has pull points in Forever's own dungeons too, but a drawn picture isn't in the world's coordinates. Using them needs a transform per level (a scale, a turn and a shift: the pictures are to scale), fitted from at least two places known both on the picture and in world yards, three or more to check the fit. Nothing gives such places but the spots today. Places read in game on the picture by us (where two or three bosses of each level stand, whose pull points EG Link has) would let the generator fit it and drop the spots.
- `PINS` in `tools/dungeons.ts` (NPC to floor, x, y) places a boss by hand and wins over all: use it for a boss neither a spawn, a summon nor a pull point places, and to correct one seen wrong in game. At EG Link's 2a8e1ca nothing places Postmaster Malown (summoned at the third postbox opened, one of them on the other floor), Lord Hel'nurath (the Dreadsteed's ritual: no place in CMaNGOS) and Season of Discovery's bosses but Prince Thunderaan (neither CMaNGOS nor EG Link knows them); Karazhan Crypts has no map. Have the user check it in game.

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
- EG Link's records are Efficient Games', under CC BY 4.0: free to use with their credit, which line 2 of `data.lua` gives (`EGLINK_NOTICE`, `tools/eglink.ts`). Keep it there while `data.lua` holds anything of theirs.

## Adding a dungeon

1. `bun run dungeons`. An instance appears once one of its encounters has an NPC. Read the summary: `without a map`, `encounters left out`, `not placed`.
2. Encounters left out because no NPC bears their name: add them to `ENCOUNTERS` (encounter name, lower case, to its NPCs' names; an empty list skips an event without a boss). Forever's own NPCs must be in the encyclopedia first.
3. Its map, when Cataclysm Classic has none:
   - A drawn map exists: with the user's word that the artist allows it, take each level's picture address from the map's page on his site and add the instance to `DRAWN`: the hash in the address, the texture's name, and what names the level (`name`, `area` or `label`), in the order of the artist's own list. A `label` needs its strings. Then its entrance, in `DRAWN_ARRIVALS`: the level bearing the picture's golden swirl and the swirl's place across it (x and y from 0 to 1, from the top left), read on the picture in `tools/.cache/dungeons/drawn/`.
   - A minimap crop, for a dungeon without a drawn map and as a fallback for one with:
     1. `bun run dungeons --preview <instance map ID>` writes `tools/.cache/dungeons/preview/<ID>.png`: the whole minimap under a grid (a magenta line a cell, a yellow one a tenth; the first cell is printed).
     2. Read the crop on the grid and add it to `MINIMAPS`.
     3. Run the preview again and check `<ID>.crop.png`, the crop alone.
4. Its bosses' places: on a drawn map, `SPOTS` (see Other people's work); else `BOSS_FLOORS` for the ones `not placed`, and `PINS` for one without a spawn or pull point.
5. What players call it: add it to `modules/map/dungeons/aliases.lua`, written by hand.
6. `bun run dungeons`, compare (below), `bun run test`. With Cataclysm Classic's map, look at its preview (`--preview`): the picture is the dungeon's, the pins stand in rooms. Tell the user what to check in game: the map of each level, its name, the pins.

## What to compare after a run

Against the previous run's summary (SKILL.md, "Reviewing a regenerated diff"):

- Instances and how many have maps; bosses and how many are placed.
- The drawn maps: how many, their size.
- `without a map`: the instances with none.
- `without an entrance`: the instances neither QuestieDB nor `EXTRA_ENTRANCES` places (none in today's `data.lua`).
- `arrivals`, `with a map and no arrival` and `arrivals not placed, their floor unknown`: where players arrive inside, which the map marks as its entrance.
  - On Cataclysm Classic's maps: CMaNGOS's `areatrigger_teleport`, put on a floor as a boss is. `ARRIVAL_FLOORS` in `tools/dungeons.ts` (teleport to floor) names the floor of one several floors hold and whose room doesn't tell which (none today), chosen by the floors' names and checked in game.
  - On the drawn maps: `DRAWN_ARRIVALS` in `tools/dungeons/drawn.ts` (instance to level, x, y across the picture), ours, read by eye: the middle of the golden swirl the picture has at its entrance.
  - On a minimap, for the instances that are the land around their entrance at the continent's own coordinates (`OPEN_AIR` in `tools/dungeons.ts`: Season of Discovery's three): the entrance's place in the world, put on the minimap. Add an instance there only once its minimap shows the zone around it.
  - A test fails for a dungeon with a map and no arrival (none in today's `data.lua`): find where players arrive (a guide, the wiki), say where it was read in the table's comment, and have the user check it in game.
- `not placed, their floor unknown`: `BOSS_FLOORS` names their floor, chosen on a preview and checked in game (none at EG Link's 2a8e1ca: the summons tell them).
- `encounters tied to their NPCs`: by EG Link, by name, by `ENCOUNTERS`. EG Link's `bosses` are the creatures named as the encounter is, so it ties none a name can't: it never makes an `ENCOUNTERS` entry redundant.
- `bosses placed` and `EG Link's pull point from CMaNGOS's spawn`: pins by source (and how many of them stand on the floor of a summon), and the bosses whose spawn was kept (farther than `WANDER`).
- `encounters left out (no NPC of that name)`: `ENCOUNTERS` names the NPCs of the ones a name can't give.
- `git status modules/map/dungeons/media`: one `.blp` per level of `DRAWN`, and `CREDITS.txt`.

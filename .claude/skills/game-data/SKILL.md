---
name: game-data
description: Regenerate and check Forever Enhanced's generated game data. Use when a content patch or new Forever build landed and generated data must be refreshed (`bun run professions`, `instances`, `icons`, `maps`, `seamless`, `exploration`, `dungeons`, `dots`, `crates`, `food`, `cheapest`, `encyclopedia`); when following a new damage over time spell in `combat.dots` (`FOLLOWED` in `tools/dots.ts`); when measuring or re-measuring values in `modules/combat/dots/measured.lua`; when changing a generator in `tools/`; when changing the seamless map's zone shares or masks, or bumping its OpenMap commit; when bumping the encyclopedia's QuestieDB commit; or when regenerating the addon icon.
---

# Generated game data

Never edit generated files by hand: change the generator and rerun it.

| Command | Generator | Output |
| --- | --- | --- |
| `bun run professions` | `tools/professions.ts` | `modules/professions/reagents/data.lua`, `modules/professions/skillups/data.lua` |
| `bun run instances` | `tools/instances.ts` | `modules/quests/tracking/data.lua` |
| `bun run icons` | `tools/icons.ts` | `modules/interface/macros/data.lua` |
| `bun run maps` | `tools/maps.ts` | `modules/interface/palette/data.lua` |
| `bun run seamless` | `tools/seamless.ts` | `modules/map/seamless/data.lua`, `modules/map/seamless/media/` |
| `bun run exploration` | `tools/exploration.ts` | `modules/map/exploration/data.lua` |
| `bun run dungeons` | `tools/dungeons.ts` | `modules/map/dungeons/data.lua` |
| `bun run services` | `tools/services.ts` | `modules/interface/palette/services.lua` |
| `bun run dots` | `tools/dots.ts` | `modules/combat/dots/data.lua` |
| `bun run crates` | `tools/crates.ts` | `modules/inventory/crates/data.lua` |
| `bun run food` | `tools/food.ts` | `modules/inventory/food/data.lua` |
| `bun run cheapest` | `tools/cheapest.ts` | `modules/inventory/cheapest/data.lua` |
| `bun run encyclopedia` | `tools/encyclopedia.ts` | `encyclopedia/*.lua` (the load-on-demand addon ForeverEnhancedEncyclopedia) |
| `bun run icon` | `tools/icon.ts` | `media/icon.tga`, `tools/icon/logo.png` |
| `bun run wowhead` | `tools/wowhead.ts` | `tools/data/wowhead/` (Wowhead's data, which `encyclopedia` reads; only when the user asks) |

- Each generator's header comment is the reference for what it reads and writes.
- Data generators reach wago.tools through `tools/wago.ts` (latest `wowf` build), cached in `tools/.cache/` (gitignored). `--build 1.60.1.70888` pins a build; `--refresh` downloads again.
- Pinned third-party sources are downloaded once into `tools/.cache/<source>/`, shared by every generator reading them: `tools/.cache/cmangos/`, `tools/.cache/questiedb/`.
- `dots` also reads creatures' armor from CMaNGOS's Classic database (`tools/cmangos.ts`, pinned at `CMANGOS_COMMIT`, cached in `tools/.cache/cmangos/`): bump the commit only on purpose, then check the armor in game (`modules/combat/dots/armor.lua`'s header says how it was checked).
- `encyclopedia` also reads QuestieDB's Forever data (github.com/Questie/QuestieDB, pinned at `QUESTIEDB_COMMIT` in `tools/encyclopedia.ts`, cached in `tools/.cache/questiedb/`). The pinned commit is the trust boundary: QuestieDB's export, then `tools/encyclopedia/dump.lua`, run its code in our Lua (`LUA51` in `.env`, a path relative to the repo root, else `lua` on the PATH; Lua 5.2+ goes through `tools/encyclopedia/compat51.lua`). The generator refuses an interpreter inside QuestieDB's download, so the binaries it bundles never run. It also reads CMaNGOS (drop chances, creature and object details, trainers, quests' reward spells and how many of each item they need), at the same `CMANGOS_COMMIT` as `dots`. Bump the commit on purpose.
- `encyclopedia`'s spells (`tools/encyclopedia/spells.ts`) also read one table of Classic Era's client, pinned at `CLASSIC_ERA_BUILD` (`SpellEffect`: the teaching spells CMaNGOS's trainers name, which Forever's client lacks). Its `spells:` line counts the spells with and without a trainer, and the trainer rows left out (`of spells Forever lacks`, `teaching spells left out`, `of NPCs left out`: the unused template trainers): compare it with the previous run's.
- Wowhead's Forever data is a committed dataset, `tools/data/wowhead/` (`tools/wowhead/dataset.ts` documents its files; never edited by hand), filled by `bun run wowhead ...` from the pages it reads (Wowhead allows it as long as it stays slow; their check, "Let's confirm you are human", may show in the browser window for the user to pass). The generators read the dataset alone, so a clone regenerates the same data. A page read lands in the gitignored `tools/.cache/wowhead/`, then in the dataset when the run ends (or at the next run's start, for one that was killed): commit the dataset with the files regenerated from it. A page the dataset has is not read again, cached or not (a stopped run resumes; `--refresh` reads again). `bun run wowhead distill` puts what the cache holds into the dataset without reading a page; with `--refresh`, every cached page again, after changing what the dataset keeps (`TAB_ROWS`, `LEFT_OUT_TABS`, `DROPPED_FIELDS`, `RELATION_FIELDS`). A tab `TAB_ROWS` doesn't know is left out and named at the end of the run: add it, then `distill --refresh`. The dataset keeps far more than the generators use (every tab of the pages read: drops, vendors, trainers, recipes, containers, quests, with their counts, and what Wowhead says of each thing they list): look there before reading Wowhead for something new.
- `encyclopedia` takes where items are fished from the dataset's item pages first (`bun run wowhead fished`; about 45 minutes for 516 items), CMaNGOS's for the items Wowhead has no "Fished in" tab for: check its `fished items' places` line (`{"from Wowhead":516,...}` last time) before keeping a regenerated `items.lua`. It also takes the faces (display IDs) of NPCs CMaNGOS can't give one (Forever's own, mostly) from the dataset's NPC pages (`bun run wowhead faces`: it lists the NPCs `encyclopedia/npcs.lua` has without a display, dungeon and raid bosses first, then quest givers; about 3,000 pages, some 4 hours): check the `NPCs' faces` line (`from Wowhead` last time: see the commit adding it) before keeping a regenerated `npcs.lua`. It takes quests' rewards from the dataset too (`bun run wowhead quests`: about 15 list pages, then the page of each quest rewarding a spell, some 250: half an hour): a quest's item rewards from Wowhead's quest list in place of QuestieDB's, and its reward spells from its page where it lists one CMaNGOS's Classic data doesn't: Forever changed some (Badlands Reagent Run II teaches Greater Mender's Potion, not Restorative Potion) and CMaNGOS knows none of Forever's own quests. A page shows one spell where a reward teaches several, so one listing only what CMaNGOS has leaves CMaNGOS's. Check the `quests' item rewards` line (`from Wowhead` last time) and the `spells:` line's `quests whose reward Wowhead ...` counts before keeping regenerated `quests.lua`, `items.lua` and `spells.lua`. The generator stops, writing nothing, when the dataset holds none of one of these (a broken checkout). Read Wowhead's pages again only when the user asks. Before regenerating, keep the previous run's console summary (sizes, record counts, what was left out, the areas it couldn't place on a map) and compare it with the new one, then review `git diff --stat encyclopedia` and the diff itself.
- `encyclopedia` also reads which items each dungeon boss drops from one release of the Dungeon Journal addon (`tools/dungeonjournal.ts`, pinned at `DUNGEONJOURNAL_FILE`, its zip cached in `tools/.cache/dungeonjournal/`): facts only (a boss's NPC and its item IDs), read as data, never run, nothing of the addon kept in the repo. Its `Dungeon Journal` line counts the bosses read and those left out, and `drop pairs` the items it adds NPCs to (98 at 3.0.1) and those whose NPCs are CMaNGOS's (3,444): compare both with the previous run's. Bump the file ID on purpose.
- `dungeons` reads the encyclopedia's generated `encyclopedia/npcs.lua` and `quests.lua` (run `bun run encyclopedia` first), CMaNGOS's creature spawns (the same `CMANGOS_COMMIT`) and Cataclysm Classic's map tables, pinned at `CATACLYSM_BUILD` in `tools/dungeons.ts` (Forever's client has no dungeon maps). Forever's own dungeons have Santiago Reyes' drawn maps (`DRAWN` in `tools/dungeons/drawn.ts`: a level's picture, by the hash in its address on sreyesmaps.com, its texture's name and what names it), written to `modules/map/dungeons/media/*.blp` on every run: for a new dungeon or a newer version of a map, take the picture's address from the map's page on his site, and check with the user that he still allows it. Any other dungeon Cataclysm Classic has no map of gets the part of the client's minimap that `MINIMAPS` names (cells: left, top, right, bottom): for a new one, run `bun run dungeons --preview <instance map ID>`, read the crop on the grid of `tools/.cache/dungeons/preview/<ID>.png`, add it, and check `<ID>.crop.png`; leave out a dungeon whose minimap shows only the ground above it. The bosses of the dungeons with drawn maps, which CMaNGOS has no spawns of, are placed by `SPOTS` (`tools/dungeons/spots.ts`: DungeonEncounter ID to level, x, y across the picture), the boss stops of the Forever Dungeon Routes addon (another author's, GPL-3.0, approximate: check with the user that its author agreed before adding or refreshing any, and name the commit they come from). Compare its console summary with the previous run's: instances and how many have maps, bosses and how many are placed, the bosses not placed because their floor is unknown (`PINS` places them by hand, checked in game), and the encounters left out because no NPC bears their name (`ENCOUNTERS` names the NPCs of the ones a name can't give).
- `services` reads the encyclopedia's generated `encyclopedia/npcs.lua`, `objects.lua`, `spells.lua` and `names.frFR.lua` (run `bun run encyclopedia` first) and two tables of the build they name, from the encyclopedia's cache. Compare its console summary with the previous run's: the entries of each class, profession and service (Alliance's, Horde's), each profession's trainers by rank (`?`: unknown, always offered), the mailboxes left out, and the trainers left out because nothing says what they teach: a new subName goes in `SUBNAMES` or `EXCLUDED`. A class or profession it newly lists needs its strings (`interface.palette.nearby.*`, both languages): a test fails without them.
- Each generated `data.lua` names its build on line 1. The encyclopedia's files name the QuestieDB commit too.
- After changing a generator: `bun run typecheck`, rerun it, review its output (step 3 below).

## Refresh after a content patch

1. Run `bun run professions`, `bun run instances`, `bun run icons`, `bun run maps`, `bun run seamless`, `bun run exploration`, `bun run dots`, `bun run crates`, `bun run food`, `bun run cheapest`, `bun run encyclopedia`, `bun run dungeons` and `bun run services` (after the encyclopedia: they read its output).
2. `git diff --stat`: every generated header names the new build.
3. Review each `data.lua` diff, and the encyclopedia's `encyclopedia/*.lua`:
   - Expected: changed values, a few entries added or removed (recipes, ranks, talents).
   - Suspect: tables emptied, most entries gone, keys renamed throughout: a DB2 table's columns changed. Fix the generator; don't commit.
   - `seamless`: media PNGs are binary: preview the zones whose `data.lua` entries changed (Seamless map below).
4. `bun run test`. A dots failure naming a key (`<key>: attack power measured`, `<key>: a followed spell`) means a followed spell was renamed: rename its key in `measured.lua`.
5. Commit the generated output.
6. `dots`: every `spells` entry in `measured.lua` not marked `Unmeasured:` names the build it was measured on. Measuring needs the player in game (Measuring below): ask them, or tell them which entries are still on an older build. When re-measured, if the ticks still match, update the build in the comment; otherwise refit, then update the value and its test.

## Following a new damage over time spell

1. Check it qualifies: cast on the target, ticking evenly. Refused: projectiles (they land, and miss, after the cast: the generator throws), ramping damage (Bane of Agony), health drains (Siphon Life, Devouring Plague).
2. Add the spell ID of one rank to `FOLLOWED` in `tools/dots.ts`, its name in a comment.
3. `bun run dots`. Check its `data.lua` entry: tick, school, spell power, ranks (none for a finishing move), talents, amplifiers.
4. A finishing move (`comboPoints = "spend"`) reads its base damage from its description at runtime, one line per combo point: check the description matches `PATTERNS` in `modules/combat/dots/spells.lua` in every locale. No other spell can use its description: the client includes the player's talents in the totals (Garrote's 338 is its data's 282 with Opportunity's 20%).
5. `bun run test` fails until `DoTs.Measured.spells` in `measured.lua` has `<key> = { attackPower, talentsRaiseBonus }` (`attackPower`: a number, or one per combo point for a finishing move). Measure it (next section). Above the entry, write how it was measured like the existing ones: build, attack power, talent ranks, ticks seen, the arithmetic; or "Unmeasured:" and why the value was chosen.
6. Add the measured ticks to `tests/dots_test.lua` ("matches the ticks measured in game").

## Measuring a damage over time spell

The server adds in its own code what the data lacks: the attack power share per tick, and whether the talents raising the effect also raise what attack and spell power add (`talentsRaiseBonus`). A talent bonus measured to differ from the data goes in `DoTs.Measured.talents` (talent spell ID → spell key → bonus per rank).

In combat, addon code can't read ticks (combat log restricted, `UNIT_COMBAT` amounts secret) nor attack and spell power (secret). The player reads the ticks; the addon logs the stats out of combat:

1. Install the logger with the `debugging` skill. Log right before the pull, out of combat: `UnitAttackPower("player")`, `GetSpellBonusDamage(school)` for the spell's school, and `DoTs.Stats:GetTalentRank(talentSpellID)` for each talent in the spell's `data.lua` entry. The log header gives the build.
2. Ask the player to cast the spell on a mob and paste several of its ticks from the game's combat log chat tab, with the combo points spent for a finishing move.
3. Fit the ticks from the base per tick (`data.lua`, or the description line), the talents' multiplier and the attack power share. When the player has a talent raising the damage, `(base + share * AP) * talents` versus `base * talents + share * AP` decides `talentsRaiseBonus`. An unknown share needs two attack power values or combo point counts.
4. Record it (step 5 of Following, above), then clean up the logger as the `debugging` skill says.

## Seamless map

- Also rerun `bun run seamless` after bumping `OPENMAP_COMMIT` in `tools/seamless/world.ts`.
- Check changes to the shares (`tools/seamless/ownership.ts`) or masks out of the game: `bun tools/seamless/preview.ts <left> <top> <right> <bottom> [px per world unit] [out.png]` (a normalized box on Azeroth's map, e.g. `0.70 0.60 0.84 0.74` around Duskwood; default output `tools/.cache/seamless/preview.png`). Read the image: no holes or doubled art at zone borders. Check again with `--unexplored` (no explored-area pieces): the game hides unexplored pieces by default, and a zone's base art under them can differ a lot (blank parchment where the pieces draw mountains).
- A seam that cuts what the maps draw (a town, wall or range at a map's edge, a zone's blank margin over its neighbour, sea taken for land) is fixed in `tools/seamless/landmarks.ts`, not in the share rules: a disc or polygon on one zone's map drawn whole, or given up (`hide`; on a continent, its land paper). Measure it on that zone's art (`composeArt` in `tools/seamless/paper.ts`, base and pieces), find which zone draws the problem with the masks' alpha at that point, regenerate on the shipped build (`--build`, from `data.lua`'s first line) so only the shares change, and preview before and after. Where two zones' landmarks overlap, the later one owns the overlap.

## Instances

The client links quests to instances only through quest log headers: `headerSortKey` is the header's area ID with bit 30 set (`modules/quests/tracking/ranking.lua`). So `tools/instances.ts` maps each dungeon and raid map to the area IDs its quests' headers can carry.

## Waylaid crates

A crate's Use spell lists its components only as English names with their counts (`- $M3 Wool Cloth`, `$Mn` being effect n's value), so `tools/crates.ts` resolves each name in ItemSparse, deprecated items left out. It stops on a name that matches no item or several: find what tells the right item apart (quality, price, `Flags_*`) and teach the generator that rule rather than an exception for one ID. The tooltip relies on the data's order matching the text's, and leaves lines whose counts differ unmarked.

## Icon

Edit `tools/icon/icon.svg` (TOC `## IconTexture`) or `tools/icon/logo.svg`, run `bun run icon`, commit the SVGs with `media/icon.tga` and `tools/icon/logo.png`.

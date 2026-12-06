# Encyclopedia (`bun run encyclopedia`)

`tools/encyclopedia.ts` writes `encyclopedia/*.lua`. Its header says where every field comes from and what is left out; `tools/encyclopedia/spells.ts`' header does for spells, `tools/encyclopedia/loot.ts` for drop chances, `tools/dungeonjournal.ts`' header for boss loot. Read the one your change touches.

## Order

- Run it before `bun run dungeons` and `bun run services`: both read `encyclopedia/*.lua`.
- It reads the committed Wowhead dataset (`tools/data/wowhead/`), never Wowhead. It stops, writing nothing, when the dataset holds none of one part (fishing, faces, item rewards, reward spells): a broken checkout, restore the dataset. New pages: `wowhead.md`.

## Pins

Bump one on purpose, alone, then rerun and compare (below).

- `QUESTIEDB_COMMIT` in `tools/encyclopedia.ts`: QuestieDB's Forever data (github.com/Questie/QuestieDB), cached in `tools/.cache/questiedb/`. `dungeons` reads the same download.
- `CMANGOS_COMMIT` in `tools/cmangos.ts`: drop chances, creature and object details, trainers, quests' reward spells and item counts. Shared with `dots` and `dungeons`.
- `CLASSIC_ERA_BUILD` in `tools/encyclopedia/spells.ts`: one table of Classic Era's client (`SpellEffect`: the teaching spells CMaNGOS's trainers name). `--build` and `--refresh` leave it alone.
- `DUNGEONJOURNAL_FILE` in `tools/dungeonjournal.ts`: one release of the Dungeon Journal addon, its zip cached in `tools/.cache/dungeonjournal/`. Facts only (a boss's NPC, its item IDs), read as data, never run. The addon is All Rights Reserved: keep none of its code, text or art in the repo.

## The Lua interpreter

The pinned QuestieDB commit is the trust boundary: its export, then `tools/encyclopedia/dump.lua`, run QuestieDB's code in our Lua.

- Interpreter: `LUA51` in `.env` (a path relative to the repo root), else `lua` on the PATH. Lua 5.2+ goes through `tools/encyclopedia/compat51.lua`.
- Never run the binaries QuestieDB bundles, and never point `LUA51` inside its download: the generator refuses such an interpreter.

## What to compare after a run

Keep the previous run's console summary first (SKILL.md, "Reviewing a regenerated diff"), then compare line by line:

- Each file's size and the total; the record counts; `left out:` (what was dropped, by reason).
- `drop pairs (both directions)`: `items the Dungeon Journal adds NPCs to`, `items whose NPCs are CMaNGOS's`.
- `Dungeon Journal <version>`: the bosses read and those left out (`bosses QuestieDB lacks`, `bosses no NPC is named after`).
- `spells:`: with and without a trainer; the trainer rows left out (`of spells Forever lacks`, `teaching spells left out`, `of NPCs left out`: the unused template trainers); the `quests whose reward Wowhead ...` counts.
- `quests' tags and requirements`: `pvp by Wowhead's type alone`, `filed under a category by name`. A new quest no source files under its category (a cloth donation, a Darkmoon Faire coupon) is added by its name to `CATEGORY_BY_NAME` in `tools/encyclopedia.ts`: the Quests tab leaves those categories out by default.
- `fished items' places`: `from Wowhead` against `from CMaNGOS`, before keeping a regenerated `items.lua`.
- `NPCs' faces`: `from Wowhead`, before keeping a regenerated `npcs.lua`.
- `quests' item rewards`: `from Wowhead`, before keeping regenerated `quests.lua`, `items.lua` and `spells.lua`.
- `areas on no map (AreaID×entries)`: the areas it couldn't place.

Line 1 of each `encyclopedia/*.lua` names the build, the QuestieDB and CMaNGOS commits, and Wowhead's counts (`fishing, N items; faces, N NPCs; item rewards, N quests; reward spells, N quests`): in `git diff`, a count that fell without a reason is a lost source.

Then review `git diff --stat encyclopedia` and the diff itself.

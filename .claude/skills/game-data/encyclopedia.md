# Encyclopedia (`bun run encyclopedia`)

`tools/encyclopedia.ts` writes `encyclopedia/*.lua`. Its header says where every field comes from and what is left out; `tools/encyclopedia/spells.ts`' header does for spells, `tools/encyclopedia/loot.ts` for drop chances, `tools/dungeonjournal.ts`' header for boss loot, `tools/eglink.ts`' for what EG Link's records hold and how its builds are merged. Read the one your change touches.

## Order

- Run it before `bun run dungeons` and `bun run services`: both read `encyclopedia/*.lua`.
- It reads the committed Wowhead dataset (`tools/data/wowhead/`), never Wowhead. It stops, writing nothing, when the dataset holds none of one part (fishing, faces, quest list): a broken checkout, restore the dataset. New pages: `wowhead.md`.

## Pins

Bump one on purpose, alone, then rerun and compare (below).

- `QUESTIEDB_COMMIT` in `tools/encyclopedia.ts`: QuestieDB's Forever data (github.com/Questie/QuestieDB), cached in `tools/.cache/questiedb/`. `dungeons` reads the same download.
- `EGLINK_COMMIT` in `tools/eglink.ts`: EG Link's records of what the Forever server says (CC BY 4.0), cached in `tools/.cache/eglink/`: quests' levels, races, types, repeatable, objectives text, required items and their counts, item rewards, reward spells and next quests; NPCs' ranks, types, families, faces and health; what vendors sell; what trainers teach and their prices; objects' types and locks; the names of items without an `ItemSparse` row; drop chances (corpses, objects, containers) and the drops it saw that the others lack, bosses' rolled items, fishing zones Wowhead lacks; first where it has them (loot only where enough kills and drops back it: `tools/encyclopedia/loot.ts`). Shared with `dungeons`.
- `CMANGOS_COMMIT` in `tools/cmangos.ts`: drop chances where EG Link's are too few, the trainers EG Link hasn't seen, and creature and object details, quests' reward spells, item counts and elite type where EG Link lacks them; which vendor items a visit may not show (limited stock, conditions). Shared with `dots` and `dungeons`.
- `CLASSIC_ERA_BUILD` in `tools/encyclopedia/spells.ts`: one table of Classic Era's client (`SpellEffect`: the teaching spells CMaNGOS's trainers name), needed while EG Link hasn't seen every trainer. `--build` and `--refresh` leave it alone.
- `DUNGEONJOURNAL_FILE` in `tools/dungeonjournal.ts`: one release of the Dungeon Journal addon, its zip cached in `tools/.cache/dungeonjournal/`. Facts only (a boss's NPC, its item IDs), read as data, never run. The addon is All Rights Reserved: keep none of its code, text or art in the repo.

## The Lua interpreter

The pinned QuestieDB commit is the trust boundary: its export, then `tools/encyclopedia/dump.lua`, run QuestieDB's code in our Lua.

- Interpreter: `LUA51` in `.env` (a path relative to the repo root), else `lua` on the PATH. Lua 5.2+ goes through `tools/encyclopedia/compat51.lua`.
- Never run the binaries QuestieDB bundles, and never point `LUA51` inside its download: the generator refuses such an interpreter.

## What to compare after a run

Keep the previous run's console summary first (SKILL.md, "Reviewing a regenerated diff"), then compare line by line:

- Each file's size and the total; the record counts; `left out:` (what was dropped, by reason).
- `drop pairs (both directions)`: `items the Dungeon Journal adds NPCs to`, `items whose NPCs are CMaNGOS's`, `with a chance from EG Link` against `from CMaNGOS` and `without`.
- `EG Link's loot`: the sources `measured` against `with too few`, `pairs with a chance` against `pairs seen, too few drops or kills`, the corpse chances it leaves to CMaNGOS (`corpse chances of CMaNGOS's items of references`), and the pairs it adds: `NPC pairs only EG Link has` (Forever's own drops: look a few up after a bump) and those it leaves out (`seen once`, `seen a few times by one player`, `of items the server marks ...`, `boss pairs rolled that another NPC of its instance drops`: an encounter's other creatures' loot).
- `Dungeon Journal <version>`: the bosses read and those left out (`bosses QuestieDB lacks`, `bosses no NPC is named after`).
- `spells:`: with and without a trainer; the trainer rows left out (`of spells Forever lacks`, `teaching spells left out`, `of NPCs left out`: the unused template trainers); `trainers from EG Link` against `from CMaNGOS` (EG Link's coverage), the `trainer->spell pairs ...` by source and `CMaNGOS's ... pairs EG Link's trainer doesn't list` (what the server no longer teaches there: look a few up after a bump) against those kept because a trainer shows them only to some players (`weapon skills ...`, `races' spells ...`), `races' spells EG Link saw at another trainer of its class and faction (added)`, the pairs of trainers EG Link didn't see changed as at those of its kind it saw (`CMaNGOS's pairs no trainer of its kind EG Link saw lists (left out)`, `pairs every trainer of its kind EG Link saw lists (added)`: look a few up after a bump), `EG Link's copies of a rank, filed under the rank`, the `... costs: ...` by source and `... other than CMaNGOS's` / `... EG Link changes` (prices the server changed); the `quests whose reward EG Link ...` counts and `quests whose reward is CMaNGOS's alone`.
- `hunter pets`: the tameable beasts (`by EG Link`, `by CMaNGOS`, and `beasts of a pet family no source knows`: an approximation, look a few up after a bump), those `teaching abilities`, the pet spells with and without a training spell, the `families without stats` (Forever's own), the `speed passives` (9) and the beasts whose `attack speed` is `the nearest passive's` (a Classic time between two: about a dozen). Header: `tools/encyclopedia/pets.ts`.
- `quests' tags and requirements`: `required items uncounted` (EG Link counts all but a few), `required items EG Link doesn't ask for (left out)` (QuestieDB's items the server no longer asks for), `required items EG Link adds (QuestieDB lacks them)` (look a few up after a bump) against `required items the quest gives when taken (left out)` (letters to deliver), the `... by EG Link's type` and `... from EG Link, not QuestieDB's` counts (what the server changes), `objectives EG Link gives a placeholder for (QuestieDB's kept)` and `objectives with a code left unread in EG Link (QuestieDB's kept)` (a new placeholder wording, or a code the reading misses, after a bump), `next from EG Link that comes before the quest (left out)` (backward or looping chains), `pvp by Wowhead's type alone`, `filed under a category by name`.
- `EG Link's quests`: `revived` (quests QuestieDB names nothing starting or ending, given and ended in EG Link) and those QuestieDB lacks that EG Link saw given and ended, never added: look them up after a bump. A new quest no source files under its category (a cloth donation, a Darkmoon Faire coupon) is added by its name to `CATEGORY_BY_NAME` in `tools/encyclopedia.ts`: the Quests tab leaves those categories out by default.
- `fished items' places`: `from Wowhead`, those with `EG Link` (none at 2a8e1ca) and `from CMaNGOS`, and EG Link's places left out (`... with too few catches`, `... in Wowhead's zones`), before keeping a regenerated `items.lua`.
- `NPCs' faces`: `from EG Link`, `from CMaNGOS`, `from Wowhead` (the faces only Wowhead gives) and `none`, before keeping a regenerated `npcs.lua`; `NPCs' ranks, types, families and health`: the `... from EG Link, not ...` counts (what the server changes) and `health EG Link saw at other levels than QuestieDB's ends`, `CMaNGOS's health EG Link contradicts (none)`; `left out:`'s `placeholder NPCs: EG Link's name` (templates QuestieDB names otherwise: Generic Hunter Pet, its Cat).
- `vendors' items`: `QuestieDB's EG Link doesn't list, taken off` against `... kept (limited)`, `... kept (conditional)`, `... kept (its title's others sell it)` (at a vendor EG Link saw once, what every other vendor of its title sells) and `... kept (class-filtered)` (equipment of classes no player seeing the list was: the merchant window hides it; none when the list holds none of QuestieDB's for its players' classes), and `EG Link's QuestieDB lacks`.
- `objects' types`: `from EG Link (CMaNGOS lacks the object)` (Forever's own objects), `from CMaNGOS (EG Link's names no spell focus)` (Idol Oven Fire alone at 2a8e1ca: look a new one up in EG Link's object_details) and `none`; `left out:`'s `objects without use (...)` and `mailboxes Forever gave a new ID` (the Classic IDs of cities' mailboxes: 11 at 2a8e1ca).
- `names of items outside ItemSparse`: `items only EG Link's hotfixes name` and `from EG Link, not QuestieDB's` (items the server renamed).
- `quests' item rewards`: `from EG Link`, `from Wowhead (...)`, `Wowhead's alone (...)` (the quests whose rewards Wowhead's list decides), `EG Link's differ from Wowhead's`, `EG Link's items the client names as gone (left out)` (look them up after a bump), before keeping regenerated `quests.lua` and `items.lua`.
- `areas on no map (AreaID×entries)`: the areas it couldn't place.

Line 1 of each `encyclopedia/*.lua` names the build, EG Link's, QuestieDB's and CMaNGOS's commits, and Wowhead's counts (`fishing, N items; faces, N NPCs; item rewards and PvP types, N quests`): in `git diff`, a count that fell without a reason is a lost source. Line 2 is EG Link's credit (`EGLINK_NOTICE`).

Then review `git diff --stat encyclopedia` and the diff itself. Optionally, `bun run crosscheck` (its header) lists where the new output disagrees with forever-db: leads to check in game or in EG Link's records, never values to copy.

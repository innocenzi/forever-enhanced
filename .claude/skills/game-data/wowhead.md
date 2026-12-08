# Wowhead dataset (`bun run wowhead`)

## The dataset

- Wowhead's data is a committed dataset, `tools/data/wowhead/` (`tools/wowhead/dataset.ts` documents its files), filled by `bun run wowhead` from the pages it reads and never edited by hand.
- The generators read it, never the scraper's gitignored cache (`tools/.cache/wowhead/`), so a clone regenerates the same data.
- Commit it with the files regenerated from it.
- It keeps more than the generators use: every tab of the pages read (drops, vendors, trainers, recipes, containers, quests, with their counts) and what Wowhead says of each thing they list. Look there before reading Wowhead for something new.

## When

- Read Wowhead's pages only when the user asks.
- Wowhead allows it as long as it stays slow: keep the default `--delay` (5 seconds; the scraper refuses less than 2).
- A check ("Let's confirm you are human") may show in the browser window: it is the user's to pass, the scraper waits. Tell them a window will open. `--headless` is usually refused.
- A refusal (any status but 200 or 404) stops the run at once: tell the user, don't start it again on your own.

## Subcommands

`tools/wowhead.ts`' header documents each one and the options (`--refresh`, `--delay`, `--limit`, `--headless`).

| Command | Reads | Feeds (`bun run encyclopedia`) |
| --- | --- | --- |
| `bun run wowhead fished` | the list of fished items, then each item's page | where items are fished (`items.lua`) |
| `bun run wowhead faces` | the pages of the NPCs `encyclopedia/npcs.lua` has without a display: dungeon and raid bosses first (`modules/map/dungeons/data.lua`'s), then quest givers and enders, then the others | NPCs' faces (`npcs.lua`), then the bosses' in `bun run dungeons` |
| `bun run wowhead quests` | the quest list (no quest page: EG Link gives the reward spells they showed) | quests' item rewards where EG Link lacks the quest or lists none, and the `pvp` tag of quests EG Link doesn't describe (`quests.lua`, `items.lua`) |
| `bun run wowhead item\|npc\|object\|quest <id>...` | those pages | nothing by itself: the dataset |
| `bun run wowhead distill` | no page | the dataset, from the cache |

- `faces` and `quests` read the encyclopedia's generated files: run `bun run encyclopedia` first.
- EG Link (`tools/eglink.ts`) comes before Wowhead everywhere but fishing: what each part still gives alone is in the encyclopedia's summary (`fished items' places`: `from Wowhead`; `NPCs' faces`: `from Wowhead`; `quests' item rewards`: `Wowhead's alone (...)`; `quests' tags and requirements`: `pvp by Wowhead's type alone`). Before reading pages again, check that the part still gives something EG Link doesn't.
- `pages/quest.json` holds the quest pages an earlier `quests` read for their reward spells: no generator reads them now (EG Link gives those spells). `lists.json` keeps the quests the "Spell rewarded" filter listed then (`spellRewarded`) until the next `bun run wowhead` writes the dataset, which leaves it out.
- A run says how many pages it will read (`<kind>: N to read (M read already)`), then the minutes left. Count 5 seconds a page: tell the user how long before starting, and use `--limit <count>` for a part.
- `faces` first prints `NPCs without a face: N dungeon and raid bosses, N giving or ending quests, N others`. The dataset holds the bosses' and quest givers' pages; the others are thousands of pages (hours): read them only if the user wants them, with a `--limit`.
- A page the dataset has is not read again, cached or not: a stopped run resumes where it stopped. `--refresh` reads again.

## From a page to the dataset

- A page read lands in `tools/.cache/wowhead/`, then in the dataset when the run ends, or at the next run's start for a run that was killed.
- `bun run wowhead distill` puts what the cache holds into the dataset without reading a page.
- After changing what the dataset keeps (`TAB_ROWS`, `LEFT_OUT_TABS`, `DROPPED_FIELDS`, `RELATION_FIELDS` in `tools/wowhead/dataset.ts`): `bun run wowhead distill --refresh`, every cached page again.
- A tab `TAB_ROWS` doesn't know is left out and named at the end of the run (`tabs left out of the dataset, missing from TAB_ROWS`): add it, then `distill --refresh`.

## After a run

1. `git status tools/data/wowhead`: the run says which files changed (`dataset: ... commit it`).
2. `bun run encyclopedia`, then `bun run dungeons` and `bun run services`: compare as `encyclopedia.md` says (`fished items' places`, `NPCs' faces`, `quests' item rewards`, `pvp by Wowhead's type alone`).
3. Commit the dataset with the regenerated files.

---
name: game-data
description: Regenerate, check or change Forever Enhanced's generated game data (the `data.lua` files, `encyclopedia/`, generated map art, the Wowhead dataset, the addon icon). Use after a content patch or new Forever build, when changing or adding a generator in `tools/` or bumping a source it pins, when following or measuring a damage over time spell for `combat.dots`, when adding a dungeon's map, and when fixing the seamless map's seams.
---

# Generated game data

- Never edit a generated file by hand: change its generator and rerun it.
- `bun run <name>` runs `tools/<name>.ts`. Its header comment is the reference for what it reads, writes and leaves out: read it before running or changing the generator.
- The `.md` files beside this one hold one generator's procedures each: read one only when the table sends you there.
- Downloads are cached in the gitignored `tools/.cache/`. `--build 1.60.1.70888` pins a Forever build (default: the latest `wowf` build on wago.tools, `tools/wago.ts`; `services` takes the encyclopedia's). `--refresh` downloads again.
- Line 1 of every generated file names the build and the pinned sources it was made from. A file holding EG Link's data names it there (`EGLINK_SOURCE`) and gives on line 2 the credit its licence (CC BY 4.0) asks for wherever the data goes (`EGLINK_NOTICE`, `tools/eglink.ts`): `services` copies the encyclopedia's.
- Bump a pinned source only on purpose, alone, then rerun and review: `EGLINK_COMMIT` (`tools/eglink.ts`: `encyclopedia`, `dungeons`), `CMANGOS_COMMIT` (`tools/cmangos.ts`: `dots`, `encyclopedia`, `dungeons`), `QUESTIEDB_COMMIT` (`tools/encyclopedia.ts`: `dungeons` too), `CLASSIC_ERA_BUILD` (`tools/encyclopedia/spells.ts`), `DUNGEONJOURNAL_FILE` (`tools/dungeonjournal.ts`), `CATACLYSM_BUILD` (`tools/dungeons.ts`), `OPENMAP_COMMIT` (`tools/seamless/world.ts`), `FOREVERDB_VERSION` (`tools/crosscheck.ts`: `crosscheck`, which feeds no generated file).
- Read Wowhead's pages (`bun run wowhead`) only when the user asks. The generators read the committed dataset, never Wowhead. EG Link comes before it but for fishing: what it still gives alone, `wowhead.md`.

| `bun run` | Output | Read first |
| --- | --- | --- |
| `professions` | `modules/professions/reagents/data.lua`, `modules/professions/skillups/data.lua` | header |
| `instances` | `modules/quests/tracking/data.lua` | header |
| `icons` | `modules/interface/macros/data.lua` | header |
| `maps` | `modules/interface/palette/data.lua` | header |
| `seamless` | `modules/map/seamless/data.lua`, `modules/map/seamless/media/` | `seamless.md` |
| `exploration` | `modules/map/exploration/data.lua` | header |
| `dots` | `modules/combat/dots/data.lua` (`measured.lua` beside it: by hand) | `dots.md` |
| `crates` | `modules/inventory/crates/data.lua` | header |
| `food` | `modules/inventory/food/data.lua` | header |
| `cheapest` | `modules/inventory/cheapest/data.lua` | header |
| `encyclopedia` | `encyclopedia/*.lua` (the load-on-demand addon ForeverEnhancedEncyclopedia) | `encyclopedia.md` |
| `dungeons` | `modules/map/dungeons/data.lua`, `modules/map/dungeons/media/*.blp` | `dungeons.md` |
| `services` | `modules/interface/palette/services.lua` | header |
| `icon` | `media/icon.tga`, `tools/icon/logo.png` | header |
| `wowhead` | `tools/data/wowhead/` (the committed dataset: fishing, and the faces, quest item rewards and PvP types EG Link lacks) | `wowhead.md` |
| `crosscheck` | nothing: prints where `encyclopedia/` disagrees with forever-db, leads to check in game, never a source (`--out <file>`: every entry as JSON) | header |

`dungeons` and `services` read the encyclopedia's output: run them after `bun run encyclopedia`.

## Refresh after a content patch

1. Run `professions`, `instances`, `icons`, `maps`, `seamless`, `exploration`, `dots`, `crates`, `food`, `cheapest`, `encyclopedia`, then `dungeons` and `services`. Not `icon` nor `wowhead`. The pins stay: EG Link's records of a new build are read once `EGLINK_COMMIT` is bumped, on purpose and alone (above), like the other pins.
2. `git diff --stat`: line 1 of every generated file names the new build.
3. Review each diff (next section). Optionally, `bun run crosscheck`: where the encyclopedia and forever-db disagree, leads to check in game.
4. `bun run test`. A dots failure naming a spell key: `dots.md`, "After a content patch".
5. Commit the generated output.
6. Tell the player which `combat.dots` measures are on an older build (`dots.md`, "After a content patch").

## Reviewing a regenerated diff

- Expected: changed values, a few entries added or removed (recipes, ranks, talents).
- Suspect: tables emptied, most entries gone, keys renamed throughout. A DB2 table's columns changed: fix the generator, don't commit.
- Compare with the previous run: line 1 of the generated file in `git diff` (its sources, and the counts a generator writes there), and the console summary. The summary is printed, not saved: before the run to check, run the generator unchanged with `--build <the build on line 1 of its output>` and keep what it prints. What to compare in it: the generator's `.md` file, else its header.
- Binary output can't be read in a diff: `seamless.md` (media PNGs), `dungeons.md` (drawn maps).

## After changing a generator

1. `bun run typecheck`.
2. Rerun it with `--build <the build on line 1 of its output>`: the diff then shows your change alone.
3. Review the diff (section above), and keep the generator's header true.

A new generator also needs: a header like the others', line 1 of its output naming it and the build (`Generated by tools/<name>.ts ... Do not edit.`), StyLua run on its output (`bun run lint` checks generated Lua), its script in `package.json`, its output in `ForeverEnhanced.toc`, its row above and in `AGENTS.md`'s list of generated files. One reading EG Link also writes `EGLINK_SOURCE` on line 1 and `EGLINK_NOTICE` on line 2, and is added to `EGLINK_COMMIT`'s readers above.

# combat.dots: followed spells, marks and measures

- `tools/dots.ts` writes `modules/combat/dots/data.lua`: what the client's data says of the spells in `FOLLOWED` and the marks in `MARKS`. Its header lists what the data holds.
- `modules/combat/dots/measured.lua` (`DoTs.Measured`) is written by hand: what the server adds in its own code, measured in game. Each value has a comment saying how it was measured, or `Unmeasured:` and why it was chosen.
- `bun run test` checks that the two agree ("every followed spell has its attack power measured", `tests/combat/dots_test.lua`).
- What addon code can and can't read in combat: `modules/combat/AGENTS.md`.

## Following a damage over time spell

1. Check it qualifies: cast on the target, ticking evenly. Refused: projectiles (they land, and miss, after the cast: the generator throws), ramping damage (Bane of Agony), health drains (Siphon Life, Devouring Plague).
2. Add the spell ID of one rank to `FOLLOWED` in `tools/dots.ts`, its name in a comment.
3. `bun run dots`. Check its `data.lua` entry: tick, school, spell power, ranks (none for a finishing move), talents, amplifiers.
4. A finishing move (`comboPoints = "spend"`) reads its base damage from its description at run time, one line per combo point: check the description matches `PATTERNS` in `modules/combat/dots/spells.lua` in every locale.
   No other spell can use its description: the client includes the player's talents in the totals (Garrote's 338 is its data's 282 with Opportunity's 20%).
5. `bun run test` fails (`<key>: attack power measured`) until `DoTs.Measured.spells` has `<key> = { attackPower, talentsRaiseBonus }`. `attackPower`: a number, or one per combo point for a finishing move.
6. Measure it (Measuring, below). Above the entry, write how it was measured, like the existing ones: build, attack power, talent ranks, ticks seen, the arithmetic. Or `Unmeasured:` and why the value was chosen.
7. Add the measured ticks to the test "matches the ticks measured in game" in `tests/combat/dots_test.lua`.

## Following a mark

A mark is a finishing move that stores part of the damage the player deals its target, then deals it at once when it ends (Death Mark).

1. Check it qualifies: a finishing move with a duration. The generator throws otherwise.
2. Add the spell ID of one rank to `MARKS` in `tools/dots.ts`, its name in a comment.
3. `bun run dots`. Check in `data.lua`: its `marks` entry (key, duration), and the `strikes` and `strikeTalents` of its class (the direct damage spells it stores).
4. The share it stores and its cap are read from its description at run time, one line per combo point: check the description matches `MARK_PATTERNS` in `modules/combat/dots/spells.lua` in every locale. A finishing strike of its class (Eviscerate) reads its damage the same way: `STRIKE_PATTERNS`.
5. `bun run test` fails (`<key>: what it stores measured`) until `DoTs.Measured.marks` has `<key> = { stores = { <spell key> = <times> } }`: how many times the description's share the mark stores of that effect's ticks. Strikes and white swings are stored once. Every key in `stores` must be a followed spell (`FOLLOWED`).
6. Measure it: the damage it deals when it ends, against what the combat log shows of each hit while it lasts. Write the comment above the entry like Death Mark's.
7. `DoTs.Measured.swingsLanded` is the share of white swings that land, for every mark: its comment says how it was counted.
8. Add tests to `tests/combat/dots_test.lua`, like Death Mark's ("Death Mark stores ...").

## Measuring

The server adds in its own code what the data lacks:

- the attack power share per tick (`attackPower`);
- whether the talents raising the effect also raise what attack and spell power add (`talentsRaiseBonus`);
- a talent bonus measured to differ from the data: `DoTs.Measured.talents` (talent spell ID → spell key → bonus per rank, every rank).

In combat, addon code reads neither the ticks nor attack and spell power. The player reads the ticks; the addon logs the stats out of combat.

1. Install the logger with the `debugging` skill. Log right before the pull, out of combat:
   - `UnitAttackPower("player")`;
   - `GetSpellBonusDamage(school)`, for the spell's school;
   - `DoTs.Stats:GetTalentRank(talentSpellID)`, for each talent in the spell's `data.lua` entry.
   The log's header gives the build.
2. Ask the player to cast the spell on a mob and paste several of its ticks from the game's combat log chat tab, with the combo points spent for a finishing move.
3. Fit the ticks from the base per tick (`data.lua`, or the description line), the talents' multiplier and the attack power share.
   - With a talent raising the damage, `(base + share * AP) * talents` versus `base * talents + share * AP` decides `talentsRaiseBonus`.
   - An unknown share needs two attack power values, or two combo point counts.
4. Record it (step 6 of Following), then clean up the logger as the `debugging` skill says.

## After a content patch

- `bun run test` fails naming a key (`<key>: attack power measured`, `<key>: a followed spell`, `<key>: what it stores measured`, `<key>: a followed mark`): a followed spell was renamed. Rename its key in `measured.lua`.
- Every `spells` and `marks` entry in `measured.lua` not marked `Unmeasured:` names the build it was measured on. Measuring needs the player in game: ask them, or tell them which entries are still on an older build.
- When re-measured: if the ticks still match, update the build in the comment. Otherwise refit, then update the value and its test.

## Armor

- `dots` reads creatures' armor from CMaNGOS's Classic database (`tools/cmangos.ts`, pinned at `CMANGOS_COMMIT`, cached in `tools/.cache/cmangos/`, shared with `encyclopedia` and `dungeons`): the emulator's values, not Blizzard's.
- After bumping the commit, check the armor in game: the header of `modules/combat/dots/armor.lua` says how it was checked.

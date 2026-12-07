// The spells of the encyclopedia: those a player learns, and what teaches them.
//
// Spells are the abilities and recipes of Forever's own SkillLineAbility, in the skill
// lines a player learns from (classes, professions and secondary skills, weapons, armor,
// racials; not languages nor Blizzard's generic and test lines), the client naming them
// (SpellName), never one SkillLineAbility marks as never learned (talent effects, a
// recipe's hidden copy) unless something below teaches it. The lines of things learned only
// from an item or a quest (mounts, companions, runes) give only the spells something kept
// teaches. A spell is filed under one line, the first SkillLineAbility gives it, its ranks
// (SupercedesSpell) under their first rank's: a pet ability, which every family learning
// it lists, stays one spell with all its ranks. The data holds no name: the client names
// each spell, in its language, at run time (database.lua's SPELLS).
//
// What teaches them, by Classic IDs (CMaNGOS's, those of the NPCs and quests kept):
//   trainers   EG Link's trainers (tools/eglink.ts: the services of each trainer players
//              opened, every build merged) for a trainer it saw teach a spell kept, in place
//              of CMaNGOS's rows for it; CMaNGOS's npc_trainer, and npc_trainer_template
//              through creature_template's TrainerTemplateId, for the others (EG Link saw
//              210 of the 494 trainers CMaNGOS gives spells, and 53 it gives none, at
//              EGLINK_COMMIT). A service names the spell learned (on 9431 of the 9434 pairs
//              both have, the same spell), but a pet trainer's names the pet's ability, filed
//              under the hunter's Beast Training spell teaching it (Forever's SpellEffect), and
//              some name a copy of a rank, which the server lists in place of the rank, at its
//              price, to a player who learned the copy (Slam 1310197 for Slam 1464 at Ker
//              Ragetotem): it is the rank of the same name (SpellName) the trainer doesn't list
//              otherwise, which trainers of its class ask that price for.
//              What it doesn't list there is no longer taught there (Cat Form at six of
//              CMaNGOS's 14 druid trainers, an Apprentice alchemist's recipes past 50 skill:
//              the run counts them), but for what a trainer shows only some players, so
//              CMaNGOS's others stay: a weapon master's weapon skills, of which it shows only those the player's class
//              may learn (Hanashi's Staves seen by 9 players, its Bows by 5), and a spell for
//              some of a faction's races (SkillLineAbility's RaceMasks), which a trainer shows
//              only to those races (High Priestess Laurena, seen by one night elf, lists
//              Starshards, not the humans' Feedback). Such a spell EG Link saw at a trainer of a
//              class (the class most of its spells are for alone, below) is taught by the
//              others of that class and faction it saw (the faction of the races' spells each
//              teaches: none for a trainer teaching none) too, at the price there: Laurena
//              and Josetta, both in Stormwind, list the night elves' and the humans' spells.
//              A CMaNGOS row names the spell, or a spell teaching it (SpellEffect's
//              LEARN_SPELL): Classic's teaching spells live on the server, so Forever's
//              client lacks them; Classic Era's client (CLASSIC_ERA_BUILD) still has them,
//              and is needed while EG Link hasn't seen every trainer. Each pair's level and
//              skill rank are its source's (EG Link's level is 0, none, for a spell every
//              player who saw it knew).
//              Its cost is EG Link's, at Neutral, on the newest build it was seen priced
//              (Friendly pays the same, Honored and Revered 90% rounded down, so a price seen
//              only there gives the lowest price it is 90% of: right on every service priced
//              at both; never an Exalted price, never seen, nor a Legacy talent's bartered
//              one). Forever changed most of Classic's prices (CMaNGOS's match the server's
//              on a fifth of the pairs both have), and trainers of different classes
//              ask different prices for a spell (Plate Mail: 23000 at a warrior trainer,
//              15000 at a paladin's), those of one class the same: a trainer's own price
//              gives way to the one a trainer of its class (the class most of its spells are
//              for alone, none for professions and weapon masters) was seen asking on a newer
//              build, and fills it where its own wasn't seen; a trainer EG Link didn't see
//              takes it too, else CMaNGOS's spellcost; a pair neither prices asks what the
//              spell's other trainers do. The run counts the pairs and costs by source.
//              A trainer EG Link didn't see is changed as those of its kind it saw (at least
//              SEEN_OF_KIND): of its class (none for a profession's) and title (CMaNGOS's
//              SubName), CMaNGOS giving them nearly the same spells (SAME_KIND: not a
//              starting zone's trainer, teaching a few, for a city's, nor a portal trainer
//              for another city's). It no longer teaches what none of them lists (Cat Form and
//              Tiger's Fury at Stormwind's druid trainers, Lightwell's ranks 2 and 3 at
//              Ironforge's priest trainers, a Journeyman alchemist's recipes past 50 skill),
//              and teaches what all of them list (Lacerate, Fear Ward), at the price there;
//              but for what a trainer shows only some players (weapon skills, races' spells).
//   items      ItemXItemEffect -> ItemEffect: a learn trigger names the spell itself, a
//              use trigger a spell teaching it (on-use spells that merely cast a class
//              spell, deprecated Classic items, are not teaching).
//   quests     quest_template's RewSpell (the spell, or one teaching it) and RewSpellCast
//              (only a spell teaching it: a buff cast on the player isn't learned).
// Forever changed some quests' rewards (Badlands Reagent Run II teaches its own Greater
// Mender's Potion, not Classic's Restorative Potion) and its own quests are unknown to
// CMaNGOS: EG Link's records of the Forever server's quests (tools/eglink.ts, its quests'
// rewards) come first, for a quest they give a spell teaching something: the spells its reward
// window shows (displaySpells, as RewSpell: the spell, or one teaching it; one shown as an aura, a
// buff, only one teaching it) and the spell cast on the player (spellId, as RewSpellCast: only
// one teaching it), compared with CMaNGOS's on the quests both have (spellId is RewSpellCast on
// 208, displaySpells hold RewSpell on 58, at EGLINK_COMMIT). The window shows every spell taught
// (Path of Defense's three). A spell of the server teaches what Forever's SpellEffect says, Classic
// Era's only for a spell Forever's has no row teaching with (Forever's Greater Mender's Potion).
// A quest whose spells none of those teach, or that EG Link lacks, keeps CMaNGOS's (the run
// counts them). Wowhead's quest pages, which came between the two, are no longer read: EG
// Link's records give every reward spell they gave.
// Recipes' products and reagents are Forever's (SpellEffect's CREATE_ITEM, SpellReagents).

import type { Trainer as EgTrainer, QuestRewards, TrainerService } from "../eglink";
import { integer, parseCsv, type Row } from "../wago";
import { type Counts, count, listOf, sorted } from "./lists";

/** Classic Era's client: the teaching spells CMaNGOS's trainers name (Forever's client lacks them). */
export const CLASSIC_ERA_BUILD = "1.15.9.70576";

// SkillLine.CategoryID of the lines kept: weapons (6), class lines and pets (7), armor (8),
// secondary skills and racials (9), professions (11). Not languages (10), Blizzard's
// generic lines (12) nor event ones (0).
const KEPT_CATEGORIES = new Set([6, 7, 8, 9, 11]);
const CLASS_CATEGORY = 7;
const WEAPON_CATEGORY = 6;
const PROFESSION_CATEGORY = 11;
// Lines whose spells are only learned from an item or a quest: kept only when one we keep
// teaches them (Forever's client lists every mount and companion of later expansions).
// Mounts, Companions, Engraving, Runes, Meditation, Explorer Imp.
const TAUGHT_ONLY_LINES = new Set([777, 778, 2851, 2853, 2885, 2898]);
// The hunter's line of the pet abilities a pet trainer teaches.
const BEAST_TRAINING = 261;
// SkillLineAbility.AcquireMethod of a spell never learned (a talent's effect).
const NEVER_LEARNED = 3;
// The races Forever's players are, by faction, as SkillLineAbility's RaceMasks (ChrRaces'
// PlayableRaceBit: encyclopedia.ts's FOREVER_ALLIANCE_RACES and FOREVER_HORDE_RACES).
const FOREVER_FACTIONS = [[1n, 4n, 8n, 64n, 1n << 32n], [2n, 16n, 32n, 128n, 1n << 33n]].map((races) =>
    races.reduce((a, b) => a | b),
);
// A trainer EG Link didn't see is changed as those of its kind it saw, when it saw at least
// this many (one is one player's view)...
const SEEN_OF_KIND = 2;
// ...of those CMaNGOS gives nearly the same spells: this share of the spells either teaches
// (a city's druid trainers 0.97, a starting zone's and a city's 0.03).
const SAME_KIND = 0.8;

const EFFECT_CREATE_ITEM = 24;
const EFFECT_LEARN_SPELL = 36;
// ItemEffect.TriggerType.
const TRIGGER_ON_USE = 0;
const TRIGGER_LEARN = 6;
const REAGENT_SLOTS = 8;
// EG Link's displaySpells type of a buff the quest casts, learned by no one (QuestCompleteSpellType 4, Aura).
const DISPLAY_SPELL_AURA = 4;
// EG Link's trainer prices by standing: Neutral, Friendly, and Honored and Revered (90%).
const NEUTRAL = "4";
const FRIENDLY = "5";
const DISCOUNTED = ["6", "7"];

/**
 * The DB2 tables read, as CSV: Forever's, but classicSpellEffect. Those encyclopedia.ts
 * reads too come parsed, once for both.
 */
export type SpellTables = {
    skillLine: Row[];
    skillLineFrFR: string;
    skillLineAbility: Row[];
    skillRaceClassInfo: string;
    spellName: string;
    spellLevels: string;
    spellEffect: Row[];
    spellReagents: string;
    itemEffect: string;
    itemXItemEffect: string;
    classicSpellEffect: string;
};

/** CMaNGOS's rows read. */
export type SpellRows = {
    npcTrainer: Row[];
    npcTrainerTemplate: Row[];
    creatures: Map<number, Row>;
    quests: Row[];
};

export type Trainer = { npc: number; cost: number; level: number; skillRank: number };

export type Spell = {
    id: number;
    line: number;
    /** The classes (bit classID - 1) learning it; 0 for every class. */
    classMask: number;
    level: number;
    skillRank: number;
    trainers: Trainer[];
    items: number[];
    quests: number[];
    /** [item, count] */
    creates: [number, number][];
    reagents: [number, number][];
};

export type SkillName = { name: string; french: string };

export type Spells = {
    spells: Map<number, Spell>;
    skills: Map<number, SkillName>;
    teachesOfNpc: Map<number, number[]>;
    teachesOfItem: Map<number, number[]>;
    createdByOfItem: Map<number, number[]>;
    /** [spell, count]: the recipes needing an item, by skill line, then skill rank, then ID. */
    reagentForOfItem: Map<number, [number, number][]>;
    rewardSpellsOfQuest: Map<number, number[]>;
    counts: Counts;
};

type Kept = { items: Set<number>; npcs: Set<number>; quests: Set<number> };

/**
 * From a SpellEffect table: spell -> the spells it teaches (LEARN_SPELL), and spell -> the
 * items it creates (CREATE_ITEM), [item, count].
 */
function spellEffects(rows: Row[]) {
    const learned = new Map<number, number[]>();
    const creates = new Map<number, [number, number][]>();
    for (const row of rows) {
        const effect = integer(row, "Effect");
        if ((effect !== EFFECT_LEARN_SPELL && effect !== EFFECT_CREATE_ITEM) || integer(row, "DifficultyID") !== 0) {
            continue;
        }
        const spell = integer(row, "SpellID");
        if (effect === EFFECT_LEARN_SPELL) {
            listOf(learned, spell).push(integer(row, "EffectTriggerSpell"));
            continue;
        }
        const item = integer(row, "EffectItemType");
        if (item > 0) {
            listOf(creates, spell).push([item, Math.max(1, Math.round(Number(row.EffectBasePointsF)))]);
        }
    }
    return { learned, creates };
}

/** From a SpellEffect table: spell -> the spells it teaches (LEARN_SPELL). */
export function taughtSpells(rows: Row[]): Map<number, number[]> {
    return spellEffects(rows).learned;
}

type Candidate = { line: number; classMask: number; skillRank: number; learnable: boolean; crafted: boolean };

export function collectSpells(
    tables: SpellTables,
    rows: SpellRows,
    kept: Kept,
    isPlaceholder: (name: string) => boolean,
    /** EG Link's rewards of each quest the Forever server described. */
    egRewards: Map<number, QuestRewards>,
    /** EG Link's trainers: the services of each trainer players opened. */
    egTrainers: Map<number, EgTrainer>,
): Spells {
    const counts: Counts = {};

    // Skill lines, and the classes each is for.
    const lines = new Map<number, Row>();
    for (const row of tables.skillLine) {
        if (KEPT_CATEGORIES.has(integer(row, "CategoryID")) && !isPlaceholder(row.DisplayName_lang)) {
            lines.set(integer(row, "ID"), row);
        }
    }
    const lineClasses = new Map<number, number>();
    for (const row of parseCsv(tables.skillRaceClassInfo)) {
        const line = integer(row, "SkillID");
        const mask = integer(row, "ClassMask");
        lineClasses.set(line, mask === -1 ? -1 : (lineClasses.get(line) ?? 0) | Math.max(mask, 0));
    }
    // Every playable class: those a class line is for.
    let allClasses = 0;
    for (const [id, row] of lines) {
        const mask = lineClasses.get(id) ?? 0;
        if (integer(row, "CategoryID") === CLASS_CATEGORY && mask > 0 && (mask & (mask - 1)) === 0) {
            allClasses |= mask;
        }
    }
    const classesOf = (mask: number) => {
        const classes = mask === -1 ? allClasses : mask & allClasses;
        return classes === allClasses ? 0 : classes;
    };

    // Candidates: each spell's first row (a learnable one first) in a kept line.
    const spellNames = new Map(parseCsv(tables.spellName).map((row) => [integer(row, "ID"), row.Name_lang]));
    const candidates = new Map<number, Candidate>();
    const placeholders = new Set<number>();
    // Each spell's races (SkillLineAbility's RaceMasks over its rows in kept lines; 0 for every race).
    const raceMasks = new Map<number, bigint>();
    for (const row of tables.skillLineAbility) {
        const spell = integer(row, "Spell");
        const line = integer(row, "SkillLine");
        const lineRow = lines.get(line);
        const name = spellNames.get(spell);
        // (Blizzard's internal spells: "Tamed Pet Passive (DND)")
        if (name !== undefined && isPlaceholder(name)) {
            placeholders.add(spell);
        }
        if (!lineRow || name === undefined || placeholders.has(spell)) {
            continue;
        }
        // (0: every race; a spell any of whose rows is for every race is)
        const raceMask =
            BigInt.asUintN(32, BigInt(integer(row, "RaceMasks_0"))) |
            (BigInt.asUintN(32, BigInt(integer(row, "RaceMasks_1"))) << 32n);
        const races = raceMasks.get(spell);
        raceMasks.set(spell, races === 0n || raceMask === 0n ? 0n : (races ?? 0n) | raceMask);
        const learnable = integer(row, "AcquireMethod") !== NEVER_LEARNED && !TAUGHT_ONLY_LINES.has(line);
        const known = candidates.get(spell);
        if (known && (known.learnable || !learnable)) {
            continue;
        }
        const ownMask = integer(row, "ClassMask");
        const category = integer(lineRow, "CategoryID");
        // A recipe: a profession's, or a secondary skill's leveled one (First Aid, Cooking).
        const crafted = category === PROFESSION_CATEGORY || integer(row, "TrivialSkillLineRankHigh") > 0;
        candidates.set(spell, {
            line,
            classMask: classesOf(ownMask !== 0 ? ownMask : (lineClasses.get(line) ?? 0)),
            skillRank: crafted ? integer(row, "MinSkillLineRank") : 0,
            learnable,
            crafted,
        });
    }

    // A rank is filed under its first rank's line. A pet ability has a row in the line of
    // every family learning it, and a family learning it from a later rank (bats' Dive)
    // has rows for those only: the first row of each rank isn't always in the same line,
    // and the client lists a spell's ranks within one line (database.lua's GetSpellRanks).
    const previousRank = new Map<number, number>();
    for (const row of tables.skillLineAbility) {
        const previous = integer(row, "SupercedesSpell");
        if (previous > 0) {
            previousRank.set(integer(row, "Spell"), previous);
        }
    }
    for (const [spell, candidate] of candidates) {
        let first = spell;
        for (const seen = new Set<number>(); previousRank.has(first) && !seen.has(first); ) {
            seen.add(first);
            first = previousRank.get(first)!;
        }
        const firstRank = candidates.get(first);
        if (firstRank && firstRank.line !== candidate.line) {
            candidate.line = firstRank.line;
            count(counts, "ranks filed under their first rank's line");
        }
    }

    count(counts, "spells with a placeholder name", placeholders.size);

    // What a spell teaches: itself (when `direct`) if a candidate, else the candidates
    // it learns (Forever's SpellEffect, then Classic Era's).
    const { learned, creates } = spellEffects(tables.spellEffect);
    const classicLearned = spellEffects(parseCsv(tables.classicSpellEffect)).learned;
    const learnedFrom = (spell: number) => [...(learned.get(spell) ?? []), ...(classicLearned.get(spell) ?? [])];
    const teaches = (spell: number, direct: boolean): number[] => {
        if (direct && candidates.has(spell)) {
            return [spell];
        }
        return sorted(learnedFrom(spell)).filter((id) => candidates.has(id));
    };
    // The same for a spell of Forever's server (EG Link's): Classic Era's SpellEffect only for
    // a spell Forever's teaches nothing with (Forever's 366567 teaches its own Greater Mender's
    // Potion, Classic Era's the Restorative Potion).
    const serverTeaches = (spell: number, direct: boolean): number[] => {
        if (direct && candidates.has(spell)) {
            return [spell];
        }
        const taught = learned.get(spell) ?? classicLearned.get(spell) ?? [];
        return sorted(taught).filter((id) => candidates.has(id));
    };

    // Trainers: CMaNGOS's rows (Classic's), each trainer's spells with what it asks for them.
    const classicPairs = new Map<number, Map<number, Trainer>>();
    const templates = new Map<number, Row[]>();
    for (const row of rows.npcTrainerTemplate) {
        listOf(templates, Number(row.entry)).push(row);
    }
    const trainerRows = new Map<number, Row[]>();
    for (const row of rows.npcTrainer) {
        listOf(trainerRows, Number(row.entry)).push(row);
    }
    for (const [npc, creature] of rows.creatures) {
        const template = Number(creature.TrainerTemplateId);
        if (template > 0) {
            listOf(trainerRows, npc).push(...(templates.get(template) ?? []));
        }
    }
    for (const [npc, list] of trainerRows) {
        if (!kept.npcs.has(npc)) {
            count(counts, "trainer rows of NPCs left out", list.length);
            continue;
        }
        for (const row of list) {
            const spell = Number(row.spell);
            const spells = teaches(spell, true);
            if (spells.length === 0) {
                // (Classic's teaching spells aren't in Forever's SpellName: what they teach is)
                const taught = [spell, ...learnedFrom(spell)];
                count(
                    counts,
                    taught.some((id) => spellNames.has(id))
                        ? "trainer rows teaching spells left out"
                        : "trainer rows of spells Forever lacks",
                );
            }
            const pairs = classicPairs.get(npc) ?? new Map<number, Trainer>();
            classicPairs.set(npc, pairs);
            for (const taught of spells) {
                if (!pairs.has(taught)) {
                    pairs.set(taught, {
                        npc,
                        cost: Number(row.spellcost),
                        level: Number(row.reqlevel),
                        skillRank: Number(row.reqskillvalue),
                    });
                }
            }
        }
    }
    // Then EG Link's (the server's) in place of them for each trainer it saw teach something: its
    // services. A service names the spell learned; a pet trainer's names the pet's ability (Pet -
    // Generic's Great Stamina, 4187), which the hunter learns as the Beast Training spell teaching
    // it (Forever's SpellEffect: 4195, as CMaNGOS's rows name it).
    const beastTraining = new Map<number, number[]>();
    for (const [teacher, taught] of learned) {
        if (candidates.get(teacher)?.line === BEAST_TRAINING) {
            taught.filter((id) => candidates.has(id)).forEach((id) => listOf(beastTraining, id).push(teacher));
        }
    }
    // (a pair's price: -1 until filled below when the trainer's own wasn't seen; `priced`, the
    // build its own was seen on)
    const serverPairs = new Map<number, Map<number, Trainer & { priced?: string }>>();
    // (the services of spells not kept, by trainer: a rank's copies among them, below)
    const unknown = new Map<number, TrainerService[]>();
    for (const [npc, trainer] of egTrainers) {
        if (!kept.npcs.has(npc)) {
            count(counts, "EG Link's trainers left out");
            continue;
        }
        const pairs = new Map<number, Trainer & { priced?: string }>();
        for (const service of Object.values(trainer.services)) {
            const teachers = sorted(beastTraining.get(service.spellId));
            const spells = teachers.length > 0 ? teachers : serverTeaches(service.spellId, true);
            if (spells.length === 0) {
                listOf(unknown, npc).push(service);
                continue;
            }
            if (teachers.length > 0) {
                count(counts, "EG Link's pet abilities filed under Beast Training");
            }
            const price = neutralCost(service);
            for (const taught of spells) {
                if (!pairs.has(taught)) {
                    pairs.set(taught, {
                        npc,
                        cost: price?.cost ?? -1,
                        level: service.level,
                        skillRank: service.skillRank,
                        priced: price?.build,
                    });
                }
            }
        }
        if (pairs.size > 0) {
            serverPairs.set(npc, pairs);
        }
    }
    // Whether a spell is for some, not all, of a faction's races: a trainer, whose players are of
    // one faction, shows it only to those of its races (Feedback, humans').
    const raceRestricted = (spell: number) => {
        const mask = raceMasks.get(spell) ?? 0n;
        return mask !== 0n && FOREVER_FACTIONS.some((races) => (mask & races) !== 0n && (mask & races) !== races);
    };
    // A trainer's class: the one most of its spells are for alone (0 for none: a profession's,
    // a weapon master's). Trainers of different classes ask different prices for a spell (Plate
    // Mail: 23000 at a warrior trainer, 15000 at a paladin's), those of one class the same.
    const classOf = (pairs: Map<number, Trainer>) =>
        mostCommon(
            [...pairs.keys()]
                .map((spell) => candidates.get(spell)!.classMask)
                .filter((mask) => mask > 0 && (mask & (mask - 1)) === 0),
        );
    // What the server asks for a spell at a trainer of a class: the most common price on the
    // newest build EG Link saw one there (Forever changes prices between builds: Blizzard, 2000
    // then 2100).
    const latest = new Map<string, { build: string; costs: number[] }>();
    for (const pairs of serverPairs.values()) {
        const kind = classOf(pairs);
        for (const [spell, { cost, priced }] of pairs) {
            if (priced === undefined) {
                continue;
            }
            const key = `${kind}:${spell}`;
            const known = latest.get(key);
            const order = known ? compareBuilds(priced, known.build) : 1;
            if (order > 0) {
                latest.set(key, { build: priced, costs: [cost] });
            } else if (order === 0) {
                known!.costs.push(cost);
            }
        }
    }
    const priceAt = (kind: number, spell: number) => {
        const known = latest.get(`${kind}:${spell}`);
        return known && { build: known.build, cost: mostCommon(known.costs) };
    };
    // A copy of a rank the server lists in place of the rank, at its price, to a player who
    // learned the copy (Slam 1310197 at Ker Ragetotem, in place of Slam 1464; Charge 1240289 at
    // Wu Shen, in place of 11578): the rank of the same name the trainer doesn't list otherwise,
    // which trainers of its class ask that price for.
    const named = new Map<string, number[]>();
    for (const id of candidates.keys()) {
        listOf(named, spellNames.get(id)!).push(id);
    }
    for (const [npc, services] of unknown) {
        const pairs = serverPairs.get(npc);
        const kind = pairs ? classOf(pairs) : 0;
        for (const service of services) {
            const price = neutralCost(service);
            const ranks = (named.get(spellNames.get(service.spellId) ?? "") ?? []).filter(
                (id) =>
                    candidates.get(id)!.classMask === kind &&
                    !pairs?.has(id) &&
                    priceAt(kind, id)?.cost === price?.cost,
            );
            if (kind === 0 || price === undefined || ranks.length !== 1) {
                count(counts, "EG Link's services teaching spells left out");
                continue;
            }
            count(counts, "EG Link's copies of a rank, filed under the rank");
            pairs!.set(ranks[0], {
                npc,
                cost: price.cost,
                level: service.level,
                skillRank: service.skillRank,
                priced: price.build,
            });
        }
    }
    // A trainer's faction (an index of FOREVER_FACTIONS): that of the races' spells it teaches
    // (EG Link's and CMaNGOS's), undefined for none or both.
    const factionOf = (...lists: (Map<number, Trainer> | undefined)[]) => {
        const found = new Set<number>();
        for (const spell of lists.flatMap((pairs) => [...(pairs?.keys() ?? [])])) {
            const mask = raceMasks.get(spell) ?? 0n;
            const factions = FOREVER_FACTIONS.flatMap((races, i) => ((mask & races) !== 0n ? [i] : []));
            if (raceRestricted(spell) && factions.length === 1) {
                found.add(factions[0]);
            }
        }
        return found.size === 1 ? [...found][0] : undefined;
    };
    // The races' spells EG Link saw at the trainers of a class and faction (`<class>:<faction>`),
    // at the highest level and skill rank seen: each teaches them all (Laurena, in Stormwind, the
    // night elves' Starshards; Josetta, there too, the humans' Feedback), showing a player only
    // those of their race.
    const raceSpells = new Map<string, Map<number, Trainer>>();
    for (const [npc, pairs] of serverPairs) {
        const kind = classOf(pairs);
        const faction = factionOf(pairs, classicPairs.get(npc));
        if (kind === 0 || faction === undefined) {
            continue;
        }
        const spells = raceSpells.get(`${kind}:${faction}`) ?? new Map<number, Trainer>();
        raceSpells.set(`${kind}:${faction}`, spells);
        for (const [spell, { level, skillRank }] of pairs) {
            if (raceRestricted(spell)) {
                const known = spells.get(spell);
                spells.set(spell, {
                    npc: 0,
                    cost: -1,
                    level: Math.max(level, known?.level ?? 0),
                    skillRank: Math.max(skillRank, known?.skillRank ?? 0),
                });
            }
        }
    }
    // What a trainer shows only some players: a weapon master the weapon skills of the
    // player's class, a class trainer the spells of the player's race.
    const shownToSome = (spell: number) =>
        integer(lines.get(candidates.get(spell)!.line)!, "CategoryID") === WEAPON_CATEGORY || raceRestricted(spell);
    // The trainers EG Link saw, by class (none for a profession's) and title (CMaNGOS's
    // SubName): EG Link's spells and CMaNGOS's.
    const subName = (npc: number) => rows.creatures.get(npc)?.SubName ?? "";
    const seenOfKind = new Map<string, { classic: Map<number, Trainer>; server: Map<number, Trainer> }[]>();
    for (const [npc, server] of serverPairs) {
        const classic = classicPairs.get(npc) ?? new Map<number, Trainer>();
        listOf(seenOfKind, `${classOf(server)}:${subName(npc)}`).push({ classic, server });
    }
    const trainersOf = new Map<number, Trainer[]>();
    for (const npc of sorted([...classicPairs.keys(), ...serverPairs.keys()])) {
        const classic = classicPairs.get(npc) ?? new Map<number, Trainer>();
        const server = serverPairs.get(npc);
        count(counts, server ? "trainers from EG Link" : "trainers from CMaNGOS");
        if (!server) {
            // A trainer EG Link didn't see: CMaNGOS's spells, changed as at those of its kind EG
            // Link saw (Cat Form gone, Lacerate added), at the server's price at a trainer of its
            // class where EG Link saw one.
            const kind = classOf(classic);
            const seen = (seenOfKind.get(`${kind}:${subName(npc)}`) ?? [])
                .filter((other) => overlap(other.classic, classic) >= SAME_KIND)
                .map((other) => other.server);
            const changed = seen.length >= SEEN_OF_KIND;
            for (const spell of changed ? [...classic.keys()] : []) {
                if (!shownToSome(spell) && !seen.some((pairs) => pairs.has(spell))) {
                    count(counts, "CMaNGOS's pairs no trainer of its kind EG Link saw lists (left out)");
                    classic.delete(spell);
                }
            }
            for (const spell of changed ? seen[0].keys() : []) {
                const pairs = seen.map((other) => other.get(spell));
                if (classic.has(spell) || shownToSome(spell) || pairs.some((pair) => !pair)) {
                    continue;
                }
                count(counts, "pairs every trainer of its kind EG Link saw lists (added)");
                listOf(trainersOf, spell).push({
                    npc,
                    cost: priceAt(kind, spell)?.cost ?? -1,
                    level: Math.max(...pairs.map((pair) => pair!.level)),
                    skillRank: Math.max(...pairs.map((pair) => pair!.skillRank)),
                });
            }
            for (const [spell, trainer] of classic) {
                const price = priceAt(kind, spell);
                count(counts, "trainer->spell pairs from CMaNGOS (EG Link didn't see the trainer)");
                count(
                    counts,
                    price
                        ? "CMaNGOS's pairs' costs: a trainer of its class's (EG Link's)"
                        : "CMaNGOS's pairs' costs: CMaNGOS's",
                );
                if (price && price.cost !== trainer.cost) {
                    count(counts, "CMaNGOS's pairs' costs EG Link changes");
                    trainer.cost = price.cost;
                }
                listOf(trainersOf, spell).push(trainer);
            }
            continue;
        }
        // A trainer shows only what the player's class and race may learn: a weapon master
        // the weapon skills of the class (Ilyenia Moonfire, seen by one player, lists Staves,
        // Daggers and Fist Weapons, not Bows nor Thrown), a class trainer the spells of the
        // race (High Priestess Laurena, seen by one night elf, lists Starshards, not the
        // humans' Feedback): CMaNGOS's others are kept.
        const kind = classOf(server);
        for (const [spell, trainer] of classic) {
            if (server.has(spell)) {
                continue;
            }
            const unseen =
                integer(lines.get(candidates.get(spell)!.line)!, "CategoryID") === WEAPON_CATEGORY
                    ? "CMaNGOS's weapon skills EG Link's weapon master doesn't list (kept)"
                    : raceRestricted(spell)
                      ? "CMaNGOS's races' spells EG Link's trainer doesn't list (kept)"
                      : undefined;
            if (unseen === undefined) {
                count(counts, "CMaNGOS's trainer->spell pairs EG Link's trainer doesn't list (left out)");
                continue;
            }
            const price = priceAt(kind, spell);
            count(counts, unseen);
            if (price && price.cost !== trainer.cost) {
                count(counts, "CMaNGOS's pairs' costs EG Link changes");
                trainer.cost = price.cost;
            }
            listOf(trainersOf, spell).push(trainer);
        }
        for (const [spell, { priced, ...trainer }] of server) {
            const old = classic.get(spell);
            count(
                counts,
                old
                    ? "trainer->spell pairs from EG Link, CMaNGOS's too"
                    : "trainer->spell pairs from EG Link, CMaNGOS lacks",
            );
            // Its own price unless a trainer of its class was seen asking another on a newer
            // build; for a service it saw no price for, a trainer of its class's, else CMaNGOS's.
            const newest = priceAt(kind, spell);
            const stale =
                priced !== undefined && compareBuilds(newest!.build, priced) > 0 && newest!.cost !== trainer.cost;
            const cost = priced !== undefined && !stale ? trainer.cost : (newest?.cost ?? old?.cost);
            count(
                counts,
                priced !== undefined
                    ? stale
                        ? "EG Link's pairs' costs: newer at a trainer of its class"
                        : "EG Link's pairs' costs: the trainer's own"
                    : newest
                      ? "EG Link's pairs' costs: a trainer of its class's (its own unseen)"
                      : cost !== undefined
                        ? "EG Link's pairs' costs: CMaNGOS's"
                        : "EG Link's pairs' costs: the spell's other trainers'",
            );
            trainer.cost = cost ?? -1;
            if (old && cost !== undefined) {
                count(
                    counts,
                    old.cost === cost
                        ? "EG Link's pairs' costs, the same as CMaNGOS's"
                        : "EG Link's pairs' costs, other than CMaNGOS's",
                );
            }
            listOf(trainersOf, spell).push(trainer);
        }
        // The races' spells EG Link saw at the other trainers of its class and faction, at
        // their price there.
        const faction = factionOf(server, classic);
        const others = kind === 0 || faction === undefined ? undefined : raceSpells.get(`${kind}:${faction}`);
        for (const [spell, seen] of others ?? []) {
            if (server.has(spell) || classic.has(spell)) {
                continue;
            }
            count(counts, "races' spells EG Link saw at another trainer of its class and faction (added)");
            listOf(trainersOf, spell).push({ ...seen, npc, cost: priceAt(kind, spell)?.cost ?? -1 });
        }
    }
    // A trainer whose price nothing gives asks what the spell's other trainers do.
    for (const trainers of trainersOf.values()) {
        const usual = mostCommon(trainers.map(({ cost }) => cost).filter((cost) => cost >= 0));
        trainers.filter(({ cost }) => cost < 0).forEach((trainer) => (trainer.cost = usual));
    }

    // Recipe items, books and the like.
    const itemsOf = new Map<number, number[]>();
    const effects = new Map(parseCsv(tables.itemEffect).map((row) => [integer(row, "ID"), row]));
    for (const row of parseCsv(tables.itemXItemEffect)) {
        const item = integer(row, "ItemID");
        const effect = effects.get(integer(row, "ItemEffectID"));
        const trigger = effect ? integer(effect, "TriggerType") : -1;
        if (!effect || !kept.items.has(item) || (trigger !== TRIGGER_LEARN && trigger !== TRIGGER_ON_USE)) {
            continue;
        }
        for (const spell of teaches(integer(effect, "SpellID"), trigger === TRIGGER_LEARN)) {
            listOf(itemsOf, spell).push(item);
        }
    }

    // Quest rewards: CMaNGOS's (Classic's).
    const rewardsOf = new Map<number, number[]>();
    for (const row of rows.quests) {
        const quest = Number(row.entry);
        if (!kept.quests.has(quest)) {
            continue;
        }
        const spells = sorted([
            ...(Number(row.RewSpell) > 0 ? teaches(Number(row.RewSpell), true) : []),
            ...(Number(row.RewSpellCast) > 0 ? teaches(Number(row.RewSpellCast), false) : []),
        ]);
        if (spells.length > 0) {
            rewardsOf.set(quest, spells);
        }
    }
    // Then EG Link's (the server's) in their place, for the quests it gives a spell teaching
    // something: the spells its reward window shows (displaySpells: the spell, or one teaching
    // it; a buff's only one teaching it), and the spell cast on the player (spellId, as
    // CMaNGOS's RewSpellCast: only one teaching it).
    const fromEgLink = new Set<number>();
    for (const [quest, rewards] of egRewards) {
        if (!kept.quests.has(quest)) {
            continue;
        }
        const spells = sorted([
            ...new Set([
                ...(rewards.displaySpells ?? []).flatMap((shown) =>
                    serverTeaches(shown.spellId, shown.type !== DISPLAY_SPELL_AURA),
                ),
                ...(rewards.spellId ? serverTeaches(rewards.spellId, false) : []),
            ]),
        ]);
        const known = rewardsOf.get(quest) ?? [];
        if (spells.length === 0) {
            if (known.length > 0) {
                count(counts, "quests whose reward EG Link doesn't show");
            }
            continue;
        }
        const same = spells.length === known.length && spells.every((spell) => known.includes(spell));
        count(
            counts,
            same
                ? "quests whose reward EG Link confirms"
                : known.length > 0
                  ? "quests whose reward EG Link changes"
                  : "quests EG Link gives a reward",
        );
        rewardsOf.set(quest, spells);
        fromEgLink.add(quest);
    }
    const questsOf = new Map<number, number[]>();
    for (const [quest, spells] of rewardsOf) {
        if (!fromEgLink.has(quest) && !egRewards.has(quest)) {
            count(counts, "quests whose reward is CMaNGOS's alone");
        }
        for (const spell of spells) {
            listOf(questsOf, spell).push(quest);
        }
    }

    // Levels, products and reagents.
    const levels = new Map<number, number>();
    for (const row of parseCsv(tables.spellLevels)) {
        if (integer(row, "DifficultyID") === 0) {
            levels.set(integer(row, "SpellID"), integer(row, "SpellLevel") || integer(row, "BaseLevel"));
        }
    }
    const reagents = new Map<number, [number, number][]>();
    for (const row of parseCsv(tables.spellReagents)) {
        const list = listOf(reagents, integer(row, "SpellID"));
        for (let slot = 0; slot < REAGENT_SLOTS; slot++) {
            const item = integer(row, `Reagent_${slot}`);
            const quantity = integer(row, `ReagentCount_${slot}`);
            if (item <= 0 || quantity <= 0) {
                continue;
            }
            const same = list.find(([reagent]) => reagent === item);
            if (same) {
                same[1] += quantity;
            } else {
                list.push([item, quantity]);
            }
        }
    }

    // The spells kept, and the inverse links (by ID, so each list is ascending, a spell once).
    const spells = new Map<number, Spell>();
    const teachesOfNpc = new Map<number, number[]>();
    const teachesOfItem = new Map<number, number[]>();
    const createdByOfItem = new Map<number, number[]>();
    const reagentForOfItem = new Map<number, [number, number][]>();
    const rewardSpellsOfQuest = new Map<number, number[]>();
    const keptItems = (list: [number, number][] | undefined) => (list ?? []).filter(([item]) => kept.items.has(item));
    for (const [id, candidate] of [...candidates].sort((a, b) => a[0] - b[0])) {
        const trainers = (trainersOf.get(id) ?? []).sort((a, b) => a.npc - b.npc);
        const items = sorted(itemsOf.get(id));
        const quests = sorted(questsOf.get(id));
        const taught = trainers.length > 0 || items.length > 0 || quests.length > 0;
        if (!candidate.learnable && !taught) {
            const onlyTaught = TAUGHT_ONLY_LINES.has(candidate.line);
            count(counts, onlyTaught ? "spells only items teach, none kept" : "spells never learned");
            continue;
        }
        const trainerLevels = trainers.map((trainer) => trainer.level).filter((level) => level > 0);
        const trainerRanks = trainers.map((trainer) => trainer.skillRank).filter((rank) => rank > 0);
        const spell: Spell = {
            id,
            line: candidate.line,
            classMask: candidate.classMask,
            level: levels.get(id) || (trainerLevels.length > 0 ? Math.min(...trainerLevels) : 0),
            skillRank:
                candidate.skillRank ||
                (candidate.crafted && trainerRanks.length > 0 ? Math.min(...trainerRanks) : 0),
            trainers,
            items,
            quests,
            creates: keptItems(creates.get(id)),
            reagents: keptItems(reagents.get(id)),
        };
        spells.set(id, spell);
        trainers.forEach((trainer) => listOf(teachesOfNpc, trainer.npc).push(id));
        items.forEach((item) => listOf(teachesOfItem, item).push(id));
        quests.forEach((quest) => listOf(rewardSpellsOfQuest, quest).push(id));
        new Set(spell.creates.map(([item]) => item)).forEach((item) => listOf(createdByOfItem, item).push(id));
        spell.reagents.forEach(([item, quantity]) => listOf(reagentForOfItem, item).push([id, quantity]));
        count(counts, trainers.length > 0 ? "with a trainer" : "without a trainer");
        if (items.length > 0) {
            count(counts, "taught by an item");
        }
        if (quests.length > 0) {
            count(counts, "rewarded by a quest");
        }
    }
    // A trainer's spells by the level they ask, then ID.
    for (const list of teachesOfNpc.values()) {
        list.sort((a, b) => spells.get(a)!.level - spells.get(b)!.level || a - b);
    }
    // An item's recipes by skill line, then the skill rank they need, then ID.
    const spell = (id: number) => spells.get(id)!;
    for (const list of reagentForOfItem.values()) {
        list.sort(([a], [b]) => spell(a).line - spell(b).line || spell(a).skillRank - spell(b).skillRank || a - b);
    }

    const french = new Map(parseCsv(tables.skillLineFrFR).map((row) => [integer(row, "ID"), row.DisplayName_lang]));
    const skills = new Map<number, SkillName>();
    for (const line of sorted([...spells.values()].map((spell) => spell.line))) {
        skills.set(line, { name: lines.get(line)!.DisplayName_lang, french: french.get(line) ?? "" });
    }
    return {
        spells,
        skills,
        teachesOfNpc,
        teachesOfItem,
        createdByOfItem,
        reagentForOfItem,
        rewardSpellsOfQuest,
        counts,
    };
}

/** The cost most of a spell's trainers ask (the lowest of the most common): its `cost` field. */
export function usualCost(spell: Spell): number {
    return mostCommon(spell.trainers.map(({ cost }) => cost));
}

/** The lowest of the most common values (0 for none). */
function mostCommon(values: number[]): number {
    const times = new Map<number, number>();
    for (const value of values) {
        times.set(value, (times.get(value) ?? 0) + 1);
    }
    let common = 0;
    let most = 0;
    for (const [value, seen] of [...times].sort((a, b) => a[0] - b[0])) {
        if (seen > most) {
            common = value;
            most = seen;
        }
    }
    return common;
}

/** The share of the keys either map has that both have (0 for none). */
function overlap(a: Map<number, unknown>, b: Map<number, unknown>): number {
    const both = [...a.keys()].filter((key) => b.has(key)).length;
    const either = a.size + b.size - both;
    return either === 0 ? 0 : both / either;
}

/** Negative when build `a` is older than `b`, positive when newer. */
const compareBuilds = (a: string, b: string) => a.localeCompare(b, undefined, { numeric: true });

/**
 * What a trainer EG Link saw asks for a service at Neutral, from the newest build pricing it, or
 * undefined. Friendly pays as much as Neutral, Honored and Revered 90% rounded down (measured on
 * every service priced at several standings; no Exalted price was ever seen): a discounted price
 * gives the lowest price it is 90% of, the Neutral one on every service priced at both.
 */
function neutralCost(service: TrainerService): { cost: number; build: string } | undefined {
    const builds = [...new Set(Object.values(service.costBuilds))].sort((a, b) => compareBuilds(b, a));
    for (const build of builds) {
        const at = (standing: string) =>
            service.costBuilds[standing] === build ? service.costs?.[standing] : undefined;
        const plain = at(NEUTRAL) ?? at(FRIENDLY);
        if (plain !== undefined) {
            return { cost: plain, build };
        }
        const discounted = DISCOUNTED.map(at).find((cost) => cost !== undefined);
        if (discounted !== undefined) {
            return { cost: Math.floor((discounted * 10 + 8) / 9), build };
        }
    }
    return undefined;
}

// The spells of the encyclopedia: those a player learns, and what teaches them.
//
// Spells are the abilities and recipes of Forever's own SkillLineAbility, in the skill
// lines a player learns from (classes, professions and secondary skills, weapons, armor,
// racials; not languages nor Blizzard's generic and test lines), the client naming them
// (SpellName), never one SkillLineAbility marks as never learned (talent effects, a
// recipe's hidden copy) unless something below teaches it. The lines of things learned only
// from an item or a quest (mounts, companions, runes) give only the spells something kept
// teaches. The data holds no name: the client names each spell, in its language, at run
// time (database.lua's SPELLS).
//
// What teaches them, by Classic IDs (CMaNGOS's, those of the NPCs and quests kept):
//   trainers   npc_trainer, and npc_trainer_template through creature_template's
//              TrainerTemplateId: each row's spell, its cost and the level it asks. A
//              row names the spell, or a spell teaching it (SpellEffect's LEARN_SPELL):
//              Classic's teaching spells live on the server, so Forever's client lacks
//              them; Classic Era's client (CLASSIC_ERA_BUILD) still has them.
//   items      ItemXItemEffect -> ItemEffect: a learn trigger names the spell itself, a
//              use trigger a spell teaching it (on-use spells that merely cast a class
//              spell, deprecated Classic items, are not teaching).
//   quests     quest_template's RewSpell (the spell, or one teaching it) and RewSpellCast
//              (only a spell teaching it: a buff cast on the player isn't learned).
// Forever changed some quests' rewards (Badlands Reagent Run II teaches its own Greater
// Mender's Potion, not Classic's Restorative Potion) and its own quests are unknown to
// CMaNGOS: a quest whose Wowhead page was read (`bun run wowhead quests`) and lists a spell
// CMaNGOS doesn't reward it with takes its reward spells from that page instead (the spells
// its Rewards section lists: the spell, or one teaching it). A page shows one spell where
// the reward teaches several (Path of Defense: Defensive Stance, not Taunt and Sunder Armor
// with it), and none for some rewards: a page listing only spells CMaNGOS has, or none,
// leaves CMaNGOS's.
// Recipes' products and reagents are Forever's (SpellEffect's CREATE_ITEM, SpellReagents).

import { integer, parseCsv, type Row } from "../wago";
import { type Counts, count, listOf, sorted } from "./lists";

/** Classic Era's client: the teaching spells CMaNGOS's trainers name (Forever's client lacks them). */
export const CLASSIC_ERA_BUILD = "1.15.9.70576";

// SkillLine.CategoryID of the lines kept: weapons (6), class lines and pets (7), armor (8),
// secondary skills and racials (9), professions (11). Not languages (10), Blizzard's
// generic lines (12) nor event ones (0).
const KEPT_CATEGORIES = new Set([6, 7, 8, 9, 11]);
const CLASS_CATEGORY = 7;
const PROFESSION_CATEGORY = 11;
// Lines whose spells are only learned from an item or a quest: kept only when one we keep
// teaches them (Forever's client lists every mount and companion of later expansions).
// Mounts, Companions, Engraving, Runes, Meditation, Explorer Imp.
const TAUGHT_ONLY_LINES = new Set([777, 778, 2851, 2853, 2885, 2898]);
// SkillLineAbility.AcquireMethod of a spell never learned (a talent's effect).
const NEVER_LEARNED = 3;

const EFFECT_CREATE_ITEM = 24;
const EFFECT_LEARN_SPELL = 36;
// ItemEffect.TriggerType.
const TRIGGER_ON_USE = 0;
const TRIGGER_LEARN = 6;
const REAGENT_SLOTS = 8;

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

type Candidate = { line: number; classMask: number; skillRank: number; learnable: boolean; crafted: boolean };

export function collectSpells(
    tables: SpellTables,
    rows: SpellRows,
    kept: Kept,
    isPlaceholder: (name: string) => boolean,
    /** The spells Wowhead's page of a quest lists as its rewards, for each quest page read. */
    wowheadRewards: Map<number, number[]>,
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

    // Trainers.
    const trainersOf = new Map<number, Trainer[]>();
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
            for (const taught of spells) {
                const trainers = listOf(trainersOf, taught);
                if (!trainers.some((trainer) => trainer.npc === npc)) {
                    trainers.push({
                        npc,
                        cost: Number(row.spellcost),
                        level: Number(row.reqlevel),
                        skillRank: Number(row.reqskillvalue),
                    });
                }
            }
        }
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

    // Quest rewards: CMaNGOS's (Classic's), then Wowhead's (Forever's) in their place for
    // the quests whose page lists a spell CMaNGOS doesn't.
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
    for (const [quest, listed] of wowheadRewards) {
        if (!kept.quests.has(quest)) {
            continue;
        }
        const spells = sorted(listed.flatMap((spell) => teaches(spell, true)));
        const classic = rewardsOf.get(quest) ?? [];
        if (spells.length === 0) {
            if (classic.length > 0) {
                count(counts, "quests whose reward Wowhead doesn't show");
            }
        } else if (spells.every((spell) => classic.includes(spell))) {
            count(counts, "quests whose reward Wowhead confirms");
        } else {
            count(counts, classic.length > 0 ? "quests whose reward Wowhead changes" : "quests Wowhead gives a reward");
            rewardsOf.set(quest, spells);
        }
    }
    const questsOf = new Map<number, number[]>();
    for (const [quest, spells] of rewardsOf) {
        if (!wowheadRewards.has(quest)) {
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
    const byCost = new Map<number, number>();
    for (const { cost } of spell.trainers) {
        byCost.set(cost, (byCost.get(cost) ?? 0) + 1);
    }
    let usual = 0;
    let most = 0;
    for (const [cost, times] of [...byCost].sort((a, b) => a[0] - b[0])) {
        if (times > most) {
            usual = cost;
            most = times;
        }
    }
    return usual;
}

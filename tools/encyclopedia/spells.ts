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
// Recipes' products and reagents are Forever's (SpellEffect's CREATE_ITEM, SpellReagents).

import { integer, parseCsv, type Row } from "../wago";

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

/** The DB2 tables read, as CSV: Forever's, but classicSpellEffect. */
export type SpellTables = {
    skillLine: string;
    skillLineFrFR: string;
    skillLineAbility: string;
    skillRaceClassInfo: string;
    spellName: string;
    spellLevels: string;
    spellEffect: string;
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
    rewardSpellsOfQuest: Map<number, number[]>;
    counts: Record<string, number>;
};

type Kept = { items: Set<number>; npcs: Set<number>; quests: Set<number> };

function listOf<K, V>(lists: Map<K, V[]>, key: K): V[] {
    let list = lists.get(key);
    if (!list) {
        list = [];
        lists.set(key, list);
    }
    return list;
}

const ascending = (a: number, b: number) => a - b;
const unique = (list: number[]) => [...new Set(list)].sort(ascending);

/** Spell -> the spells it teaches (LEARN_SPELL), from a SpellEffect table. */
function learnedSpells(spellEffectCsv: string): Map<number, number[]> {
    const learned = new Map<number, number[]>();
    for (const row of parseCsv(spellEffectCsv)) {
        if (integer(row, "Effect") === EFFECT_LEARN_SPELL && integer(row, "DifficultyID") === 0) {
            listOf(learned, integer(row, "SpellID")).push(integer(row, "EffectTriggerSpell"));
        }
    }
    return learned;
}

type Candidate = { line: number; classMask: number; skillRank: number; learnable: boolean; crafted: boolean };

export function collectSpells(
    tables: SpellTables,
    rows: SpellRows,
    kept: Kept,
    isPlaceholder: (name: string) => boolean,
): Spells {
    const counts: Record<string, number> = {};
    const count = (what: string, by = 1) => {
        counts[what] = (counts[what] ?? 0) + by;
    };

    // Skill lines, and the classes each is for.
    const lines = new Map<number, Row>();
    for (const row of parseCsv(tables.skillLine)) {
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
    const named = new Set(spellNames.keys());
    const candidates = new Map<number, Candidate>();
    const placeholders = new Set<number>();
    for (const row of parseCsv(tables.skillLineAbility)) {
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

    count("spells with a placeholder name", placeholders.size);

    // What a spell teaches: itself (when `direct`) if a candidate, else the candidates
    // it learns (Forever's SpellEffect, then Classic Era's).
    const learned = learnedSpells(tables.spellEffect);
    const classicLearned = learnedSpells(tables.classicSpellEffect);
    const teaches = (spell: number, direct: boolean): number[] => {
        if (direct && candidates.has(spell)) {
            return [spell];
        }
        return unique([...(learned.get(spell) ?? []), ...(classicLearned.get(spell) ?? [])]).filter((id) =>
            candidates.has(id),
        );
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
            count("trainer rows of NPCs left out", list.length);
            continue;
        }
        for (const row of list) {
            const spell = Number(row.spell);
            const spells = teaches(spell, true);
            if (spells.length === 0) {
                // (Classic's teaching spells aren't in Forever's SpellName: what they teach is)
                const taught = [spell, ...(learned.get(spell) ?? []), ...(classicLearned.get(spell) ?? [])];
                count(
                    taught.some((id) => named.has(id))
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

    // Quest rewards.
    const questsOf = new Map<number, number[]>();
    for (const row of rows.quests) {
        const quest = Number(row.entry);
        if (!kept.quests.has(quest)) {
            continue;
        }
        const spells = [
            ...(Number(row.RewSpell) > 0 ? teaches(Number(row.RewSpell), true) : []),
            ...(Number(row.RewSpellCast) > 0 ? teaches(Number(row.RewSpellCast), false) : []),
        ];
        for (const spell of unique(spells)) {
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
    const creates = new Map<number, [number, number][]>();
    for (const row of parseCsv(tables.spellEffect)) {
        const item = integer(row, "EffectItemType");
        if (integer(row, "Effect") === EFFECT_CREATE_ITEM && integer(row, "DifficultyID") === 0 && item > 0) {
            const made = Math.max(1, Math.round(Number(row.EffectBasePointsF)));
            listOf(creates, integer(row, "SpellID")).push([item, made]);
        }
    }
    const reagents = new Map<number, [number, number][]>();
    for (const row of parseCsv(tables.spellReagents)) {
        const list = listOf(reagents, integer(row, "SpellID"));
        for (let slot = 0; slot < REAGENT_SLOTS; slot++) {
            const item = integer(row, `Reagent_${slot}`);
            const quantity = integer(row, `ReagentCount_${slot}`);
            const same = list.find(([reagent]) => reagent === item);
            if (item > 0 && quantity > 0 && same) {
                same[1] += quantity;
            } else if (item > 0 && quantity > 0) {
                list.push([item, quantity]);
            }
        }
    }

    // The spells kept, and the inverse links.
    const spells = new Map<number, Spell>();
    const teachesOfNpc = new Map<number, number[]>();
    const teachesOfItem = new Map<number, number[]>();
    const createdByOfItem = new Map<number, number[]>();
    const rewardSpellsOfQuest = new Map<number, number[]>();
    const keptItems = (list: [number, number][] | undefined) => (list ?? []).filter(([item]) => kept.items.has(item));
    for (const [id, candidate] of [...candidates].sort((a, b) => a[0] - b[0])) {
        const trainers = (trainersOf.get(id) ?? []).sort((a, b) => a.npc - b.npc);
        const items = unique(itemsOf.get(id) ?? []);
        const quests = unique(questsOf.get(id) ?? []);
        const taught = trainers.length > 0 || items.length > 0 || quests.length > 0;
        if (!candidate.learnable && !taught) {
            const onlyTaught = TAUGHT_ONLY_LINES.has(candidate.line);
            count(onlyTaught ? "spells only items teach, none kept" : "spells never learned");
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
        spell.creates.forEach(([item]) => listOf(createdByOfItem, item).push(id));
        count(trainers.length > 0 ? "with a trainer" : "without a trainer");
        if (items.length > 0) {
            count("taught by an item");
        }
        if (quests.length > 0) {
            count("rewarded by a quest");
        }
    }
    // A trainer's spells by the level they ask, then ID.
    for (const list of teachesOfNpc.values()) {
        list.sort((a, b) => spells.get(a)!.level - spells.get(b)!.level || a - b);
    }
    for (const map of [teachesOfItem, createdByOfItem, rewardSpellsOfQuest]) {
        for (const [key, list] of map) {
            map.set(key, unique(list));
        }
    }

    const french = new Map(parseCsv(tables.skillLineFrFR).map((row) => [integer(row, "ID"), row.DisplayName_lang]));
    const skills = new Map<number, SkillName>();
    for (const line of unique([...spells.values()].map((spell) => spell.line))) {
        skills.set(line, { name: lines.get(line)!.DisplayName_lang, french: french.get(line) ?? "" });
    }
    return { spells, skills, teachesOfNpc, teachesOfItem, createdByOfItem, rewardSpellsOfQuest, counts };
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

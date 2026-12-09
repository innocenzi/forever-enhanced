// The hunter pets of the encyclopedia: the beasts a hunter tames, the abilities each
// teaches, and what a family is like (encyclopedia/pets.lua: PETS, PETSPELLS, FAMILIES).
//
// Families are Forever's own (CreatureFamily): those a pet is fed (PetFoodMask: the diet,
// which leaves out warlock demons and Blizzard's remote-controlled toys), each with its
// skill line (SkillLine_0) and the abilities that line lists (SkillLineAbility), an
// ability (a name: Forever's own, Sonic Blast, don't chain their ranks) once, by the first
// of its ranks the family learns (bats learn Dive from its second). What every pet has is
// no family's: the generic line (Growl, Great Stamina...), and what every family's line
// lists (Hunter Pet Scaling).
//
// A family's health, armor and damage are CMaNGOS's pet_familystats, Classic values and
// the emulator's, to check in game. Its dump names the columns health, damage, armor, but
// their values are vanilla's health, armor, damage (a cat's +10% is damage, a turtle's
// +13% armor): they are read in that order. Forever's own families (Fox, Core Hound) have
// none.
//
// Tameable beasts: the NPCs kept that the server flags tameable (EG Link's creature_details,
// its first flag word's bit 1: the server's answer for the creature), else CMaNGOS does
// (creature_template's CreatureTypeFlags, the same bit), encyclopedia.ts's creatureKind. An
// NPC neither knows is listed when it is a beast of a family above: an approximation.
//
// What a beast teaches: its PetSpellDataId (CMaNGOS) names a row of CreatureSpellData, a
// table Forever's client lacks and Classic Era's still has (CLASSIC_ERA_BUILD): the pet's
// spells, kept when they are spells of the encyclopedia. Classic's, to check in game: what
// Forever changed is unknown, and so is what its own beasts teach (they teach nothing
// here).
//
// A pet's attack speed: every pet attacks every 2.00 s, but for the passive it keeps from
// the beast it was tamed from, Forever's own (Faster Attack I-VII, Slower Attack II-III:
// spells of the generic line, `Pet - Generic`, that apply aura 9, attack speed, by a
// percent). Which passive a beast gives isn't in any table we read: it is the one whose speed
// is nearest the beast's own attack time, CMaNGOS's MeleeBaseAttackTime (Classic's), which
// matches the passives players read on 13 tamed pets; a dozen beasts have a time between two
// passives (counted: look a few up after a bump). Forever's own beasts have none known.
//
// A pet's spell is taught to other pets through the hunter's own copy of it (Beast
// Training's, whose LEARN_SPELL effect names the pet's spell): PETSPELLS gives it, so
// that the game can be asked whether the hunter knows a rank.

import { integer, parseCsv, type Row } from "../wago";
import { type Counts, count, listOf, sorted } from "./lists";
import { type Spell, taughtSpells } from "./spells";

/** The line of the abilities every pet learns ("Pet - Generic"). */
const GENERIC_LINE = 270;
/** The hunter's line of the abilities taught to pets ("Beast Training"). */
const TRAINING_LINE = 261;
const BEAST = 1;
const SPELL_SLOTS = 4;
/** SpellEffect's APPLY_AURA, and the aura changing attack speed. */
const APPLY_AURA = 6;
const MOD_ATTACK_SPEED = 9;
/** A pet's attack time without a speed passive, in milliseconds. */
const PET_ATTACK_TIME = 2000;
/** How far from a passive's speed a beast's attack time still is that speed (rounding). */
const SPEED_TOLERANCE = 15;

export type PetTables = {
    /** Forever's. */
    creatureFamily: string;
    spellName: string;
    skillLineAbility: Row[];
    spellEffect: Row[];
    /** Classic Era's. */
    classicCreatureSpellData: string;
};

/** CMaNGOS's rows read. */
export type PetRows = {
    creatures: Map<number, Row>;
    familyStats: Row[];
};

/**
 * An NPC kept: its level, its creature type and family (0 when unknown), and whether it is
 * tameable, with whose word that is (undefined when no source knows the creature).
 */
export type PetCandidate = {
    id: number;
    minLevel: number;
    type: number;
    family: number;
    tameable?: { value: boolean; from: string };
};

export type Pets = {
    /** npcID, family, teaches, speed (the pet's attack time in ms), passive (its spell) */
    pets: string[][];
    /** petSpellID, trainingSpellID, beasts */
    petSpells: string[][];
    /** familyID, skillLine, foodMask, health, armor, damage, abilities */
    families: string[][];
    counts: Counts;
};

/** A modifier (1.05) as a percentage over the norm ("5"; "" without one). */
function percent(modifier: string | undefined): string {
    const value = Number(modifier);
    return modifier === undefined || !Number.isFinite(value) ? "" : String(Math.round((value - 1) * 100));
}

export function collectPets(
    tables: PetTables,
    rows: PetRows,
    npcs: PetCandidate[],
    spells: Map<number, Spell>,
): Pets {
    const counts: Counts = {};

    // Families a pet is of, and their lines.
    const stats = new Map(rows.familyStats.map((row) => [Number(row.family), row]));
    const lineOfFamily = new Map<number, number>();
    const foodOfFamily = new Map<number, number>();
    for (const row of parseCsv(tables.creatureFamily)) {
        const food = integer(row, "PetFoodMask");
        if (food > 0) {
            lineOfFamily.set(integer(row, "ID"), integer(row, "SkillLine_0"));
            foodOfFamily.set(integer(row, "ID"), food);
        }
    }

    // Each line's spells.
    const spellsOfLine = new Map<number, number[]>();
    for (const row of tables.skillLineAbility) {
        listOf(spellsOfLine, integer(row, "SkillLine")).push(integer(row, "Spell"));
    }
    const kept = (list: number[] | undefined) => sorted(list).filter((spell) => spells.has(spell));
    const names = new Map(parseCsv(tables.spellName).map((row) => [integer(row, "ID"), row.Name_lang]));
    // How many families list each spell: one they all list is no family's own.
    const familiesListing = new Map<number, number>();
    for (const line of lineOfFamily.values()) {
        for (const spell of kept(spellsOfLine.get(line))) {
            familiesListing.set(spell, (familiesListing.get(spell) ?? 0) + 1);
        }
    }

    const families: string[][] = [];
    const petLines = new Set([GENERIC_LINE]);
    for (const [family, line] of [...lineOfFamily].sort((a, b) => a[0] - b[0])) {
        petLines.add(line);
        // An ability once: the first of its ranks the line lists (by level, then ID).
        const firstRanks = new Map<string, number>();
        const level = (spell: number) => spells.get(spell)!.level;
        const byRank = kept(spellsOfLine.get(line)).sort((a, b) => level(a) - level(b) || a - b);
        for (const spell of byRank) {
            const name = names.get(spell)!;
            if (familiesListing.get(spell)! < lineOfFamily.size && !firstRanks.has(name)) {
                firstRanks.set(name, spell);
            }
        }
        const abilities = sorted([...firstRanks.values()]);
        const stat = stats.get(family);
        families.push([
            String(family),
            String(line),
            String(foodOfFamily.get(family)),
            // (the dump's damageModifier holds armor, its armorModifier damage: see the header)
            percent(stat?.healthModifier),
            percent(stat?.damageModifier),
            percent(stat?.armorModifier),
            abilities.join(","),
        ]);
        count(counts, stat ? "families" : "families without stats");
    }

    // The speed passives, and the pet's attack time with each (none: the base).
    const genericSpells = new Set(spellsOfLine.get(GENERIC_LINE));
    const speeds: { spell?: number; time: number }[] = [{ time: PET_ATTACK_TIME }];
    for (const row of tables.spellEffect) {
        const spell = integer(row, "SpellID");
        if (
            integer(row, "Effect") === APPLY_AURA &&
            integer(row, "EffectAura") === MOD_ATTACK_SPEED &&
            genericSpells.has(spell) &&
            spells.has(spell)
        ) {
            const points = Number(row.EffectBasePointsF);
            speeds.push({ spell, time: Math.round(PET_ATTACK_TIME / (1 + points / 100)) });
        }
    }
    count(counts, "speed passives", speeds.length - 1);
    /** The pet's speed for a beast's attack time: the nearest of them. */
    const speedOf = (attackTime: number) => {
        let best = speeds[0];
        for (const speed of speeds) {
            if (Math.abs(speed.time - attackTime) < Math.abs(best.time - attackTime)) {
                best = speed;
            }
        }
        const exact = Math.abs(best.time - attackTime) <= SPEED_TOLERANCE;
        count(counts, exact ? "attack speed, a passive's" : "attack speed, the nearest passive's");
        return best;
    };

    // What each beast teaches.
    const spellData = new Map<number, number[]>();
    for (const row of parseCsv(tables.classicCreatureSpellData)) {
        const list: number[] = [];
        for (let slot = 0; slot < SPELL_SLOTS; slot++) {
            const spell = integer(row, `Spells_${slot}`);
            if (spell > 0) {
                list.push(spell);
            }
        }
        spellData.set(integer(row, "ID"), list);
    }
    const pets: string[][] = [];
    const beastsOf = new Map<number, PetCandidate[]>();
    for (const npc of [...npcs].sort((a, b) => a.id - b.id)) {
        if (npc.tameable) {
            if (!npc.tameable.value) {
                continue;
            }
            count(counts, `tameable, by ${npc.tameable.from}`);
        } else if (npc.type === BEAST && lineOfFamily.has(npc.family)) {
            count(counts, "tameable, beasts of a pet family no source knows");
        } else {
            continue;
        }
        const creature = rows.creatures.get(npc.id);
        const data = spellData.get(Number(creature?.PetSpellDataId ?? 0)) ?? [];
        const teaches = kept(data);
        count(counts, "taught spells the encyclopedia lacks", new Set(data).size - teaches.length);
        if (teaches.length > 0) {
            count(counts, "teaching abilities");
        }
        teaches.forEach((spell) => listOf(beastsOf, spell).push(npc));
        const attackTime = Number(creature?.MeleeBaseAttackTime) || 0;
        const speed = attackTime > 0 ? speedOf(attackTime) : undefined;
        if (!speed) {
            count(counts, "attack speed unknown");
        }
        pets.push([
            String(npc.id),
            npc.family > 0 ? String(npc.family) : "",
            teaches.join(","),
            speed ? String(speed.time) : "",
            speed?.spell ? String(speed.spell) : "",
        ]);
    }

    // The hunter's copy of each pet spell: Beast Training's, else the only one teaching it.
    const training = new Set(spellsOfLine.get(TRAINING_LINE));
    const copiesOf = new Map<number, number[]>();
    for (const [copy, taught] of taughtSpells(tables.spellEffect)) {
        taught.forEach((spell) => listOf(copiesOf, spell).push(copy));
    }
    const petSpells: string[][] = [];
    const listed = new Set(beastsOf.keys());
    for (const line of petLines) {
        kept(spellsOfLine.get(line)).forEach((spell) => listed.add(spell));
    }
    for (const spell of sorted([...listed])) {
        const copies = sorted(copiesOf.get(spell));
        const ofTraining = copies.filter((copy) => training.has(copy));
        const copy = ofTraining[0] ?? (copies.length === 1 ? copies[0] : undefined);
        const beasts = (beastsOf.get(spell) ?? []).sort((a, b) => a.minLevel - b.minLevel || a.id - b.id);
        // (a pet's passive, a spell of Forever's nothing here teaches: nothing to say of it)
        if (copy === undefined && beasts.length === 0) {
            count(counts, "pet spells left out: no training spell, no beast");
            continue;
        }
        count(counts, copy === undefined ? "pet spells without a training spell" : "pet spells with a training spell");
        if (ofTraining.length > 1) {
            count(counts, "pet spells with several training spells");
        }
        petSpells.push([String(spell), copy === undefined ? "" : String(copy), beasts.map((npc) => npc.id).join(",")]);
    }
    return { pets, petSpells, families, counts };
}

// Generates modules/interface/palette/services.lua: where the NPCs players look for
// are, for the command palette's Nearby plugin (the nearest class trainer, profession
// trainer, weapon master, flight master, innkeeper, banker, auctioneer, stable master
// or mailbox).
// The encyclopedia's data holds them all, but loads on demand and weighs megabytes:
// these few hundred are read from its output, so run it after `bun run encyclopedia`.
//
// From encyclopedia/npcs.lua: the NPCs outside dungeons, placed, friendly to a faction,
// whose flags name a service (CMaNGOS's NpcFlags, as QuestieDB gives them). A trainer's
// category comes from the first of these that tells:
//   its subName      "<Class> Trainer"; "Weapon Master", listed under each weapon skill
//                    it teaches (by the spell teaching it, which the client names and
//                    knows whether the player has); and the trainers left out,
//                    whatever they teach (pets, portals, riding: EXCLUDED)
//   what it teaches  encyclopedia/spells.lua: a profession's recipes and ranks, else a
//                    class's spells (a spell of one class)
//   its subName      a profession's (SUBNAMES: "Mining Trainer", "Journeyman
//                    Blacksmith", "Herbalist"), all Forever's own trainers have
// A profession trainer's rank is the highest skill it lets a player reach: the
// profession's rank spells it teaches (SpellEffect's SKILL effect: its skill line and
// its step, 75 skill each), left out when it teaches none we know of (Forever's own
// trainers have a spell list only once EG Link saw them): the plugin then always offers it.
// From encyclopedia/objects.lua: the mailboxes (type 19). An object has no faction: a
// mailbox takes that of the nearest service NPC kept on its map (its inn's, its
// bank's), and is left out on a map without one.
// From encyclopedia/names.frFR.lua: the NPCs' French names, where they differ.
// And two tables of the build those files name (SkillLine, SpellEffect), from the
// encyclopedia's cache.
// What trainers teach and which objects are mailboxes are partly EG Link's: line 2 copies the
// credit its licence asks for from encyclopedia/npcs.lua's line 2 (EGLINK_NOTICE,
// tools/eglink.ts), when the encyclopedia has it.
//
// After a run, compare its summary with the previous run's: the entries of each class,
// profession, weapon skill and service (Alliance's, Horde's), each profession's trainers
// by rank (`?`: unknown, always offered), the mailboxes left out, and the trainers left
// out because nothing says what they teach.
//   - A new subName among those goes to SUBNAMES (a profession's) or EXCLUDED (never
//     listed).
//   - A class or profession newly listed needs its strings, in both languages
//     (modules/interface/palette/locales.lua: interface.palette.nearby.class.<TOKEN>,
//     interface.palette.nearby.profession.<skill line>): a test fails without them.
//
//   bun run services               the build the encyclopedia was generated from
//   bun run services --refresh     download again instead of using tools/.cache

import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { EGLINK_CREDIT } from "./eglink";
import { integer, parseCsv, table } from "./wago";

const OUTPUT = "modules/interface/palette/services.lua";
// The encyclopedia's cache: the same tables, of the same build.
const CACHE = "tools/.cache/encyclopedia";

// NpcFlags bits (modules/interface/encyclopedia/describe.lua's ROLES).
const FLAG_FLIGHT_MASTER = 8;
const FLAG_TRAINER = 16;
const SERVICE_FLAGS: [string, number][] = [
    ["flightMaster", FLAG_FLIGHT_MASTER],
    ["innkeeper", 128],
    ["banker", 256],
    ["auctioneer", 4096],
    ["stableMaster", 8192],
];
const OBJECT_TYPE_MAILBOX = 19;

// SpellEffect.Effect: the spell sets a skill line's step (EffectBasePointsF: 1 to 4).
const EFFECT_SKILL = 118;
const SKILL_PER_STEP = 75;
// SkillLine.CategoryID of professions; the secondary skills taught like them are among
// the racials and the like (9): First Aid, Cooking, Fishing.
const PROFESSION_CATEGORY = 11;
const SECONDARY_SKILLS = [129, 185, 356];

/** Class IDs to their tokens (UnitClass's second value). */
const CLASSES: Record<number, string> = {
    1: "WARRIOR",
    2: "PALADIN",
    3: "HUNTER",
    4: "ROGUE",
    5: "PRIEST",
    7: "SHAMAN",
    8: "MAGE",
    9: "WARLOCK",
    11: "DRUID",
};
const CLASS_SUBNAME = /^(Warrior|Paladin|Hunter|Rogue|Priest|Shaman|Mage|Warlock|Druid) Trainer\??$/;
const WEAPON_MASTER = /^Weapon Master$/;
// Trainers of something else: hunters' pets, mages' portals, riding.
const EXCLUDED = /^(Pet Trainer|Portal Trainer)$|Riding|Mechanostrider Pilot/;
// A profession trainer's subName, for one with no spell list (Forever's own EG Link didn't see).
const SUBNAMES: [RegExp, number][] = [
    [/First Aid|Physician|Medic|Surgeon/, 129],
    [/Blacksmith|Armorsmith|Weaponsmith|Armor Crafter|Weapon Crafter/, 164],
    [/Leather(work|craft)/, 165],
    [/Alchem/, 171],
    [/Herbal/, 182],
    [/Cook/, 185],
    [/Min(er|ing)/, 186],
    [/Tailor/, 197],
    [/Engineer/, 202],
    [/Enchant/, 333],
    [/Fish/, 356],
    [/Skinn/, 393],
];

type Faction = "A" | "H" | "AH";
type Spawns = Map<number, [number, number][]>;
/** A place kept: an NPC (or a mailbox: no name), where, and who it serves. */
export type Entry = { id: number; faction: Faction; spawns: Spawns; name?: string; rank?: number };
export type Services = {
    classes: Map<string, Entry[]>;
    professions: Map<number, Entry[]>;
    services: Map<string, Entry[]>;
    /** The weapon masters teaching each weapon skill, by the spell teaching it. */
    weapons: Map<number, Entry[]>;
    /** Those spells: the skill's English name, and the classes that can learn it (a mask). */
    weaponSkills: Map<number, { name: string; classes: number }>;
};
type Spell = { skillLine: number; classes: number };
type Category = { class: string } | { profession: number } | undefined;

/** The records of one of the encyclopedia's tables (`Encyclopedia.Data.<name>`), as fields. */
export function records(lua: string, name: string): string[][] {
    const open = `Encyclopedia.Data.${name} = [==[\n`;
    const start = lua.indexOf(open);
    if (start < 0) {
        throw new Error(`no ${name} table: run \`bun run encyclopedia\` first`);
    }
    const end = lua.indexOf("]==]", start);
    return lua
        .slice(start + open.length, end)
        .split("\n")
        .filter((line) => line !== "")
        .map((line) => line.split("\t"));
}

/** "<UiMapID>@x,y;x,y/<UiMapID>@x,y" as points by map. */
export function parseSpawns(field: string): Spawns {
    const spawns: Spawns = new Map();
    for (const part of field.split("/")) {
        const [map, points] = part.split("@");
        if (points) {
            spawns.set(
                Number(map),
                points.split(";").map((point) => point.split(",").map(Number) as [number, number]),
            );
        }
    }
    return spawns;
}

function renderSpawns(spawns: Spawns): string {
    return [...spawns]
        .map(([map, points]) => `${map}@${points.map(([x, y]) => `${x},${y}`).join(";")}`)
        .join("/");
}

function listOf<Key>(lists: Map<Key, Entry[]>, key: Key): Entry[] {
    const list = lists.get(key) ?? [];
    lists.set(key, list);
    return list;
}

/** The value counted most (the lowest among equals); undefined for none. */
function most(counts: Map<number, number>): number | undefined {
    let best: number | undefined;
    for (const [value, count] of [...counts].sort((a, b) => a[0] - b[0])) {
        if (best === undefined || count > (counts.get(best) ?? 0)) {
            best = value;
        }
    }
    return best;
}

/** What a trainer teaches, by its subName and its spells; undefined for none we list. */
export function categorize(
    subName: string,
    taught: number[],
    spells: Map<number, Spell>,
    professions: Set<number>,
): Category {
    if (EXCLUDED.test(subName) || WEAPON_MASTER.test(subName)) {
        return undefined;
    }
    const named = subName.match(CLASS_SUBNAME);
    if (named) {
        return { class: named[1].toUpperCase() };
    }
    const lines = new Map<number, number>();
    const classes = new Map<number, number>();
    for (const id of taught) {
        const spell = spells.get(id);
        if (spell && professions.has(spell.skillLine)) {
            lines.set(spell.skillLine, (lines.get(spell.skillLine) ?? 0) + 1);
        } else if (spell && spell.classes > 0 && Number.isInteger(Math.log2(spell.classes))) {
            const classID = Math.log2(spell.classes) + 1;
            classes.set(classID, (classes.get(classID) ?? 0) + 1);
        }
    }
    const profession = most(lines);
    if (profession !== undefined) {
        return { profession };
    }
    const classID = most(classes);
    if (classID !== undefined && CLASSES[classID]) {
        return { class: CLASSES[classID] };
    }
    const byName = SUBNAMES.find(([pattern]) => pattern.test(subName));
    return byName ? { profession: byName[1] } : undefined;
}

/** The faction of the kept NPC nearest (x, y) on the map; undefined on a map without one. */
function factionNear(entries: Entry[], map: number, x: number, y: number): Faction | undefined {
    let nearest: Faction | undefined;
    let distance = Number.POSITIVE_INFINITY;
    for (const entry of entries) {
        for (const [px, py] of entry.spawns.get(map) ?? []) {
            const d = (px - x) ** 2 + (py - y) ** 2;
            if (d < distance) {
                distance = d;
                nearest = entry.faction;
            }
        }
    }
    return nearest;
}

export type Summary = { uncategorized: string[]; mailboxesLeftOut: number };

export function collect(
    npcs: string[][],
    objects: string[][],
    spells: Map<number, Spell>,
    professions: Set<number>,
    ranks: Map<number, { skillLine: number; step: number }>,
    skills: Map<number, string>,
): { services: Services; summary: Summary } {
    const result: Services = {
        classes: new Map(),
        professions: new Map(),
        services: new Map(),
        weapons: new Map(),
        weaponSkills: new Map(),
    };
    const summary: Summary = { uncategorized: [], mailboxesLeftOut: 0 };
    const kept = new Map<number, Entry>();
    for (const fields of npcs) {
        const flags = Number(fields[12] ?? "") || 0;
        const faction = fields[13] ?? "";
        const spawns = parseSpawns(fields[7] ?? "");
        const inDungeon = (fields[14] ?? "") !== "";
        if (spawns.size === 0 || inDungeon || (faction !== "A" && faction !== "H" && faction !== "AH")) {
            continue;
        }
        const id = Number(fields[0]);
        const entry = (): Entry => ({ id, faction, spawns, name: fields[1] });
        for (const [service, flag] of SERVICE_FLAGS) {
            if (flags & flag) {
                listOf(result.services, service).push(entry());
                kept.set(id, entry());
            }
        }
        if (flags & FLAG_TRAINER) {
            const subName = fields[2] ?? "";
            const taught = (fields[20] ?? "").split(",").filter(Boolean).map(Number);
            const category = categorize(subName, taught, spells, professions);
            if (WEAPON_MASTER.test(subName)) {
                for (const taughtSpell of taught) {
                    const spell = spells.get(taughtSpell);
                    const name = spell && skills.get(spell.skillLine);
                    if (spell && name) {
                        listOf(result.weapons, taughtSpell).push(entry());
                        result.weaponSkills.set(taughtSpell, { name, classes: spell.classes });
                        kept.set(id, entry());
                    }
                }
            } else if (!category) {
                if (!EXCLUDED.test(subName)) {
                    summary.uncategorized.push(`${id} ${fields[1]} <${subName}>`);
                }
            } else if ("class" in category) {
                listOf(result.classes, category.class).push(entry());
                kept.set(id, entry());
            } else {
                const steps = taught
                    .map((spell) => ranks.get(spell))
                    .filter((rank) => rank?.skillLine === category.profession)
                    .map((rank) => rank?.step ?? 0);
                const rank = steps.length > 0 ? Math.max(...steps) * SKILL_PER_STEP : undefined;
                listOf(result.professions, category.profession).push({ ...entry(), rank });
                kept.set(id, entry());
            }
        }
    }

    const neighbours = [...kept.values()];
    for (const fields of objects) {
        if (Number(fields[8] ?? "") !== OBJECT_TYPE_MAILBOX || (fields[7] ?? "") !== "") {
            continue;
        }
        // One entry a faction: a mailbox ID is used in many towns.
        const byFaction = new Map<Faction, Spawns>();
        for (const [map, points] of parseSpawns(fields[3] ?? "")) {
            for (const point of points) {
                const faction = factionNear(neighbours, map, point[0], point[1]);
                if (!faction) {
                    summary.mailboxesLeftOut++;
                    continue;
                }
                const spawns = byFaction.get(faction) ?? new Map();
                byFaction.set(faction, spawns);
                spawns.set(map, [...(spawns.get(map) ?? []), point]);
            }
        }
        for (const [faction, spawns] of [...byFaction].sort()) {
            listOf(result.services, "mailbox").push({ id: Number(fields[0]), faction, spawns });
        }
    }
    return { services: result, summary };
}

function renderEntry(entry: Entry): string {
    const values = [String(entry.id), JSON.stringify(entry.faction), JSON.stringify(renderSpawns(entry.spawns))];
    if (entry.name !== undefined) {
        values.push(JSON.stringify(entry.name));
    }
    if (entry.rank !== undefined) {
        values.push(String(entry.rank));
    }
    return `{ ${values.join(", ")} },`;
}

function renderLists<Key extends string | number>(lists: Map<Key, Entry[]>, indent: string): string[] {
    const keys = [...lists.keys()].sort((a, b) => (typeof a === "number" ? a - (b as number) : a < b ? -1 : 1));
    return keys.flatMap((key) => [
        `${indent}${typeof key === "number" ? `[${key}]` : key} = {`,
        ...(lists.get(key) ?? []).sort((a, b) => a.id - b.id).map((entry) => `${indent}    ${renderEntry(entry)}`),
        `${indent}},`,
    ]);
}

/** `credits`: the encyclopedia's credit lines its data asks for, written under line 1. */
export function renderLua(services: Services, french: Map<number, string>, source: string, credits: string[]): string {
    const names = [...french].sort((a, b) => a[0] - b[0]);
    return [
        `-- Generated by tools/services.ts from the encyclopedia's data (${source}). Do not edit.`,
        ...credits,
        "-- Where the NPCs players look for are, by what they are: a class's trainers (by its",
        "-- token), a profession's (by its skill line), a weapon skill's weapon masters (by the",
        "-- spell teaching it) and the services' NPCs and mailboxes.",
        "-- Each is { id, faction, spawns, name, rank }: the NPC's ID (a mailbox's object ID),",
        '-- who it serves ("A", "H" or "AH"), where it is ("<UiMapID>@x,y;x,y/<UiMapID>@x,y",',
        "-- 0 to 100), its English name (none for a mailbox) and, for a profession trainer, the",
        "-- highest skill it lets a player reach (none when unknown). weaponSkills: each weapon",
        "-- skill's English name and the classes that can learn it (a mask, bit classID - 1).",
        "-- frFR: the NPCs' French names, where they differ.",
        "",
        "local _, ns = ...",
        "",
        'local Palette = ns:GetFeature("interface", "palette")',
        "",
        "Palette.Services = {",
        "    class = {",
        ...renderLists(services.classes, "        "),
        "    },",
        "    profession = {",
        ...renderLists(services.professions, "        "),
        "    },",
        "    weapon = {",
        ...renderLists(services.weapons, "        "),
        "    },",
        "    weaponSkills = {",
        ...[...services.weaponSkills]
            .sort((a, b) => a[0] - b[0])
            .map(([spell, skill]) => `        [${spell}] = { ${JSON.stringify(skill.name)}, ${skill.classes} },`),
        "    },",
        "    service = {",
        ...renderLists(services.services, "        "),
        "    },",
        "    frFR = {",
        ...names.map(([id, name]) => `        [${id}] = ${JSON.stringify(name)},`),
        "    },",
        "}",
        "",
    ].join("\n");
}

function count(entries: Entry[], faction: string): number {
    return entries.filter((entry) => entry.faction.includes(faction)).length;
}

if (import.meta.main) {
    const refresh = Bun.argv.includes("--refresh");
    const repoRoot = path.resolve(import.meta.dir, "..");
    const read = (file: string) => readFile(path.join(repoRoot, "encyclopedia", file), "utf8");
    const [npcsLua, objectsLua, spellsLua, namesLua] = await Promise.all(
        ["npcs.lua", "objects.lua", "spells.lua", "names.frFR.lua"].map(read),
    );
    const header = npcsLua.slice(0, npcsLua.indexOf("\n"));
    const build = header.match(/build (\d+(?:\.\d+)+)/)?.[1];
    if (!build) {
        throw new Error("encyclopedia/npcs.lua names no build: run `bun run encyclopedia` first");
    }

    const cache = path.join(repoRoot, CACHE);
    const professions = new Set(SECONDARY_SKILLS);
    for (const row of parseCsv(await table(cache, "SkillLine", build, refresh))) {
        const isProfession = integer(row, "CategoryID") === PROFESSION_CATEGORY;
        // Forever's own lines under Classic's (their parents) and Blizzard's test ones aside.
        if (isProfession && integer(row, "ParentSkillLineID") === 0 && !row.DisplayName_lang.includes("[DNT]")) {
            professions.add(integer(row, "ID"));
        }
    }
    const ranks = new Map<number, { skillLine: number; step: number }>();
    for (const row of parseCsv(await table(cache, "SpellEffect", build, refresh))) {
        const skillLine = integer(row, "EffectMiscValue_0");
        if (integer(row, "Effect") === EFFECT_SKILL && professions.has(skillLine)) {
            ranks.set(integer(row, "SpellID"), { skillLine, step: Number(row.EffectBasePointsF) });
        }
    }
    const skills = new Map(records(spellsLua, "SKILLS").map((fields) => [Number(fields[0]), fields[1]]));
    const spells = new Map<number, Spell>();
    for (const fields of records(spellsLua, "SPELLS")) {
        spells.set(Number(fields[0]), { skillLine: Number(fields[1] ?? "") || 0, classes: Number(fields[2] ?? "") || 0 });
    }

    const { services, summary } = collect(
        records(npcsLua, "NPCS"),
        records(objectsLua, "OBJECTS"),
        spells,
        professions,
        ranks,
        skills,
    );
    if (services.weapons.size === 0) {
        throw new Error("no weapon master: the data changed?");
    }
    for (const profession of professions) {
        if (!services.professions.has(profession)) {
            throw new Error(`no trainer of the profession ${profession}: the data changed?`);
        }
    }

    // French names, of the NPCs kept, where they differ.
    const english = new Map<number, string>();
    for (const lists of [services.classes, services.professions, services.services, services.weapons]) {
        for (const entry of [...lists.values()].flat()) {
            if (entry.name !== undefined) {
                english.set(entry.id, entry.name);
            }
        }
    }
    const french = new Map<number, string>();
    for (const fields of records(namesLua, "NAMES")) {
        const id = fields[0].startsWith("n") ? Number(fields[0].slice(1)) : Number.NaN;
        if (english.has(id) && fields[1] && fields[1] !== english.get(id)) {
            french.set(id, fields[1]);
        }
    }

    const output = path.join(repoRoot, OUTPUT);
    const credits = npcsLua
        .split("\n", 2)
        .slice(1)
        .filter((line) => line.includes(EGLINK_CREDIT));
    await writeFile(output, renderLua(services, french, `build ${build}`, credits));
    // StyLua's layout, so `bun run lint` passes on the generated file.
    const stylua = Bun.spawnSync(["stylua", output], { stdout: "inherit", stderr: "inherit" });
    if (stylua.exitCode !== 0) {
        throw new Error("stylua failed on the generated file");
    }

    console.log(`${OUTPUT} (build ${build}), entries (Alliance's, Horde's):`);
    const line = (name: string, entries: Entry[], more = "") =>
        console.log(`  ${name.padEnd(20)}${String(entries.length).padStart(4)} (${count(entries, "A")}, ${count(entries, "H")})${more}`);
    for (const [token, entries] of [...services.classes].sort()) {
        line(token, entries);
    }
    for (const [profession, entries] of [...services.professions].sort((a, b) => a[0] - b[0])) {
        const byRank = new Map<string, number>();
        for (const entry of entries) {
            const rank = String(entry.rank ?? "?");
            byRank.set(rank, (byRank.get(rank) ?? 0) + 1);
        }
        const ranksText = [...byRank].map(([rank, number]) => `${rank}: ${number}`).join(", ");
        line(`skill ${profession}`, entries, `  ranks ${ranksText}`);
    }
    for (const [spell, entries] of [...services.weapons].sort((a, b) => a[0] - b[0])) {
        line(services.weaponSkills.get(spell)?.name ?? String(spell), entries);
    }
    for (const [service, entries] of [...services.services].sort()) {
        line(service, entries);
    }
    console.log(`  French names: ${french.size}; mailboxes left out (no service NPC on their map): ${summary.mailboxesLeftOut}`);
    console.log(`  trainers left out, their category unknown (${summary.uncategorized.length}):`);
    for (const trainer of summary.uncategorized) {
        console.log(`    ${trainer}`);
    }
}

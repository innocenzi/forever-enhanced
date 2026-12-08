// Compares our generated encyclopedia (encyclopedia/*.lua, the format in
// modules/interface/encyclopedia/database.lua's header) with forever-db, Polestar's open
// database of Forever's quests (github.com/fitzforge/polestar, forever-db/), and prints where
// they disagree: leads to check in game, never data. It writes no generated file, and
// nothing of forever-db goes into the addon: its tables are GPL-3.0, its corrections' notes
// and sources CC BY 4.0, and the generators never read it.
//
// One pinned release (FOREVERDB_VERSION, its zip downloaded once into tools/.cache/foreverdb/,
// gitignored, and read in memory): its tables (data/*.jsonl: quest, quest_start, quest_end,
// quest_objective, npc, object, item, item_source, spawn) and its corrections
// (corrections/{quests,npcs,objects,items}.json: fixes checked by hand, each naming its
// source). Its tables keep only what an independent source holds, and its item_source lists
// only the items quests need, which bounds the drop comparison below.
//
// What it compares, for entries both sides have unless said otherwise:
//   - quests only one side has, Classic's IDs apart from Forever's own (90000 and up);
//   - a quest's level and required level, starters and enders (when both name some, or
//     only one does), and its item objectives (counts that differ, counts only forever-db
//     gives, items only one side asks for);
//   - NPCs only one side has (forever-db's split by whether it places them), NPC levels;
//   - NPCs and objects one side places and the other doesn't (outside dungeons: forever-db
//     places nothing inside an instance, where our data places them at the entrance);
//   - the NPCs, objects and items one side says an item comes from and the other doesn't,
//     for items forever-db gives a source for (ours "*", a world drop, left out for NPCs).
// And the corrections whose fact our data doesn't hold (a quest's level, starters,
// prerequisites, a quest forever-db removes, an NPC's rank or place, a drop or a vendor
// it removes), printed with their source and note: the most valuable leads, each already
// checked against something. Fields our data doesn't have (xp, objective text, roles) are
// counted as not compared.
//
// The run names both client builds (a release is made from one, often older than ours):
// a difference may be the game changing between them. A lead is checked in game (or against
// EG Link's records) before a generator changes: forever-db is a cross-check, never a source.
// --out writes { encyclopedia: our line 1, foreverDB, categories: { <key>: { title, entries:
// [{ id, name, ours?, theirs? }] } }, corrections: [{ section, id, name, facts, source, note }] }.
//
//   bun run crosscheck                    print each category's count and a few examples
//   bun run crosscheck --out <file>       also write every entry as JSON
//   bun run crosscheck --refresh          download the release again

import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { inflateRawSync } from "node:zlib";
import { parseSpawns, records } from "./services";
import { cached } from "./wago";

/** The forever-db release compared with (its tag is data-v<version>). */
export const FOREVERDB_VERSION = "2026.11.2";

const CACHE = "tools/.cache/foreverdb";
const RELEASE = `https://github.com/fitzforge/polestar/releases/download/data-v${FOREVERDB_VERSION}/forever-db-${FOREVERDB_VERSION}.zip`;
/** Forever's own quests start at this ID; below it, Classic's. */
const FOREVER_QUESTS = 90000;
/** How far (in map percent) one of a correction's points may be from ours to be the same. */
const NEAR = 2;
/** Examples printed per category. */
const EXAMPLES = 5;
/** Every Classic class (bit classID - 1): a quest for all of them is for every class. */
const ALL_CLASSES = 1503;
// Forever's players' races by faction (requiredRaces bits), as tools/encyclopedia.ts writes
// a quest's races: only when some, not all, of a faction's.
const ALLIANCE_RACES = [1n, 4n, 8n, 64n, 1n << 32n].reduce((a, b) => a | b);
const HORDE_RACES = [2n, 16n, 32n, 128n, 1n << 33n].reduce((a, b) => a | b);

// forever-db ------------------------------------------------------------------------------

type Json = Record<string, any>;
type Ref = { kind: string; id: number };
type ForeverDB = {
    quests: Map<number, Json>;
    starts: Map<number, Ref[]>;
    ends: Map<number, Ref[]>;
    objectives: Map<number, Json[]>;
    npcs: Map<number, Json>;
    objects: Map<number, Json>;
    items: Map<number, Json>;
    /** An item's sources, by kind (npc, object, item). */
    sources: Map<number, Map<string, Set<number>>>;
    /** "npc:<id>" and "object:<id>" of what it places. */
    placed: Set<string>;
    corrections: Record<"quests" | "npcs" | "objects" | "items", Record<string, Json>>;
    clientBuild: string;
};

/** The files of a zip whose path matches `wanted`, as text, by path. */
function unzip(zip: Uint8Array, wanted: (name: string) => boolean): Map<string, string> {
    const view = new DataView(zip.buffer, zip.byteOffset, zip.byteLength);
    // The end of central directory record: found from the end (a comment may follow it).
    let end = zip.length - 22;
    while (end >= 0 && view.getUint32(end, true) !== 0x06054b50) {
        end--;
    }
    if (end < 0) {
        throw new Error("not a zip: no end of central directory");
    }
    const found = new Map<string, string>();
    let at = view.getUint32(end + 16, true);
    for (let entry = view.getUint16(end + 10, true); entry > 0; entry--) {
        if (view.getUint32(at, true) !== 0x02014b50) {
            throw new Error("zip: bad central directory entry");
        }
        const method = view.getUint16(at + 10, true);
        const size = view.getUint32(at + 20, true);
        const nameLength = view.getUint16(at + 28, true);
        const local = view.getUint32(at + 42, true);
        const name = new TextDecoder().decode(zip.subarray(at + 46, at + 46 + nameLength));
        if (wanted(name)) {
            const start = local + 30 + view.getUint16(local + 26, true) + view.getUint16(local + 28, true);
            const bytes = zip.subarray(start, start + size);
            if (method !== 0 && method !== 8) {
                throw new Error(`zip: ${name} is compressed with method ${method}`);
            }
            found.set(name, new TextDecoder().decode(method === 8 ? inflateRawSync(bytes) : bytes));
        }
        at += 46 + nameLength + view.getUint16(at + 30, true) + view.getUint16(at + 32, true);
    }
    return found;
}

function groupBy<Row extends Json>(rows: Row[], key: string): Map<number, Row[]> {
    const groups = new Map<number, Row[]>();
    for (const row of rows) {
        const list = groups.get(row[key]) ?? [];
        list.push(row);
        groups.set(row[key], list);
    }
    return groups;
}

/** The pinned release, kept in `<repoRoot>/tools/.cache/foreverdb/`. */
async function foreverDB(repoRoot: string, refresh: boolean): Promise<ForeverDB> {
    const zip = await cached(path.join(repoRoot, CACHE, `forever-db-${FOREVERDB_VERSION}.zip`), RELEASE, refresh);
    const files = unzip(zip, (name) => /(^|\/)(data\/\w+\.jsonl|corrections\/\w+\.json|index\.json)$/.test(name));
    const file = (suffix: string) => {
        const name = [...files.keys()].find((found) => found === suffix || found.endsWith(`/${suffix}`));
        if (name === undefined) {
            throw new Error(`forever-db ${FOREVERDB_VERSION} has no ${suffix}`);
        }
        return files.get(name) ?? "";
    };
    const table = (name: string): Json[] =>
        file(`data/${name}.jsonl`)
            .split("\n")
            .filter((line) => line !== "")
            .map((line) => JSON.parse(line));
    const byID = (name: string) => new Map(table(name).map((row) => [row.id as number, row]));

    const sources = new Map<number, Map<string, Set<number>>>();
    for (const row of table("item_source")) {
        const kinds = sources.get(row.item) ?? new Map<string, Set<number>>();
        const ids = kinds.get(row.kind) ?? new Set<number>();
        ids.add(row.id);
        kinds.set(row.kind, ids);
        sources.set(row.item, kinds);
    }
    const index = JSON.parse(file("index.json"));
    if (index.version !== FOREVERDB_VERSION) {
        throw new Error(`forever-db's zip is version ${index.version}, not ${FOREVERDB_VERSION}`);
    }
    const correction = (name: string) => JSON.parse(file(`corrections/${name}.json`)) as Record<string, Json>;
    return {
        quests: byID("quest"),
        starts: groupBy(table("quest_start"), "quest") as Map<number, Ref[]>,
        ends: groupBy(table("quest_end"), "quest") as Map<number, Ref[]>,
        objectives: groupBy(table("quest_objective"), "quest"),
        npcs: byID("npc"),
        objects: byID("object"),
        items: byID("item"),
        sources,
        placed: new Set(table("spawn").map((row) => `${row.kind}:${row.id}`)),
        corrections: {
            quests: correction("quests"),
            npcs: correction("npcs"),
            objects: correction("objects"),
            items: correction("items"),
        },
        clientBuild: index.clientBuild,
    };
}

// Our encyclopedia -------------------------------------------------------------------------
// Field positions in each record (database.lua's header).

const QUEST = { name: 1, level: 2, requiredLevel: 3, startedBy: 5, endedBy: 6, requiredItems: 8 } as const;
const QUEST_MORE = { previous: 9, previousAny: 10, next: 11, classes: 19, races: 20, exclusive: 21 } as const;
const QUEST_LAST = { breadcrumbFor: 22, skill: 23 } as const;
const NPC = { name: 1, minLevel: 3, maxLevel: 4, rank: 5, spawns: 7, friendlyTo: 13, dungeon: 14 } as const;
const OBJECT = { name: 1, spawns: 3, dungeon: 7 } as const;
const ITEM = { name: 1, droppedBy: 3, containedInObjects: 4, containedInItems: 5, soldBy: 6 } as const;

type Records = Map<number, string[]>;
type Ours = { quests: Records; npcs: Records; objects: Records; items: Records; header: string };

async function encyclopedia(repoRoot: string): Promise<Ours> {
    const read = (file: string) => readFile(path.join(repoRoot, "encyclopedia", file), "utf8");
    const [quests, npcs, objects, items] = await Promise.all(
        ["quests.lua", "npcs.lua", "objects.lua", "items.lua"].map(read),
    );
    const byID = (lua: string, name: string): Records =>
        new Map(records(lua, name).map((fields) => [Number(fields[0]), fields]));
    return {
        quests: byID(quests, "QUESTS"),
        npcs: byID(npcs, "NPCS"),
        objects: byID(objects, "OBJECTS"),
        items: byID(items, "ITEMS"),
        header: quests.slice(0, quests.indexOf("\n")),
    };
}

const field = (fields: string[] | undefined, at: number) => fields?.[at] ?? "";
const list = (text: string) => text.split(",").filter((part) => part !== "");
/** The IDs of a drop list ("<id>:<chance>" or "<id>"). */
const dropIDs = (text: string) => new Set(list(text).map((part) => Number(part.split(":")[0])));
const numbers = (text: string) => list(text).map(Number);
const unescape = (text: string) => text.replace(/\\(n|\\)/g, (_, c) => (c === "n" ? "\n" : "\\"));

// Comparison ----------------------------------------------------------------------------

/** One disagreement: the entry, and what each side says (absent: it says nothing). */
type Entry = { id: number; name: string; ours?: string; theirs?: string };
type Category = { key: string; title: string; entries: Entry[] };
/** A correction whose facts our data doesn't hold: those facts, its sources and its note. */
type Lead = {
    section: string;
    id: number;
    name: string;
    facts: { fact: string; ours: string; theirs: string }[];
    source: Json[];
    note: string;
};

const sameSet = (a: Iterable<string | number>, b: Iterable<string | number>) => {
    const left = new Set([...a].map(String));
    const right = new Set([...b].map(String));
    return left.size === right.size && [...left].every((value) => right.has(value));
};
const sortedText = (values: Iterable<string | number>) =>
    [...new Set([...values].map(String))].sort((a, b) => a.localeCompare(b, "en", { numeric: true })).join(",");
const letter = (kind: string) => (kind === "npc" ? "n" : kind === "object" ? "o" : "i");
const refs = (rows: Ref[] | undefined) => (rows ?? []).map((row) => letter(row.kind) + row.id);

const category = (key: string, title: string): Category => ({ key, title, entries: [] });

function compareQuests(ours: Ours, fdb: ForeverDB): Category[] {
    const name = (id: number) => unescape(field(ours.quests.get(id), QUEST.name)) || fdb.quests.get(id)?.title || "";
    const oursOnly = category("questsOursOnly", "quests only ours (Classic's IDs)");
    const oursOnlyForever = category("questsOursOnlyForever", "quests only ours (Forever's own)");
    const theirsOnly = category("questsTheirsOnly", "quests only forever-db's (Classic's IDs)");
    const theirsOnlyForever = category("questsTheirsOnlyForever", "quests only forever-db's (Forever's own)");
    const level = category("questLevel", "quest level");
    const requiredLevel = category("questRequiredLevel", "quest required level");
    const starters = category("questStarters", "quest starters (both name some)");
    const startersOneSide = category("questStartersOneSide", "quest starters (only one side names any)");
    const enders = category("questEnders", "quest enders (both name some)");
    const endersOneSide = category("questEndersOneSide", "quest enders (only one side names any)");
    const counts = category("objectiveCounts", "item objective counts");
    const missingCounts = category("objectiveCountsTheirsOnly", "item objective counts only forever-db gives");
    // Ours: only for quests forever-db gives item objectives for (it has none for a third).
    const objectiveItems = category("objectiveItems", "item objectives only one side asks for");

    for (const id of ours.quests.keys()) {
        if (!fdb.quests.has(id)) {
            (id >= FOREVER_QUESTS ? oursOnlyForever : oursOnly).entries.push({ id, name: name(id) });
        }
    }
    for (const [id, quest] of fdb.quests) {
        if (!ours.quests.has(id)) {
            const has = [fdb.starts.has(id) ? "starter" : "", fdb.ends.has(id) ? "ender" : ""].filter(Boolean);
            const entry = { id, name: quest.title ?? "", theirs: has.length > 0 ? has.join(" and ") : "neither starter nor ender" };
            (id >= FOREVER_QUESTS ? theirsOnlyForever : theirsOnly).entries.push(entry);
        }
    }
    for (const [id, fields] of ours.quests) {
        const quest = fdb.quests.get(id);
        if (!quest) {
            continue;
        }
        const compareNumber = (into: Category, at: number, theirs: number | undefined) => {
            const value = field(fields, at);
            if (theirs !== undefined && value !== "" && Number(value) !== theirs) {
                into.entries.push({ id, name: name(id), ours: value, theirs: String(theirs) });
            }
        };
        compareNumber(level, QUEST.level, quest.level);
        compareNumber(requiredLevel, QUEST.requiredLevel, quest.min_level);
        const compareRefs = (both: Category, oneSide: Category, at: number, theirs: string[]) => {
            const value = list(field(fields, at));
            if (!sameSet(value, theirs)) {
                const entry = { id, name: name(id), ours: sortedText(value), theirs: sortedText(theirs) };
                (value.length > 0 && theirs.length > 0 ? both : oneSide).entries.push(entry);
            }
        };
        compareRefs(starters, startersOneSide, QUEST.startedBy, refs(fdb.starts.get(id)));
        compareRefs(enders, endersOneSide, QUEST.endedBy, refs(fdb.ends.get(id)));

        const theirItems = new Map<number, number | undefined>();
        for (const objective of fdb.objectives.get(id) ?? []) {
            if (objective.kind === "item") {
                theirItems.set(objective.target, objective.count);
            }
        }
        const ourItems = new Map<number, number | undefined>();
        for (const part of list(field(fields, QUEST.requiredItems))) {
            const [item, count] = part.split(":").map(Number);
            ourItems.set(item, count || undefined);
        }
        for (const [item, count] of ourItems) {
            const theirs = theirItems.get(item);
            if (!theirItems.has(item)) {
                if (theirItems.size > 0) {
                    objectiveItems.entries.push({ id, name: name(id), ours: `item ${item}` });
                }
            } else if (count !== undefined && theirs !== undefined && count !== theirs) {
                counts.entries.push({ id, name: name(id), ours: `item ${item}: ${count}`, theirs: `item ${item}: ${theirs}` });
            } else if (count === undefined && theirs !== undefined) {
                missingCounts.entries.push({ id, name: name(id), theirs: `item ${item}: ${theirs}` });
            }
        }
        for (const item of theirItems.keys()) {
            if (!ourItems.has(item)) {
                objectiveItems.entries.push({ id, name: name(id), theirs: `item ${item}` });
            }
        }
    }
    return [
        oursOnly,
        oursOnlyForever,
        theirsOnly,
        theirsOnlyForever,
        level,
        requiredLevel,
        starters,
        startersOneSide,
        enders,
        endersOneSide,
        counts,
        missingCounts,
        objectiveItems,
    ];
}

function compareNPCsAndObjects(ours: Ours, fdb: ForeverDB): Category[] {
    const oursOnly = category("npcsOursOnly", "NPCs only ours");
    const theirsPlaced = category("npcsTheirsOnlyPlaced", "NPCs only forever-db's (placed)");
    const theirsUnplaced = category("npcsTheirsOnlyUnplaced", "NPCs only forever-db's (not placed)");
    const levels = category("npcLevels", "NPC levels");
    const npcOursPlaced = category("npcsPlacedOnlyOurs", "NPCs only we place");
    const npcTheirsPlaced = category("npcsPlacedOnlyTheirs", "NPCs only forever-db places");
    const objectOursPlaced = category("objectsPlacedOnlyOurs", "objects only we place");
    const objectTheirsPlaced = category("objectsPlacedOnlyTheirs", "objects only forever-db places");

    for (const [id, fields] of ours.npcs) {
        const npc = fdb.npcs.get(id);
        const name = unescape(field(fields, NPC.name));
        if (!npc) {
            oursOnly.entries.push({ id, name });
            continue;
        }
        const min = field(fields, NPC.minLevel);
        const max = field(fields, NPC.maxLevel);
        if (min !== "" && npc.level_min !== undefined && (Number(min) !== npc.level_min || Number(max) !== npc.level_max)) {
            levels.entries.push({ id, name, ours: `${min}-${max}`, theirs: `${npc.level_min}-${npc.level_max}` });
        }
        if (field(fields, NPC.dungeon) === "") {
            const placedHere = field(fields, NPC.spawns) !== "";
            const placedThere = fdb.placed.has(`npc:${id}`);
            if (placedHere && !placedThere) {
                npcOursPlaced.entries.push({ id, name });
            } else if (placedThere && !placedHere) {
                npcTheirsPlaced.entries.push({ id, name });
            }
        }
    }
    for (const [id, npc] of fdb.npcs) {
        if (!ours.npcs.has(id)) {
            (fdb.placed.has(`npc:${id}`) ? theirsPlaced : theirsUnplaced).entries.push({ id, name: npc.name ?? "" });
        }
    }
    for (const [id, fields] of ours.objects) {
        if (!fdb.objects.has(id) || field(fields, OBJECT.dungeon) !== "") {
            continue;
        }
        const name = unescape(field(fields, OBJECT.name));
        const placedHere = field(fields, OBJECT.spawns) !== "";
        const placedThere = fdb.placed.has(`object:${id}`);
        if (placedHere && !placedThere) {
            objectOursPlaced.entries.push({ id, name });
        } else if (placedThere && !placedHere) {
            objectTheirsPlaced.entries.push({ id, name });
        }
    }
    return [
        oursOnly,
        theirsPlaced,
        theirsUnplaced,
        levels,
        npcOursPlaced,
        npcTheirsPlaced,
        objectOursPlaced,
        objectTheirsPlaced,
    ];
}

function compareSources(ours: Ours, fdb: ForeverDB): Category[] {
    const kinds = [
        { kind: "npc", at: ITEM.droppedBy, what: "NPCs", names: ours.npcs, theirNames: fdb.npcs },
        { kind: "object", at: ITEM.containedInObjects, what: "objects", names: ours.objects, theirNames: fdb.objects },
        { kind: "item", at: ITEM.containedInItems, what: "containers", names: ours.items, theirNames: fdb.items },
    ];
    const categories: Category[] = [];
    for (const { kind, at, what, names, theirNames } of kinds) {
        const oursOnly = category(`${kind}SourcesOursOnly`, `${what} only we say an item comes from`);
        const theirsOnly = category(`${kind}SourcesTheirsOnly`, `${what} only forever-db says an item comes from`);
        const sourceName = (id: number) =>
            `${letter(kind)}${id} ${unescape(field(names.get(id), 1)) || theirNames.get(id)?.name || ""}`.trim();
        for (const [item, theirKinds] of fdb.sources) {
            const fields = ours.items.get(item);
            if (!fields) {
                continue;
            }
            const text = field(fields, at);
            if (kind === "npc" && text === "*") {
                continue;
            }
            const name = unescape(field(fields, ITEM.name));
            const here = dropIDs(text);
            const there = theirKinds.get(kind) ?? new Set<number>();
            for (const source of here) {
                if (!there.has(source)) {
                    oursOnly.entries.push({ id: item, name, ours: sourceName(source) });
                }
            }
            for (const source of there) {
                if (!here.has(source)) {
                    theirsOnly.entries.push({ id: item, name, theirs: sourceName(source) });
                }
            }
        }
        categories.push(oursOnly, theirsOnly);
    }
    return categories;
}

// Corrections -----------------------------------------------------------------------------

/** "n1,o2" of a correction's { npc: [...], object: [...], item: [...] }, only the kinds it gives. */
function correctionRefs(value: Json): { kinds: string[]; refs: string[] } {
    const kinds = Object.keys(value).filter((kind) => Array.isArray(value[kind]));
    return { kinds: kinds.map(letter), refs: kinds.flatMap((kind) => (value[kind] as number[]).map((id) => letter(kind) + id)) };
}

const normalizedClasses = (mask: number) => ((mask & ALL_CLASSES) === ALL_CLASSES ? 0 : mask);
function normalizedRaces(mask: bigint): string {
    const alliance = mask & ALLIANCE_RACES;
    const horde = mask & HORDE_RACES;
    const whole = (part: bigint, all: bigint) => part === 0n || part === all;
    return whole(alliance, ALLIANCE_RACES) && whole(horde, HORDE_RACES) ? "" : String(alliance | horde);
}

/** Whether `points` (map percent) has a point within NEAR of each of `wanted`'s. */
function nearAll(wanted: number[][], points: number[][] | undefined): boolean {
    return wanted.every(([x, y]) => (points ?? []).some(([px, py]) => Math.hypot(px - x, py - y) <= NEAR));
}

type Counted = { compared: number; agreeing: number; notCompared: Map<string, number>; missing: number };
type Check = (fact: string, ours: string, theirs: string, same: boolean) => void;

/**
 * Runs `body` on one correction, which calls `check` on each fact it compares, and adds a
 * lead for the facts that differ. `skip(fact)` counts a fact our data doesn't have.
 */
function judge(
    section: string,
    id: number,
    name: string,
    correction: Json,
    counted: Counted,
    leads: Lead[],
    body: (check: Check, skip: (fact: string) => void) => void,
) {
    const facts: Lead["facts"] = [];
    let compared = false;
    body(
        (fact, ours, theirs, same) => {
            compared = true;
            if (!same) {
                facts.push({ fact, ours, theirs });
            }
        },
        (fact) => counted.notCompared.set(fact, (counted.notCompared.get(fact) ?? 0) + 1),
    );
    if (compared) {
        counted.compared++;
        if (facts.length === 0) {
            counted.agreeing++;
        }
    }
    if (facts.length > 0) {
        leads.push({ section, id, name, facts, source: [correction.source].flat(), note: correction.note ?? "" });
    }
}

function questCorrections(ours: Ours, fdb: ForeverDB, counted: Counted): Lead[] {
    const leads: Lead[] = [];
    for (const [key, correction] of Object.entries(fdb.corrections.quests)) {
        const id = Number(key);
        const fields = ours.quests.get(id);
        if (correction.remove) {
            // A quest it takes out of the data: a lead while ours has it.
            judge("quests", id, unescape(field(fields, QUEST.name)), correction, counted, leads, (check) =>
                check("remove", fields ? "in our data" : "", "not in the game", !fields),
            );
            continue;
        }
        if (!fields) {
            counted.missing++;
            continue;
        }
        const name = unescape(field(fields, QUEST.name));
        judge("quests", id, name, correction, counted, leads, (check, skip) => {
            for (const [fact, value] of Object.entries<any>(correction.set ?? {})) {
                switch (fact) {
                    case "title":
                        check(fact, name, value, name === value);
                        break;
                    case "level":
                    case "minLevel": {
                        const mine = field(fields, fact === "level" ? QUEST.level : QUEST.requiredLevel);
                        check(fact, mine, String(value), Number(mine) === value);
                        break;
                    }
                    case "start":
                    case "end": {
                        // Only the kinds it lists (an absent "item": item starters not corrected).
                        const { kinds, refs: theirs } = correctionRefs(value);
                        const at = fact === "start" ? QUEST.startedBy : QUEST.endedBy;
                        const mine = list(field(fields, at)).filter((ref) => kinds.includes(ref[0]));
                        check(fact, sortedText(mine), sortedText(theirs), sameSet(mine, theirs));
                        break;
                    }
                    // pre: every prerequisite; preAll: those all needed (our previous); preAny:
                    // those any one of which is enough (our previousAny).
                    case "pre":
                    case "preAll":
                    case "preAny": {
                        const all = list(field(fields, QUEST_MORE.previous));
                        const any = list(field(fields, QUEST_MORE.previousAny));
                        const mine = fact === "pre" ? [...all, ...any] : fact === "preAll" ? all : any;
                        const label = { pre: "prerequisites", preAll: "prerequisites (all)", preAny: "prerequisites (any)" }[fact];
                        check(label, sortedText(mine), sortedText(value), sameSet(mine, value));
                        break;
                    }
                    case "excl": {
                        const mine = numbers(field(fields, QUEST_MORE.exclusive));
                        check("exclusive", sortedText(mine), sortedText(value), sameSet(mine, value));
                        break;
                    }
                    // null: none.
                    case "next":
                    case "breadcrumbFor": {
                        const mine = field(fields, fact === "next" ? QUEST_MORE.next : QUEST_LAST.breadcrumbFor);
                        check(fact, mine, String(value ?? ""), mine === String(value ?? ""));
                        break;
                    }
                    case "classes": {
                        const mine = normalizedClasses(Number(field(fields, QUEST_MORE.classes)) || 0);
                        const theirs = normalizedClasses(value ?? 0);
                        check(fact, String(mine || ""), String(theirs || ""), mine === theirs);
                        break;
                    }
                    case "races": {
                        const theirs = normalizedRaces(BigInt(value ?? 0));
                        check(fact, field(fields, QUEST_MORE.races), theirs, field(fields, QUEST_MORE.races) === theirs);
                        break;
                    }
                    case "skillLevel": {
                        const rank = field(fields, QUEST_LAST.skill).split(":")[1] ?? "";
                        check("skill rank", rank, String(value), Number(rank) === value);
                        break;
                    }
                    case "objectives": {
                        // Only the items: our data has no kill, object or event objectives to compare.
                        const theirs = (value as Json[]).filter((objective) => objective.type === "item");
                        const mine = new Map<number, string>();
                        for (const part of list(field(fields, QUEST.requiredItems))) {
                            const [item, count] = part.split(":");
                            mine.set(Number(item), count ?? "");
                        }
                        if (theirs.length === 0 && mine.size === 0) {
                            skip("objectives without items");
                            break;
                        }
                        // A count we don't know agrees with any.
                        const same =
                            theirs.length === mine.size &&
                            theirs.every(
                                (objective) =>
                                    mine.has(objective.id) &&
                                    (mine.get(objective.id) === "" || Number(mine.get(objective.id)) === objective.count),
                            );
                        const theirText = theirs.map((objective) => `${objective.id}:${objective.count}`).join(",");
                        check("item objectives", field(fields, QUEST.requiredItems), theirText, same);
                        break;
                    }
                    default:
                        skip(fact);
                }
            }
        });
    }
    return leads;
}

function placeCorrections(
    section: "npcs" | "objects",
    entries: Records,
    at: { name: number; spawns: number },
    fdb: ForeverDB,
    counted: Counted,
): Lead[] {
    const leads: Lead[] = [];
    for (const [key, correction] of Object.entries(fdb.corrections[section])) {
        const id = Number(key);
        const fields = entries.get(id);
        if (!fields) {
            counted.missing++;
            continue;
        }
        const name = unescape(field(fields, at.name));
        judge(section, id, name, correction, counted, leads, (check, skip) => {
            // Its points on a map. set: in place of the others there (often a patrol's path),
            // so each of ours must be near one of them; addSpawns: besides them, so each of
            // them must be near one of ours.
            const spawns = parseSpawns(field(fields, at.spawns));
            const text = (map: string, points: number[][] | undefined) =>
                points === undefined ? "" : `${map}@${points.map(([x, y]) => `${x},${y}`).join(";")}`;
            for (const [map, place] of Object.entries<Json>(correction.set?.spawns ?? {})) {
                const mine = spawns.get(Number(map));
                const same = mine !== undefined && nearAll(mine, place.pts);
                check("spawns", text(map, mine), text(map, place.pts), same);
            }
            for (const [map, place] of Object.entries<Json>(correction.addSpawns ?? {})) {
                const mine = spawns.get(Number(map));
                check("added spawns", text(map, mine), text(map, place.pts), nearAll(place.pts, mine));
            }
            for (const [fact, value] of Object.entries<any>(correction.set ?? {})) {
                if (fact === "spawns") {
                    continue;
                } else if (fact === "name") {
                    check(fact, name, value, name === value);
                } else if (fact === "rank" && section === "npcs") {
                    check(fact, field(fields, NPC.rank), String(value), Number(field(fields, NPC.rank)) === value);
                } else if (fact === "level" && section === "npcs") {
                    const range = `${field(fields, NPC.minLevel)}-${field(fields, NPC.maxLevel)}`;
                    check(fact, range, `${value}-${value}`, range === `${value}-${value}`);
                } else if (fact === "faction" && section === "npcs") {
                    // null: friendly to neither.
                    const mine = field(fields, NPC.friendlyTo);
                    check(fact, mine, value ?? "", mine === (value ?? ""));
                } else {
                    skip(fact);
                }
            }
        });
    }
    return leads;
}

function itemCorrections(ours: Ours, fdb: ForeverDB, counted: Counted): Lead[] {
    const leads: Lead[] = [];
    for (const [key, correction] of Object.entries(fdb.corrections.items)) {
        const id = Number(key);
        const fields = ours.items.get(id);
        if (!fields) {
            counted.missing++;
            continue;
        }
        judge("items", id, unescape(field(fields, ITEM.name)), correction, counted, leads, (check, skip) => {
            const droppers = { npc: field(fields, ITEM.droppedBy), object: field(fields, ITEM.containedInObjects) };
            for (const kind of ["npc", "object"] as const) {
                const mine = dropIDs(droppers[kind]);
                for (const removed of correction.removeDrops?.[kind] ?? []) {
                    const ref = letter(kind) + removed;
                    check("removeDrops", mine.has(removed) ? `${ref} drops it` : "", `${ref} doesn't`, !mine.has(removed));
                }
                for (const added of correction.addDrops?.[kind] ?? []) {
                    const ref = letter(kind) + added;
                    const has = mine.has(added) || droppers[kind] === "*";
                    check("addDrops", has ? `${ref} drops it` : "", `${ref} drops it`, has);
                }
            }
            const vendors = dropIDs(field(fields, ITEM.soldBy));
            for (const removed of correction.removeVendors ?? []) {
                check("removeVendors", vendors.has(removed) ? `n${removed} sells it` : "", `n${removed} doesn't`, !vendors.has(removed));
            }
            if (correction.dropRequires) {
                skip("dropRequires");
            }
        });
    }
    return leads;
}

// Report --------------------------------------------------------------------------------

function printCategory(category: Category) {
    const ids = new Set(category.entries.map((entry) => entry.id)).size;
    const many = ids !== category.entries.length ? ` (${ids} entries)` : "";
    console.log(`  ${category.title}: ${category.entries.length}${many}`);
    for (const entry of category.entries.slice(0, EXAMPLES)) {
        const sides =
            entry.ours !== undefined && entry.theirs !== undefined
                ? `: ours ${entry.ours || "none"}, forever-db ${entry.theirs || "none"}`
                : entry.ours !== undefined
                  ? `: ${entry.ours}`
                  : entry.theirs !== undefined
                    ? `: ${entry.theirs}`
                    : "";
        console.log(`      ${entry.id} ${entry.name}${sides}`);
    }
}

function printLead(lead: Lead) {
    console.log(`  ${lead.section} ${lead.id} ${lead.name}`);
    for (const { fact, ours, theirs } of lead.facts) {
        console.log(`      ${fact}: ours ${ours || "none"}, forever-db ${theirs || "none"}`);
    }
    console.log(`      source: ${lead.source.map((source) => `${source.kind}: ${source.ref}`).join("; ")}`);
    console.log(`      note: ${lead.note}`);
}

if (import.meta.main) {
    const args = Bun.argv.slice(2);
    const refresh = args.includes("--refresh");
    const outIndex = args.indexOf("--out");
    const out = outIndex >= 0 ? args[outIndex + 1] : undefined;
    if (outIndex >= 0 && !out) {
        throw new Error("--out needs a file, e.g. --out crosscheck.json");
    }
    const repoRoot = path.resolve(import.meta.dir, "..");
    const [ours, fdb] = await Promise.all([encyclopedia(repoRoot), foreverDB(repoRoot, refresh)]);

    const categories = [...compareQuests(ours, fdb), ...compareNPCsAndObjects(ours, fdb), ...compareSources(ours, fdb)];
    const counted: Counted = { compared: 0, agreeing: 0, notCompared: new Map(), missing: 0 };
    const leads = [
        ...questCorrections(ours, fdb, counted),
        ...placeCorrections("npcs", ours.npcs, NPC, fdb, counted),
        ...placeCorrections("objects", ours.objects, OBJECT, fdb, counted),
        ...itemCorrections(ours, fdb, counted),
    ];

    const build = ours.header.match(/build (\d+(?:\.\d+)+)/)?.[1] ?? "?";
    console.log(`Our encyclopedia (build ${build}) against forever-db ${FOREVERDB_VERSION} (build ${fdb.clientBuild})`);
    const sizes = (what: string, mine: Records, theirs: Map<number, unknown>) => {
        const both = [...mine.keys()].filter((id) => theirs.has(id)).length;
        return `${what} ${mine.size} / ${theirs.size} (${both} both)`;
    };
    console.log(
        `  ours / forever-db's: ${[
            sizes("quests", ours.quests, fdb.quests),
            sizes("NPCs", ours.npcs, fdb.npcs),
            sizes("objects", ours.objects, fdb.objects),
            sizes("items", ours.items, fdb.items),
        ].join(", ")}`,
    );
    console.log("Disagreements (a count of pairs is followed by the entries they are about):");
    for (const category of categories) {
        printCategory(category);
    }

    const byFact = new Map<string, number>();
    for (const lead of leads) {
        for (const { fact } of lead.facts) {
            const key = `${lead.section} ${fact}`;
            byFact.set(key, (byFact.get(key) ?? 0) + 1);
        }
    }
    const list = (counts: Map<string, number>) => [...counts].map(([what, number]) => `${what} ${number}`).join(", ");
    console.log(
        `Corrections: ${counted.compared} compared, ${counted.agreeing} agree with ours, ${leads.length} don't ` +
            `(${list(byFact)}); ${counted.missing} about entries we don't have`,
    );
    console.log(`  facts not compared (our data has none): ${list(counted.notCompared)}`);
    for (const lead of leads) {
        printLead(lead);
    }

    if (out) {
        const report = {
            encyclopedia: ours.header,
            foreverDB: { version: FOREVERDB_VERSION, clientBuild: fdb.clientBuild },
            categories: Object.fromEntries(
                categories.map((category) => [category.key, { title: category.title, entries: category.entries }]),
            ),
            corrections: leads,
        };
        await writeFile(path.resolve(out), `${JSON.stringify(report, null, "\t")}\n`);
        console.log(`Wrote ${path.resolve(out)}`);
    }
}

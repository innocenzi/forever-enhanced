// What Wowhead's WoW Forever pages told us, kept in tools/data/wowhead: committed, so the
// generators rebuild the same data on any clone. tools/wowhead.ts fills it from the pages it
// reads (its cache, tools/.cache/wowhead, is only where they land first and can be lost);
// the generators read nothing else of Wowhead's.
//
// It keeps more than the generators use today, so that using more later rarely means reading
// Wowhead again: every tab of every page read but LEFT_OUT_TABS, every field of their rows
// but DROPPED_FIELDS (Wowhead's own bookkeeping, and what the client's tables already hold).
//
//   lists.json            the lists read: the items "Obtained through fishing" (`fished`), and
//                         when the quest list was read with the quests its "Spell rewarded"
//                         filter lists (`quests`)
//   quests.json           the quest list: a row per quest, by ID (rewards, level, money, xp,
//                         reputation, firstseenpatch...). The reference for a quest.
//   pages/<kind>.json     a line per page read, by ID: when (`at`), its `name`, an NPC's model
//                         (`displayID`), a quest's `rewards`, and its `tabs`: each tab's rows
//                         in Wowhead's order, a row being the ID of what it lists with what
//                         the tab says of the two together (count, outof, cost, stock...), or
//                         the bare ID when it says nothing more. `"found":false`: a page
//                         Wowhead doesn't have. A tab is whole: a page read lists everything.
//   entities/<kind>.json  a line per thing the tabs' rows name, by ID: what Wowhead says of
//                         it wherever it lists it (an NPC's name, levels, zones, reaction, a
//                         spell's reagents and skill, an item's sources...), fields joined
//                         across rows, the latest read winning. Quests' rows in tabs are not
//                         the quest list's (other fields, and rewards that differ): they are
//                         kept here, apart from quests.json.
//
// Every file is one JSON object, an entry a line, sorted by ID: a page read again changes
// its own lines. Empty values (null, "", [], {}) are left out everywhere.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { KINDS, type Kind, type QuestList, type QuestRewards, type Row, type WowheadPage } from "./pages";

export type { Row } from "./pages";

export const DATA = path.join(import.meta.dir, "..", "data", "wowhead");

/** What a tab's rows are. */
export type EntityKind = "npc" | "item" | "object" | "quest" | "spell" | "zone" | "currency" | "achievement";
export type Attributes = Record<string, unknown>;

/** A page read: `tabs` holds each tab's rows (`{ id, ...what the tab says of it }`). */
export type PageRecord = {
    /** When it was read (ISO, to the second). */
    at: string;
    /** False for a page Wowhead doesn't have. */
    found: boolean;
    name?: string;
    /** An NPC's model (its CreatureDisplayInfo ID). */
    displayID?: number;
    /** What a quest page's Rewards section links to. */
    rewards?: QuestRewards;
    tabs: Record<string, Row[]>;
};

export type Dataset = {
    /** The items Wowhead says are fished. */
    fished?: { at: string; items: number[] };
    /** When the quest list was read, and the quests its "Spell rewarded" filter lists. */
    questList?: { at: string; spellRewarded: number[] };
    /** The quest list's rows, by quest. */
    quests: Map<number, Row>;
    pages: Map<Kind, Map<number, PageRecord>>;
    entities: Map<EntityKind, Map<number, Attributes>>;
};

// Tabs ------------------------------------------------------------------------------------

// What each tab lists, whatever the page's kind ("see-also": things of the page's own kind).
// A tab missing here is left out of the dataset and reported: add it once seen.
const SAME = "same";
const TAB_ROWS: Record<string, EntityKind | typeof SAME> = {
    "dropped-by": "npc",
    "pick-pocketed-from": "npc",
    "skinned-from": "npc",
    "sold-by": "npc",
    "taught-by-npc": "npc",
    "reagent-for": "spell",
    "created-by-spell": "spell",
    "teaches-recipe": "spell",
    "teaches-ability": "spell",
    "teaches-other": "spell",
    contains: "item",
    "contained-in-item": "item",
    disenchanting: "item",
    "disenchanted-from": "item",
    "taught-by-item": "item",
    "currency-for": "item",
    "can-be-placed-in": "item",
    sells: "item",
    drops: "item",
    pickpocketing: "item",
    "summoned-by": "item",
    "fished-in": "zone",
    "contained-in-object": "object",
    "mined-from-object": "object",
    "gathered-from-object": "object",
    "objective-of": "quest",
    "reward-from-q": "quest",
    starts: "quest",
    ends: "quest",
    "criteria-of": "achievement",
    "drop-currency": "currency",
    "see-also": SAME,
};
// Tabs without game data we'd use: players' outfits (their content, not the game's), an
// NPC's sound files and worn items, items looking alike.
const LEFT_OUT_TABS = new Set(["outfits", "sounds", "outfit", "same-model-as", "transmog-with"]);

// Fields ----------------------------------------------------------------------------------

// What a row says of the page's thing and the row's together: kept in the page's tab. Every
// other field is the row's thing's own (the same on every page listing it, measured), kept
// once in entities/.
const RELATION_FIELDS = new Set([
    "count",
    "outof",
    "pctstack",
    "modes",
    "personal_loot",
    "percentOverride",
    "specificDrop",
    "unconfirmedDrop",
    "context",
    "stack",
    "stock",
    "avail",
    "cost",
    "price",
    "standing",
    "playerConditions",
    "trainingcost",
    // The row comes from Classic Era's data, not seen on Forever.
    "classicEra",
]);
// On a vendor's items, `react` is the vendor's reaction.
const ITEM_RELATION_FIELDS = new Set(["react"]);
// Left out: Wowhead's bookkeeping (page views, alternate names always empty, what its model
// viewer needs) and what the client's item tables hold.
const DROPPED_FIELDS = new Set([
    "popularity",
    "displayNames",
    "names",
    "appearances",
    "modelviewer",
    "slotbak",
    "flags2",
    "flags5",
    "bonustrees",
    "0",
]);
// A relation field left out at the value it has on every row that says nothing by it.
const DEFAULTS: Record<string, unknown> = { personal_loot: 0, context: -1, unconfirmedDrop: false };

const isObject = (value: unknown): value is Record<string, unknown> =>
    typeof value === "object" && value !== null && !Array.isArray(value);

const isEmpty = (value: unknown) =>
    value === null ||
    value === undefined ||
    value === "" ||
    (Array.isArray(value) && value.length === 0) ||
    (isObject(value) && Object.keys(value).length === 0);

/** A row's `modes` that only repeats its count: `{ "0": { count, outof }, mode: [0] }`. */
function repeatsRow(modes: unknown, row: Row): boolean {
    if (!isObject(modes) || Object.keys(modes).length !== 2) {
        return false;
    }
    const only = modes["0"];
    const list = modes.mode;
    return (
        isObject(only) &&
        Object.keys(only).length === 2 &&
        only.count === row.count &&
        only.outof === row.outof &&
        Array.isArray(list) &&
        list.length === 1 &&
        list[0] === 0
    );
}

/** A tab's row in two: what stays in the tab, and what is the row's thing's own. */
function split(kind: EntityKind, row: Row): { relation: Row; attributes: Attributes } {
    const relation: Row = { id: row.id };
    const attributes: Attributes = {};
    for (const [key, value] of Object.entries(row)) {
        if (key === "id" || DROPPED_FIELDS.has(key) || isEmpty(value)) {
            continue;
        }
        if (key === "displayName" && value === row.name) {
            continue;
        }
        if (!RELATION_FIELDS.has(key) && !(kind === "item" && ITEM_RELATION_FIELDS.has(key))) {
            attributes[key] = value;
        } else if (key === "classicEra") {
            // Written 1 or true.
            if (value) {
                relation[key] = true;
            }
        } else if (!(key in DEFAULTS && value === DEFAULTS[key]) && !(key === "modes" && repeatsRow(value, row))) {
            relation[key] = value;
        }
    }
    return { relation, attributes };
}

/** A row of the quest list as kept: every field but the dropped and the empty ones. */
function listRow(row: Row): Row {
    const kept: Row = { id: row.id };
    for (const [key, value] of Object.entries(row)) {
        if (!DROPPED_FIELDS.has(key) && !isEmpty(value)) {
            kept[key] = value;
        }
    }
    return kept;
}

// Merging ---------------------------------------------------------------------------------

function tableOf<K, V>(tables: Map<K, Map<number, V>>, kind: K): Map<number, V> {
    let table = tables.get(kind);
    if (!table) {
        table = new Map();
        tables.set(kind, table);
    }
    return table;
}

/** When something was read, to the second. */
const readAt = (fetchedAt: string) => fetchedAt.replace(/\.\d+Z$/, "Z");

/** Whether what was read at `at` replaces what the dataset has from `known`. */
const replaces = (at: string, known: string | undefined, again: boolean) =>
    known === undefined || (again ? at >= known : at > known);

/** A page's name, from its title ("Ada Gelhardt - NPC - WoW Forever"). */
const nameOf = (title: string) => title.replace(/ - [^-]+ - WoW Forever$/, "");

/**
 * Puts a page read into the dataset, in place of an older read of it (of one as old too,
 * with `again`: to apply new rules to pages already there). Returns whether it did; tabs it
 * doesn't know are added to `unknown` ("item some-tab").
 */
export function mergePage(dataset: Dataset, page: WowheadPage, again = false, unknown?: Set<string>): boolean {
    const at = readAt(page.fetchedAt);
    const pages = tableOf(dataset.pages, page.kind);
    if (!replaces(at, pages.get(page.id)?.at, again)) {
        return false;
    }
    const record: PageRecord = { at, found: page.found, tabs: {} };
    if (page.found) {
        record.name = nameOf(page.title);
        record.displayID = page.displayID;
        record.rewards = page.rewards;
        for (const [tab, rows] of Object.entries(page.tabs)) {
            if (LEFT_OUT_TABS.has(tab)) {
                continue;
            }
            const listed = TAB_ROWS[tab];
            if (!listed) {
                unknown?.add(`${page.kind} ${tab}`);
                continue;
            }
            const kind = listed === SAME ? page.kind : listed;
            const entities = tableOf(dataset.entities, kind);
            record.tabs[tab] = rows
                .filter((row) => Number.isInteger(row.id))
                .map((row) => {
                    const { relation, attributes } = split(kind, row);
                    entities.set(row.id, { ...entities.get(row.id), ...attributes });
                    return relation;
                });
        }
    }
    pages.set(page.id, record);
    return true;
}

/** Puts the quest list read into the dataset, in place of an older one. Returns whether it did. */
export function mergeQuestList(dataset: Dataset, list: QuestList, again = false): boolean {
    const at = readAt(list.fetchedAt);
    if (!replaces(at, dataset.questList?.at, again)) {
        return false;
    }
    dataset.questList = { at, spellRewarded: [...list.spellRewarded].sort((a, b) => a - b) };
    dataset.quests = new Map(
        list.quests
            .filter((row) => Number.isInteger(row.id))
            .sort((a, b) => a.id - b.id)
            .map((row) => [row.id, listRow(row)]),
    );
    return true;
}

/** Puts the list of fished items read into the dataset, in place of an older one. Returns whether it did. */
export function mergeFished(dataset: Dataset, items: number[], fetchedAt: string, again = false): boolean {
    const at = readAt(fetchedAt);
    if (!replaces(at, dataset.fished?.at, again)) {
        return false;
    }
    dataset.fished = { at, items: [...items].sort((a, b) => a - b) };
    return true;
}

// Files -----------------------------------------------------------------------------------

/** `value` with every object's keys in order ("id" first), arrays as they are. */
function ordered(value: unknown): unknown {
    if (Array.isArray(value)) {
        return value.map(ordered);
    }
    if (!isObject(value)) {
        return value;
    }
    const keys = Object.keys(value).sort((a, b) => (a === "id" ? -1 : b === "id" ? 1 : a < b ? -1 : a > b ? 1 : 0));
    return Object.fromEntries(keys.filter((key) => value[key] !== undefined).map((key) => [key, ordered(value[key])]));
}

/** Writes a file's entries, one a line; returns whether the file changed. */
function write(file: string, entries: [string | number, unknown][]): boolean {
    const lines = entries.map(([key, value]) => `${JSON.stringify(String(key))}:${JSON.stringify(ordered(value))}`);
    const text = `{\n${lines.join(",\n")}\n}\n`;
    if (existsSync(file) && readFileSync(file, "utf8") === text) {
        return false;
    }
    mkdirSync(path.dirname(file), { recursive: true });
    writeFileSync(file, text);
    return true;
}

const read = (file: string): [string, unknown][] =>
    existsSync(file) ? Object.entries(JSON.parse(readFileSync(file, "utf8")) as Record<string, unknown>) : [];

const byID = <V>(table: Map<number, V>) => [...table].sort((a, b) => a[0] - b[0]);

/** A row as written (its bare ID when it holds nothing else), and back. */
const packed = (row: Row): unknown => (Object.keys(row).length === 1 ? row.id : row);
const unpacked = (row: unknown): Row => (typeof row === "number" ? { id: row } : (row as Row));

const ENTITY_KINDS: EntityKind[] = ["npc", "item", "object", "quest", "spell", "zone", "currency", "achievement"];

/** The dataset as committed (empty tables where nothing was ever read). */
export function loadDataset(): Dataset {
    const lists = Object.fromEntries(read(path.join(DATA, "lists.json"))) as {
        fished?: Dataset["fished"];
        quests?: Dataset["questList"];
    };
    const dataset: Dataset = {
        fished: lists.fished,
        questList: lists.quests,
        quests: new Map(),
        pages: new Map(),
        entities: new Map(),
    };
    for (const [id, row] of read(path.join(DATA, "quests.json"))) {
        dataset.quests.set(Number(id), { ...(row as Attributes), id: Number(id) });
    }
    for (const kind of KINDS) {
        for (const [id, value] of read(path.join(DATA, "pages", `${kind}.json`))) {
            const stored = value as Omit<PageRecord, "found" | "tabs"> & { found?: false; tabs?: Record<string, unknown[]> };
            const tabs = Object.entries(stored.tabs ?? {}).map(([tab, rows]) => [tab, rows.map(unpacked)]);
            tableOf(dataset.pages, kind).set(Number(id), {
                ...stored,
                found: stored.found ?? true,
                tabs: Object.fromEntries(tabs),
            });
        }
    }
    for (const kind of ENTITY_KINDS) {
        for (const [id, attributes] of read(path.join(DATA, "entities", `${kind}.json`))) {
            tableOf(dataset.entities, kind).set(Number(id), attributes as Attributes);
        }
    }
    return dataset;
}

/** Writes the dataset; returns the files that changed (relative to the dataset's folder). */
export function saveDataset(dataset: Dataset): string[] {
    const lists = Object.entries({ fished: dataset.fished, quests: dataset.questList }).filter(([, list]) => list);
    const files: [string, [string | number, unknown][]][] = [
        ["lists.json", lists],
        ["quests.json", byID(dataset.quests).map(([id, row]) => [id, { ...row, id: undefined }])],
    ];
    for (const [kind, pages] of dataset.pages) {
        const entries = byID(pages).map(([id, page]): [number, unknown] => {
            const tabs = Object.entries(page.tabs).map(([tab, rows]) => [tab, rows.map(packed)]);
            return [
                id,
                {
                    ...page,
                    found: page.found ? undefined : false,
                    tabs: tabs.length > 0 ? Object.fromEntries(tabs) : undefined,
                },
            ];
        });
        files.push([`pages/${kind}.json`, entries]);
    }
    for (const [kind, entities] of dataset.entities) {
        files.push([`entities/${kind}.json`, byID(entities)]);
    }
    const changed: string[] = [];
    for (const [file, entries] of files) {
        if (entries.length > 0 && write(path.join(DATA, file), entries)) {
            changed.push(file);
        }
    }
    return changed;
}

// Reading ---------------------------------------------------------------------------------

/** The pages of a kind that Wowhead has, by ID. */
export function foundPages(dataset: Dataset, kind: Kind): Map<number, PageRecord> {
    return new Map([...(dataset.pages.get(kind) ?? [])].filter(([, page]) => page.found));
}

/** The items a quest list row rewards: those given and those to choose from, each once, by ID. */
export function rewardItems(row: Row): number[] {
    const pairs = [row.itemrewards, row.itemchoices].flatMap((list) => (Array.isArray(list) ? list : []));
    const items = pairs.map((pair) => Number(Array.isArray(pair) ? pair[0] : 0)).filter((item) => item > 0);
    return [...new Set(items)].sort((a, b) => a - b);
}

/** A loot tab's chance (0 to 1) for one of its rows: count out of outof, when both are there. */
export function chance(row: Row): number | undefined {
    const count = Number(row.count);
    const outof = Number(row.outof);
    return count > 0 && outof > 0 ? count / outof : undefined;
}

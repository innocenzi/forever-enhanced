// Wowhead's pages as tools/wowhead.ts caches them, for the generators to read without
// Playwright: tools/.cache/wowhead/<kind>/<id>.json, one WowheadPage each, and its list of
// every quest (tools/.cache/wowhead/quests.json, a QuestList).

import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";

export const CACHE = path.join(import.meta.dir, "..", ".cache", "wowhead");

export type Kind = "item" | "npc" | "object" | "quest" | "zone";
export type Row = Record<string, unknown> & { id: number };
/** A page read: its tabs' rows by tab ID ("fished-in", "dropped-by", ...). */
export type WowheadPage = {
    kind: Kind;
    id: number;
    url: string;
    fetchedAt: string;
    /** False for a page Wowhead doesn't have (the entity is unknown to it). */
    found: boolean;
    title: string;
    tabs: Record<string, Row[]>;
    /** An NPC's model (its CreatureDisplayInfo ID: its "View in 3D" button's), when it has one. */
    displayID?: number;
    /** A quest's rewards as its page shows them ("You will learn", "You will receive"...). */
    rewards?: QuestRewards;
};

/** What a quest page's Rewards section links to: spells (learned, or cast on the player) and items. */
export type QuestRewards = { spells: number[]; items: number[] };

/**
 * Wowhead's quest list (`bun run wowhead quests`): a row per quest (`itemrewards` and
 * `itemchoices`, [item, count] pairs; money, xp, reprewards...), and the quests its
 * "Spell rewarded" filter lists, whose pages hold the spell.
 */
export type QuestList = { fetchedAt: string; quests: Row[]; spellRewarded: number[] };

export const QUEST_LIST = path.join(CACHE, "quests.json");

export const pageFile = (kind: Kind, id: number) => path.join(CACHE, kind, `${id}.json`);

/** A cached page, or undefined when it was never read. */
export function readPage(kind: Kind, id: number): WowheadPage | undefined {
    const file = pageFile(kind, id);
    return existsSync(file) ? (JSON.parse(readFileSync(file, "utf8")) as WowheadPage) : undefined;
}

/** Every cached page of a kind that Wowhead has (found), by ID. */
export function cachedPages(kind: Kind): Map<number, WowheadPage> {
    const pages = new Map<number, WowheadPage>();
    const dir = path.join(CACHE, kind);
    for (const name of existsSync(dir) ? readdirSync(dir) : []) {
        const id = Number(name.replace(/\.json$/, ""));
        const page = Number.isInteger(id) ? readPage(kind, id) : undefined;
        if (page?.found) {
            pages.set(id, page);
        }
    }
    return pages;
}

/** The cached quest list, or undefined when it was never read. */
export function questList(): QuestList | undefined {
    return existsSync(QUEST_LIST) ? (JSON.parse(readFileSync(QUEST_LIST, "utf8")) as QuestList) : undefined;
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

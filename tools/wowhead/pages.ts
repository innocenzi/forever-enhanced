// Wowhead's pages as tools/wowhead.ts caches them when it reads them:
// tools/.cache/wowhead/<kind>/<id>.json, one WowheadPage each, its list of every quest
// (quests.json, a QuestList) and of the fished items (fished.json). Only the scraper reads
// them, to fill the committed dataset (tools/wowhead/dataset.ts), which the generators read.

import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";

export const CACHE = path.join(import.meta.dir, "..", ".cache", "wowhead");

export type Kind = "item" | "npc" | "object" | "quest" | "zone";
export const KINDS: Kind[] = ["item", "npc", "object", "quest", "zone"];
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
 * `itemchoices`, [item, count] pairs; type, money, xp, reprewards...). A list read before the
 * quest pages were retired also holds `spellRewarded`, the quests its "Spell rewarded" filter
 * listed: left out of the dataset.
 */
export type QuestList = { fetchedAt: string; quests: Row[] };

export const QUEST_LIST = path.join(CACHE, "quests.json");

export const pageFile = (kind: Kind, id: number) => path.join(CACHE, kind, `${id}.json`);

/** A cached page, or undefined when it was never read. */
export function readPage(kind: Kind, id: number): WowheadPage | undefined {
    const file = pageFile(kind, id);
    return existsSync(file) ? (JSON.parse(readFileSync(file, "utf8")) as WowheadPage) : undefined;
}

/** Every cached page, of every kind, those Wowhead doesn't have included. */
export function cachedPages(): WowheadPage[] {
    const pages: WowheadPage[] = [];
    for (const kind of KINDS) {
        const dir = path.join(CACHE, kind);
        for (const name of existsSync(dir) ? readdirSync(dir) : []) {
            const id = Number(name.replace(/\.json$/, ""));
            const page = Number.isInteger(id) ? readPage(kind, id) : undefined;
            if (page) {
                pages.push(page);
            }
        }
    }
    return pages;
}

/** The cached quest list, or undefined when it was never read. */
export function questList(): QuestList | undefined {
    return existsSync(QUEST_LIST) ? (JSON.parse(readFileSync(QUEST_LIST, "utf8")) as QuestList) : undefined;
}

export const FISHED_LIST = path.join(CACHE, "fished.json");

/** The cached list of fished items and when it was read (the file's date), or undefined when it never was. */
export function fishedList(): { items: number[]; fetchedAt: string } | undefined {
    if (!existsSync(FISHED_LIST)) {
        return undefined;
    }
    const items = JSON.parse(readFileSync(FISHED_LIST, "utf8")) as number[];
    return { items, fetchedAt: statSync(FISHED_LIST).mtime.toISOString() };
}

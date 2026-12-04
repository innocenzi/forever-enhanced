// Reads Wowhead's WoW Forever pages into the committed dataset the generators read
// (tools/data/wowhead, tools/wowhead/dataset.ts: the encyclopedia's fishing zones, NPC
// faces and quest rewards), with Wowhead's permission: one page at a time, slowly, each
// visited as a reader would.
//
// A page's tabs ("Fished in", "Dropped by", "Contained in"...) are Listviews whose rows the
// page writes as JSON (`new Listview({ id: 'fished-in', ..., data: [...] })`): each row an
// entity (a zone's AreaID, an NPC, an object, an item) with, on loot tabs, `count` (how
// many times it gave the item) out of `outof` (how many times it was looted, or fished
// there). We keep each tab's rows, without the page's own bookkeeping (envChange,
// itemSeasonPhaseData).
//
// Plain requests get Cloudflare's 403: pages are visited by a real browser (Playwright,
// through Chrome or Edge when installed, else Playwright's Chromium), passing Cloudflare's
// check (an automatic one; one asking a person is the user's to pass in the window, the
// scraper never answers one), its profile kept in the cache so the check and the browser's
// cache last across runs. The browser loads nothing but Wowhead's own hosts (others don't
// resolve) and no images or fonts, its cache on: a page's scripts and styles come from it
// after the first visit. Measured: fetching each page's HTML from a script instead (one
// request a page) got refused (405) within two dozen pages whatever the pace; full visits
// weren't.
//
//   bun run wowhead item 288206 6291        those items' pages
//   bun run wowhead fished                  every item Wowhead says is fished ("Obtained
//                                           through fishing"), then their pages
//   bun run wowhead faces                   the pages of the encyclopedia's NPCs without a
//                                           face (encyclopedia/npcs.lua: no displayID; most
//                                           are Forever's own, unknown to CMaNGOS), dungeon
//                                           and raid bosses first, then quest givers and
//                                           enders: an NPC page keeps its model (displayID)
//   bun run wowhead quests                  the list of every quest (its quest list filtered
//                                           by ID, a range a page: each row holds the
//                                           quest's item rewards), the quests its "Spell
//                                           rewarded" filter lists, then the pages of those
//                                           and of the quests the encyclopedia has a reward
//                                           spell for (encyclopedia/quests.lua): a quest
//                                           page keeps what its Rewards section links to
//   bun run wowhead distill                 no page read: puts what the cache holds into
//                                           the dataset (with --refresh, every cached page
//                                           again: after changing what the dataset keeps)
//   options: --refresh (read again the pages already read), --delay <seconds> between
//            pages (default 5, at least 2), each wait random within a quarter of it either
//            way, --limit <count> pages at most, --headless (Cloudflare usually refuses it)
//
// A refusal (403, 405, 429, any status but 200 or 404) stops the run at once.
//
// A page read lands whole in the cache, tools/.cache/wowhead/<kind>/<id>.json (WowheadPage;
// the quest list: quests.json, a QuestList; tools/wowhead/pages.ts), gitignored: what a run
// read, and what an earlier one left there (stopped before it could), is then put into the
// dataset, which is what to commit. A page the dataset has is not read again, cached or not:
// a clone without the cache reads only what is new.

import { mkdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { type BrowserContext, chromium, type Page, type Response } from "playwright";
import { type Dataset, loadDataset, mergeFished, mergePage, mergeQuestList, saveDataset } from "./wowhead/dataset";
import {
    CACHE,
    cachedPages,
    FISHED_LIST,
    fishedList,
    type Kind,
    pageFile,
    QUEST_LIST,
    type QuestList,
    questList,
    type QuestRewards,
    type Row,
    type WowheadPage,
} from "./wowhead/pages";

const SITE = "https://www.wowhead.com";
const BRANCH = "forever";
const PROFILE = path.join(CACHE, "profile");
// The hosts the browser reaches: Wowhead's (the page, its scripts and styles) and the checks
// of Cloudflare and of Wowhead's AWS WAF ("Let's confirm you are human"). No other name
// resolves (ads, analytics, embeds): without Playwright's request routing, which would turn
// the browser's cache off.
const ALLOWED_HOSTS = ["wowhead.com", "*.wowhead.com", "*.zamimg.com", "challenges.cloudflare.com", "*.awswaf.com"];
// Left unloaded too (blocked through the DevTools protocol, the cache kept): images, fonts, media.
const BLOCKED_URLS = ["*.png*", "*.jpg*", "*.jpeg*", "*.gif*", "*.webp*", "*.svg*", "*.woff*", "*.ttf*", "*.mp4*", "*.webm*"];
// Tabs that hold no game data, or none we use (every item sharing a cooldown: 153 for a fish).
const SKIPPED_TABS = new Set(["comments", "screenshots", "videos", "videos-english", "guides", "shared-cooldown"]);
// Fields of the page's own (rendering, change tracking, seasons).
const SKIPPED_FIELDS = new Set(["envChange", "itemSeasonPhaseData"]);
// The item list filter "Obtained through fishing: Yes".
const FISHED_FILTER = "69;1;0";
// The quest list filters: "Spell rewarded: Yes", and "ID >= from" with "ID < to".
const SPELL_REWARDED_FILTER = "4;1;0";
const questRangeFilter = (from: number, to: number) => `30:30;2:5;${from}:${to}`;
// How many rows Wowhead lists on one page at most: a list that long is cut short.
const LIST_CAP = 1000;
// How many of the encyclopedia's quests one ID range spans: well under LIST_CAP, Wowhead
// listing some the encyclopedia leaves out.
const QUESTS_PER_RANGE = 500;
// Above every quest ID.
const QUEST_ID_END = 1 << 20;
// How long the user has to pass a check shown in the window.
const CHECK_TIMEOUT = 5 * 60_000;
// How far each wait between pages may land from --delay, either way, as a share of it.
const JITTER = 0.25;
// The titles of the checks shown in place of a page (Cloudflare's, the WAF's).
const CHECK_TITLE = /just a moment|attention required|human verification|confirm you are human/i;

// Browser --------------------------------------------------------------------------------

async function openBrowser(headless: boolean): Promise<BrowserContext> {
    await mkdir(PROFILE, { recursive: true });
    let lastError: unknown;
    for (const channel of ["chrome", "msedge", undefined]) {
        try {
            const context = await chromium.launchPersistentContext(PROFILE, {
                channel,
                headless,
                viewport: { width: 1280, height: 900 },
                args: [`--host-resolver-rules=MAP * ~NOTFOUND, ${ALLOWED_HOSTS.map((host) => `EXCLUDE ${host}`).join(", ")}`],
            });
            console.log(`browser: ${channel ?? "Playwright's Chromium"}`);
            return context;
        } catch (error) {
            lastError = error;
        }
    }
    throw new Error(`no browser to read Wowhead with (install one: bunx playwright install chromium)`, {
        cause: lastError,
    });
}

// The page itself is showing, not a check (evaluated in the page, where `document` is).
const SHOWING = `document.title !== '' && !${CHECK_TITLE}.test(document.title)`;
// How long an automatic check (Cloudflare's 202 page, the browser passing it on its own) may take.
const AUTOMATIC_CHECK_TIMEOUT = 30_000;

/**
 * Opens `url` and returns the page's HTTP status. An automatic check (Cloudflare's: a 202
 * page the browser passes by itself, then loads the page) is waited through; a check it
 * doesn't pass is left in the window for the user.
 */
async function open(page: Page, url: string): Promise<number> {
    let status = 0;
    const onResponse = (response: Response) => {
        if (response.request().isNavigationRequest() && response.frame() === page.mainFrame()) {
            status = response.status();
        }
    };
    page.on("response", onResponse);
    try {
        await page.goto(url, { waitUntil: "domcontentloaded", timeout: 60_000 });
        if (!(await page.evaluate(SHOWING))) {
            const shown = await page.title();
            try {
                await page.waitForFunction(SHOWING, undefined, { timeout: AUTOMATIC_CHECK_TIMEOUT, polling: 500 });
                console.log(`  a check ("${shown}", status ${status}) cleared by itself`);
            } catch {
                console.log(`  a check asks for a person ("${shown}"): pass it in the browser window, the scraper waits.`);
                await page.waitForFunction(SHOWING, undefined, { timeout: CHECK_TIMEOUT, polling: 1000 });
            }
            await page.waitForLoadState("domcontentloaded");
        }
        return status;
    } finally {
        page.off("response", onResponse);
    }
}

// Parsing --------------------------------------------------------------------------------

/** The index of the bracket closing the JSON array or object that opens at `start`, or -1. */
function jsonEnd(text: string, start: number): number {
    let depth = 0;
    let inString = false;
    for (let i = start; i < text.length; i++) {
        const char = text[i];
        if (inString) {
            if (char === "\\") {
                i++;
            } else if (char === '"') {
                inString = false;
            }
        } else if (char === '"') {
            inString = true;
        } else if (char === "[" || char === "{") {
            depth++;
        } else if (char === "]" || char === "}") {
            depth--;
            if (depth === 0) {
                return i;
            }
        }
    }
    return -1;
}

/**
 * A page's tabs from its HTML: each Listview's `id` and inline `data` (tabs whose data is a
 * variable, comments and media, are left out, as are SKIPPED_TABS).
 */
function parseTabs(html: string): Record<string, Row[]> {
    const tabs: Record<string, Row[]> = {};
    const marker = "new Listview(";
    for (let at = html.indexOf(marker); at >= 0; at = html.indexOf(marker, at + marker.length)) {
        const next = html.indexOf(marker, at + marker.length);
        const block = html.slice(at, next < 0 ? undefined : next);
        const data = /\bdata:\s*\[/.exec(block);
        const id = /\bid:\s*'([^']+)'/.exec(data ? block.slice(0, data.index) : block)?.[1];
        if (!id || !data || SKIPPED_TABS.has(id)) {
            continue;
        }
        const start = data.index + data[0].length - 1;
        const end = jsonEnd(block, start);
        if (end < 0) {
            throw new Error(`tab ${id}: unterminated data`);
        }
        // Some tabs' data is a script's object literal, not JSON (an NPC page's, measured):
        // left out, the page's other tabs and model kept.
        let rows: Row[];
        try {
            rows = JSON.parse(block.slice(start, end + 1)) as Row[];
        } catch {
            console.log(`  tab ${id}: not JSON, left out`);
            continue;
        }
        tabs[id] = rows.map((row) => {
            const kept: Row = { id: row.id };
            for (const [key, value] of Object.entries(row)) {
                if (!SKIPPED_FIELDS.has(key)) {
                    kept[key] = value;
                }
            }
            return kept;
        });
    }
    return tabs;
}

/**
 * An NPC page's model: the display ID its "View in 3D" button opens
 * (`data-mv-type="1" data-mv-type-id="<npc>" data-mv-display-id="<display>"`), or undefined
 * for an NPC without one.
 */
function parseDisplayID(html: string, id: number): number | undefined {
    const match = new RegExp(`data-mv-type="1" data-mv-type-id="${id}" data-mv-display-id="(\\d+)"`).exec(html);
    const displayID = Number(match?.[1]);
    return displayID > 0 ? displayID : undefined;
}

/**
 * A quest page's rewards: the spells and items its Rewards section lists (each an icon
 * table under "You will learn", "You will receive"...; a spell cast on the player reads
 * "You will learn" too). The section ends at the next heading (Gains: experience, reputation).
 */
function parseRewards(html: string): QuestRewards {
    const spells = new Set<number>();
    const items = new Set<number>();
    const heading = /<h2[^>]*>Rewards<\/h2>/.exec(html);
    if (heading) {
        const start = heading.index + heading[0].length;
        const next = html.indexOf("<h2", start);
        const section = html.slice(start, next < 0 ? undefined : next);
        for (const [table] of section.matchAll(/<table class="icontab[^"]*">[\s\S]*?<\/table>/g)) {
            for (const [, kind, id] of table.matchAll(/href="[^"]*\/(spell|item)=(\d+)/g)) {
                (kind === "spell" ? spells : items).add(Number(id));
            }
        }
    }
    const byID = (a: number, b: number) => a - b;
    return { spells: [...spells].sort(byID), items: [...items].sort(byID) };
}

const titleOf = (html: string) =>
    (/<title>([^<]*)<\/title>/.exec(html)?.[1] ?? "").replace(/&amp;/g, "&").replace(/&#0?39;/g, "'").trim();

/** The page's tabs as its scripts built them (g_listviews), for a page opened in full. */
async function readTabs(page: Page): Promise<Record<string, Row[]>> {
    await page.waitForLoadState("load", { timeout: 60_000 });
    return page.evaluate(
        ({ skippedTabs, skippedFields }) => {
            const listviews = (globalThis as unknown as { g_listviews?: Record<string, { data?: object[] }> }).g_listviews;
            const tabs: Record<string, object[]> = {};
            for (const [id, listview] of Object.entries(listviews ?? {})) {
                if (skippedTabs.includes(id) || !Array.isArray(listview.data)) {
                    continue;
                }
                tabs[id] = listview.data.map((row) => {
                    const kept: Record<string, unknown> = {};
                    for (const [key, value] of Object.entries(row)) {
                        if (!key.startsWith("__") && !skippedFields.includes(key) && typeof value !== "function") {
                            kept[key] = value;
                        }
                    }
                    return kept;
                });
            }
            return tabs;
        },
        { skippedTabs: [...SKIPPED_TABS], skippedFields: [...SKIPPED_FIELDS] },
    ) as Promise<Record<string, Row[]>>;
}

// Dataset --------------------------------------------------------------------------------

/** The dataset being filled: how many reads went into it, and the tabs it left out for not knowing them. */
type Kept = { dataset: Dataset; merged: number; unknown: Set<string> };

/**
 * Puts into the dataset what the cache holds that it lacks or has an older read of (every
 * cached page, with `again`), oldest first: the latest read of a thing wins.
 */
function mergeCache(kept: Kept, again: boolean): void {
    const pages = cachedPages().sort((a, b) => (a.fetchedAt < b.fetchedAt ? -1 : a.fetchedAt > b.fetchedAt ? 1 : 0));
    for (const page of pages) {
        if (mergePage(kept.dataset, page, again, kept.unknown)) {
            kept.merged++;
        }
    }
    const quests = questList();
    if (quests && mergeQuestList(kept.dataset, quests, again)) {
        kept.merged++;
    }
    const fished = fishedList();
    if (fished && mergeFished(kept.dataset, fished.items, fished.fetchedAt, again)) {
        kept.merged++;
    }
}

/** Writes the dataset and says what changed. */
function save(kept: Kept): void {
    const changed = saveDataset(kept.dataset);
    console.log(
        changed.length > 0
            ? `dataset: ${kept.merged} pages and lists put into tools/data/wowhead (${changed.join(", ")} changed): commit it`
            : "dataset: nothing new",
    );
    if (kept.unknown.size > 0) {
        const tabs = [...kept.unknown].sort().join(", ");
        console.warn(`tabs left out of the dataset, missing from TAB_ROWS in tools/wowhead/dataset.ts: ${tabs}`);
    }
}

// Reading --------------------------------------------------------------------------------

type Options = { refresh: boolean; delay: number; limit: number; headless: boolean };

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

// The wait between two pages: random, within a quarter of --delay either way (3.75 to
// 6.25 s by default), so no fixed beat.
const pause = (options: Options) => sleep(options.delay * (1 - JITTER + Math.random() * JITTER * 2) * 1000);

const isCheck = (html: string) => CHECK_TITLE.test(titleOf(html));

/** Reads the pages of `ids` the dataset lacks (all with --refresh), one at a time. */
async function readPages(page: Page, kind: Kind, ids: number[], options: Options, kept: Kept): Promise<void> {
    const todo = options.refresh ? ids : ids.filter((id) => !kept.dataset.pages.get(kind)?.has(id));
    const pages = todo.slice(0, options.limit);
    console.log(`${kind}: ${pages.length} to read (${ids.length - todo.length} read already)`);
    if (pages.length === 0) {
        return;
    }
    await mkdir(path.join(CACHE, kind), { recursive: true });
    const started = Date.now();
    for (const [index, id] of pages.entries()) {
        if (index > 0) {
            await pause(options);
        }
        const url = `${SITE}/${BRANCH}/${kind}=${id}`;
        let status = await open(page, url);
        // The page as written (its scripts' text included), its rows parsed from it.
        const html = await page.content();
        const line = `  [${index + 1}/${pages.length}] ${kind} ${id}`;
        // A check passed without a new navigation leaves its own status (405) behind the
        // page it then shows: judged by what shows, Wowhead's page in place of a check.
        const isPage = !isCheck(html) && / - WoW Forever\s*$/.test(titleOf(html));
        if (status !== 200 && status !== 404 && isPage) {
            console.log(`${line}: status ${status}, but the page showed`);
            status = 200;
        }
        if ((status !== 200 && status !== 404) || isCheck(html)) {
            // Wowhead refused (a rate limit's 405 or 429, a 403, an error): the run stops at
            // once, never pressing on. What was read is kept, the rest is read next run.
            const saved = path.join(CACHE, "refused.html");
            await writeFile(saved, html);
            throw new Error(
                `${line}: Wowhead answered ${status} ("${titleOf(html)}", page saved in ${saved}), stopping.` +
                    " Wait before running again, slower (--delay).",
            );
        }
        const title = titleOf(html);
        const found = status === 200 && !/not found/i.test(title);
        const result: WowheadPage = {
            kind,
            id,
            url,
            fetchedAt: new Date().toISOString(),
            found,
            title,
            tabs: found ? parseTabs(html) : {},
        };
        if (found && kind === "npc") {
            result.displayID = parseDisplayID(html, id);
        }
        if (found && kind === "quest") {
            result.rewards = parseRewards(html);
        }
        await writeFile(pageFile(kind, id), `${JSON.stringify(result)}\n`);
        if (mergePage(kept.dataset, result, true, kept.unknown)) {
            kept.merged++;
        }
        const summary = Object.entries(result.tabs).map(([tab, rows]) => `${tab} ${rows.length}`);
        if (kind === "npc") {
            summary.unshift(result.displayID ? `display ${result.displayID}` : "no display");
        }
        if (result.rewards) {
            const { spells, items } = result.rewards;
            summary.unshift(`spells ${spells.join(" ") || "none"}`, `items ${items.join(" ") || "none"}`);
        }
        console.log(`${line}: ${found ? summary.join(", ") || "no tabs" : `not found (${status})`}`);
        if ((index + 1) % 50 === 0 && index + 1 < pages.length) {
            const left = ((Date.now() - started) / (index + 1)) * (pages.length - index - 1);
            console.log(`  about ${Math.ceil(left / 60_000)} min left`);
        }
    }
}

/** The rows a filtered list shows (at most the 1,000 Wowhead lists on one page; none: no list). */
async function listRows(page: Page, list: "items" | "quests", filter: string): Promise<Row[]> {
    const url = `${SITE}/${BRANCH}/${list}?filter=${filter}`;
    const status = await open(page, url);
    if (status !== 200) {
        throw new Error(`${url}: ${status}`);
    }
    const tabs = await readTabs(page);
    return (tabs[list] ?? []).filter((row) => Number(row.id) > 0);
}

/** The items a filtered item list shows. */
async function listItems(page: Page, filter: string): Promise<number[]> {
    const ids = (await listRows(page, "items", filter)).map((row) => Number(row.id));
    if (ids.length >= LIST_CAP) {
        console.warn(`items?filter=${filter}: 1,000 items or more, the rest left out (narrow the filter)`);
    }
    return [...new Set(ids)].sort((a, b) => a - b);
}

// The encyclopedia's quests (its generated quests.lua, database.lua's QUESTS lines): their
// IDs, and those it has a reward spell for.
const QUESTS_FILE = path.join(import.meta.dir, "..", "encyclopedia", "quests.lua");
const QUEST_FIELDS = { rewardSpells: 17 };

async function encyclopediaQuests(): Promise<{ ids: number[]; teaching: number[] }> {
    const lua = await readFile(QUESTS_FILE, "utf8");
    const block = /Encyclopedia\.Data\.QUESTS = \[=+\[\n([\s\S]*?)\]=+\]/.exec(lua)?.[1];
    if (!block) {
        throw new Error(`${QUESTS_FILE}: no QUESTS block (bun run encyclopedia first)`);
    }
    const ids: number[] = [];
    const teaching: number[] = [];
    for (const line of block.split("\n")) {
        const fields = line.split("\t");
        const id = Number(fields[0]);
        if (id > 0) {
            ids.push(id);
            if (fields[QUEST_FIELDS.rewardSpells]) {
                teaching.push(id);
            }
        }
    }
    const byID = (a: number, b: number) => a - b;
    return { ids: ids.sort(byID), teaching: teaching.sort(byID) };
}

/**
 * Every quest Wowhead lists, by ID: its quest list filtered by ID, a range a page, each
 * range starting every QUESTS_PER_RANGE quests of the encyclopedia (`known`, ascending) so
 * none comes back cut short; one that does is read again in two halves.
 */
async function listQuests(page: Page, known: number[], options: Options): Promise<Row[]> {
    const starts = known.filter((_, index) => index > 0 && index % QUESTS_PER_RANGE === 0);
    const bounds = [0, ...starts, QUEST_ID_END];
    const ranges = bounds.slice(1).map((to, index): [number, number] => [bounds[index], to]);
    const quests = new Map<number, Row>();
    for (let read = 0; ranges.length > 0; read++) {
        const [from, to] = ranges.shift()!;
        if (read > 0) {
            await pause(options);
        }
        const rows = await listRows(page, "quests", questRangeFilter(from, to));
        if (rows.length >= LIST_CAP) {
            if (to - from < 2) {
                throw new Error(`quest ${from}: ${rows.length} rows`);
            }
            const middle = Math.floor((from + to) / 2);
            console.log(`  quests ${from} to ${to}: ${rows.length} or more, read in two halves`);
            ranges.unshift([from, middle], [middle, to]);
            continue;
        }
        console.log(`  quests ${from} to ${to}: ${rows.length} (${ranges.length} ranges left)`);
        for (const row of rows) {
            quests.set(Number(row.id), row);
        }
    }
    return [...quests.values()].sort((a, b) => Number(a.id) - Number(b.id));
}

/**
 * The quest list (how many quests it has, and those its "Spell rewarded" filter lists): the
 * dataset's, else (and with --refresh) read from Wowhead and kept.
 */
async function readQuestList(
    page: Page,
    known: number[],
    options: Options,
    kept: Kept,
): Promise<{ listed: number; spellRewarded: number[] }> {
    if (!options.refresh && kept.dataset.questList) {
        return { listed: kept.dataset.quests.size, spellRewarded: kept.dataset.questList.spellRewarded };
    }
    const quests = await listQuests(page, known, options);
    await pause(options);
    const rewarding = await listRows(page, "quests", SPELL_REWARDED_FILTER);
    if (rewarding.length >= LIST_CAP) {
        throw new Error("1,000 quests or more reward a spell: the list is cut short");
    }
    const spellRewarded = rewarding.map((row) => Number(row.id)).sort((a, b) => a - b);
    const list: QuestList = { fetchedAt: new Date().toISOString(), quests, spellRewarded };
    await writeFile(QUEST_LIST, `${JSON.stringify(list)}\n`);
    if (mergeQuestList(kept.dataset, list, true)) {
        kept.merged++;
    }
    await pause(options);
    return { listed: quests.length, spellRewarded };
}

// The encyclopedia's NPCs (its generated npcs.lua, database.lua's NPCS lines) without a
// display ID: dungeon and raid bosses first (modules/map/dungeons/data.lua's, whose faces
// the Dungeons tab shows), then those starting or ending quests, each part by ID.
const DUNGEONS_FILE = path.join(import.meta.dir, "..", "modules", "map", "dungeons", "data.lua");

async function bossNpcs(): Promise<Set<number>> {
    const lua = await readFile(DUNGEONS_FILE, "utf8").catch(() => "");
    const ids = [...lua.matchAll(/npcs = \{ ([\d, ]+) \}/g)].flatMap((match) => match[1].split(",").map(Number));
    return new Set(ids.filter((id) => id > 0));
}
const NPCS_FILE = path.join(import.meta.dir, "..", "encyclopedia", "npcs.lua");
const NPC_FIELDS = { questStarts: 8, questEnds: 9, displayID: 19 };

async function facelessNpcs(): Promise<number[]> {
    const lua = await readFile(NPCS_FILE, "utf8");
    const block = /Encyclopedia\.Data\.NPCS = \[=+\[\n([\s\S]*?)\]=+\]/.exec(lua)?.[1];
    if (!block) {
        throw new Error(`${NPCS_FILE}: no NPCS block (bun run encyclopedia first)`);
    }
    const isBoss = await bossNpcs();
    const bosses: number[] = [];
    const givers: number[] = [];
    const others: number[] = [];
    for (const line of block.split("\n")) {
        const fields = line.split("\t");
        const id = Number(fields[0]);
        if (!(id > 0) || fields[NPC_FIELDS.displayID]) {
            continue;
        }
        const giver = fields[NPC_FIELDS.questStarts] || fields[NPC_FIELDS.questEnds];
        (isBoss.has(id) ? bosses : giver ? givers : others).push(id);
    }
    const byID = (a: number, b: number) => a - b;
    console.log(
        `NPCs without a face: ${bosses.length} dungeon and raid bosses, ${givers.length} giving or ending quests, ${others.length} others`,
    );
    return [...bosses.sort(byID), ...givers.sort(byID), ...others.sort(byID)];
}

// Command line ---------------------------------------------------------------------------

function parseArgs(argv: string[]): { command: string; ids: number[]; options: Options } {
    const options: Options = { refresh: false, delay: 5, limit: Infinity, headless: false };
    const rest: string[] = [];
    for (let i = 0; i < argv.length; i++) {
        const arg = argv[i];
        if (arg === "--refresh") {
            options.refresh = true;
        } else if (arg === "--headless") {
            options.headless = true;
        } else if (arg === "--delay" || arg === "--limit") {
            const value = Number(argv[++i]);
            if (!(value >= 0)) {
                throw new Error(`${arg} takes a number`);
            }
            options[arg === "--delay" ? "delay" : "limit"] = value;
        } else {
            rest.push(arg);
        }
    }
    // Measured: at 1 s, Wowhead's rate limit answered 405 from the 13th page on.
    if (options.delay < 2) {
        throw new Error("--delay: at least 2 seconds between pages");
    }
    const [command = "", ...ids] = rest;
    return { command, ids: ids.map(Number).filter((id) => Number.isInteger(id) && id > 0), options };
}

async function main() {
    const { command, ids, options } = parseArgs(process.argv.slice(2));
    const listed = command === "fished" || command === "faces" || command === "quests" || command === "distill";
    const commands = ["item", "npc", "object", "quest", "fished", "faces", "quests", "distill"];
    if (!commands.includes(command) || (!listed && ids.length === 0)) {
        console.log(
            "usage: bun run wowhead <item|npc|object|quest> <id>... | fished | faces | quests | distill [--refresh] [--delay s] [--limit n] [--headless]",
        );
        process.exit(1);
    }
    const kept: Kept = { dataset: loadDataset(), merged: 0, unknown: new Set() };
    if (command === "distill") {
        mergeCache(kept, options.refresh);
        save(kept);
        return;
    }
    // What an earlier run read without keeping it (stopped before it could).
    mergeCache(kept, false);
    // Read before the browser opens: a missing npcs.lua or quests.lua stops the run there.
    const faceless = command === "faces" ? await facelessNpcs() : [];
    const known = command === "quests" ? await encyclopediaQuests() : { ids: [], teaching: [] };
    const context = await openBrowser(options.headless);
    try {
        const page = context.pages()[0] ?? (await context.newPage());
        // No images, fonts or media, blocked without turning the browser's cache off.
        const devTools = await context.newCDPSession(page);
        await devTools.send("Network.enable");
        await devTools.send("Network.setBlockedURLs", { urls: BLOCKED_URLS });
        if (command === "fished") {
            // The list read once, then kept (read again with --refresh).
            let fished = options.refresh ? undefined : kept.dataset.fished?.items;
            if (!fished) {
                fished = await listItems(page, FISHED_FILTER);
                await writeFile(FISHED_LIST, `${JSON.stringify(fished)}\n`);
                if (mergeFished(kept.dataset, fished, new Date().toISOString(), true)) {
                    kept.merged++;
                }
                await sleep(options.delay * 1000);
            }
            console.log(`fished items: ${fished.length}`);
            await readPages(page, "item", fished, options, kept);
        } else if (command === "faces") {
            await readPages(page, "npc", faceless, options, kept);
        } else if (command === "quests") {
            const list = await readQuestList(page, known.ids, options, kept);
            // The quests Wowhead says reward a spell, then those only the encyclopedia does
            // (CMaNGOS's Classic rewards: their pages say whether Forever kept them).
            const rewarded = new Set(list.spellRewarded);
            const others = known.teaching.filter((id) => !rewarded.has(id));
            console.log(
                `quests: ${list.listed} listed, ${rewarded.size} rewarding a spell,` +
                    ` ${others.length} more the encyclopedia has a reward spell for`,
            );
            await readPages(page, "quest", [...list.spellRewarded, ...others], options, kept);
        } else {
            await readPages(page, command as Kind, ids, options, kept);
        }
    } finally {
        await context.close();
        save(kept);
    }
}

if (import.meta.main) {
    await main();
}

// Which items each dungeon boss drops on Forever, as the Dungeon Journal addon lists them
// (curseforge.com/wow/addons/dungeonjournal, by ExehnTV: hand-kept and checked in game, All
// Rights Reserved). Only those facts are read (a boss's NPC ID or name, its items' IDs), from
// one pinned release: none of its code, text or art is used, kept or written anywhere. The
// release is downloaded once into tools/.cache/dungeonjournal/ (gitignored) and its two loot
// files are read out of the zip in memory, as data: nothing of it is run.
//
// Data/Dungeons.lua holds each dungeon's `bosses = { { name, npcID, loot = { { itemID, ... },
// ... } }, ... }` (entries marked `trash` or `recipeTab` aren't bosses: left out);
// Data/SharedLoot.lua the items several bosses share (`{ itemID, name, { [dungeon] = { boss
// names } } }`). Bump DUNGEONJOURNAL_FILE on purpose, then compare the generator's summary.

import path from "node:path";
import { inflateRawSync } from "node:zlib";
import { cached } from "./wago";

/** The release read: CurseForge's file ID (project 1707971), DungeonJournal3.0.1.zip. */
export const DUNGEONJOURNAL_FILE = 9975669;
export const DUNGEONJOURNAL_VERSION = "3.0.1";

const PROJECT = 1707971;
const CACHE = "tools/.cache/dungeonjournal";
const FILES = { dungeons: "Data/Dungeons.lua", shared: "Data/SharedLoot.lua" };

/** A boss's items: its NPC when the journal names it, else only its name, and its dungeon's. */
export type JournalBoss = { dungeon: string; name: string; npc?: number; items: number[] };

// Zip -----------------------------------------------------------------------------------

/** The files of a zip whose path ends with one of `suffixes`, as text, by suffix. */
function unzip(zip: Uint8Array, suffixes: string[]): Map<string, string> {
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
        const suffix = suffixes.find((wanted) => name.endsWith(`/${wanted}`));
        if (suffix) {
            const start = local + 30 + view.getUint16(local + 26, true) + view.getUint16(local + 28, true);
            const bytes = zip.subarray(start, start + size);
            if (method !== 0 && method !== 8) {
                throw new Error(`zip: ${name} is compressed with method ${method}`);
            }
            found.set(suffix, new TextDecoder().decode(method === 8 ? inflateRawSync(bytes) : bytes));
        }
        at += 46 + nameLength + view.getUint16(at + 30, true) + view.getUint16(at + 32, true);
    }
    for (const suffix of suffixes) {
        if (!found.has(suffix)) {
            throw new Error(`Dungeon Journal's zip has no ${suffix}`);
        }
    }
    return found;
}

// Lua table literals ----------------------------------------------------------------------
// Read, never run: strings, numbers, booleans and nested tables; any other expression (a
// variable, a call) is a Name, which only SharedLoot's dungeon keys need (its locals).

type Name = { name: string };
type Value = string | number | boolean | null | Name | Table;
type Table = { list: Value[]; fields: Map<string | number, Value>; named: [Name, Value][] };

const isTable = (value: Value | undefined): value is Table =>
    typeof value === "object" && value !== null && "list" in value;

class LuaReader {
    constructor(
        private readonly text: string,
        public at: number,
    ) {}

    private skip() {
        for (;;) {
            const c = this.text[this.at];
            if (c === " " || c === "\t" || c === "\n" || c === "\r") {
                this.at++;
            } else if (this.text.startsWith("--", this.at)) {
                const end = this.text.indexOf("\n", this.at);
                this.at = end < 0 ? this.text.length : end;
            } else {
                return;
            }
        }
    }

    private string(): string {
        const quote = this.text[this.at++];
        let value = "";
        for (; this.at < this.text.length; this.at++) {
            const c = this.text[this.at];
            if (c === "\\") {
                const next = this.text[++this.at];
                value += next === "n" ? "\n" : next === "t" ? "\t" : next;
            } else if (c === quote) {
                this.at++;
                return value;
            } else {
                value += c;
            }
        }
        throw new Error("Lua: unterminated string");
    }

    /** Any other expression, up to the `,`, `}` or `]` ending it: its text. */
    private expression(): Name {
        const start = this.at;
        let depth = 0;
        for (; this.at < this.text.length; this.at++) {
            const c = this.text[this.at];
            if (c === '"' || c === "'") {
                this.string();
                this.at--;
            } else if (c === "(" || c === "{" || c === "[") {
                depth++;
            } else if (depth > 0 && (c === ")" || c === "}" || c === "]")) {
                depth--;
            } else if (depth === 0 && (c === "," || c === "}" || c === "]" || c === ";")) {
                break;
            }
        }
        return { name: this.text.slice(start, this.at).trim() };
    }

    value(): Value {
        this.skip();
        const c = this.text[this.at];
        if (c === "{") {
            return this.table();
        }
        const rest = this.text.slice(this.at, this.at + 64);
        const number = /^-?(?:0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?)(?=\s*[,}\];])/.exec(rest);
        if (number) {
            this.at += number[0].length;
            return Number(number[0]);
        }
        const word = /^(true|false|nil)(?=\s*[,}\];])/.exec(rest);
        if (word) {
            this.at += word[0].length;
            return word[1] === "nil" ? null : word[1] === "true";
        }
        if (c === '"' || c === "'") {
            const start = this.at;
            const text = this.string();
            this.skip();
            // (a string alone; one concatenated with something else is an expression)
            if (",}];".includes(this.text[this.at] ?? "}")) {
                return text;
            }
            this.at = start;
        }
        return this.expression();
    }

    /** The table whose `{` is at the reader's position. */
    table(): Table {
        const table: Table = { list: [], fields: new Map(), named: [] };
        this.at++;
        for (;;) {
            this.skip();
            const c = this.text[this.at];
            if (c === undefined) {
                throw new Error("Lua: unterminated table");
            }
            if (c === "}") {
                this.at++;
                return table;
            }
            if (c === "," || c === ";") {
                this.at++;
                continue;
            }
            const field = /^([A-Za-z_][A-Za-z0-9_]*)\s*=(?!=)/.exec(this.text.slice(this.at, this.at + 80));
            if (field) {
                this.at += field[0].length;
                table.fields.set(field[1], this.value());
            } else if (c === "[") {
                this.at++;
                const key = this.value();
                this.skip();
                this.at++; // ]
                this.skip();
                this.at++; // =
                const value = this.value();
                if (typeof key === "string" || typeof key === "number") {
                    table.fields.set(key, value);
                } else if (key && typeof key === "object" && "name" in key) {
                    table.named.push([key, value]);
                }
            } else {
                table.list.push(this.value());
            }
        }
    }
}

// The journal's files --------------------------------------------------------------------

/** The item IDs of a `loot` table: its entries' first values. */
function itemIDs(loot: Value | undefined): number[] {
    const ids: number[] = [];
    for (const entry of isTable(loot) ? loot.list : []) {
        const id = isTable(entry) ? entry.list[0] : undefined;
        if (typeof id === "number" && id > 0) {
            ids.push(id);
        }
    }
    return ids;
}

/** Every boss of Data/Dungeons.lua, in the file's order, with the items listed under it. */
function dungeonBosses(lua: string): JournalBoss[] {
    // Each dungeon's table opens with `["<name>"] = {` (in FDJ.DB's literal, or assigned).
    const dungeons = [...lua.matchAll(/\["([^"\n]+)"\]\s*=\s*\{/g)].map((match) => ({
        at: match.index,
        name: match[1],
    }));
    const bosses: JournalBoss[] = [];
    for (const match of lua.matchAll(/\bbosses\s*=\s*\{/g)) {
        const dungeon = dungeons.filter((candidate) => candidate.at < match.index).pop();
        if (!dungeon) {
            throw new Error("Dungeon Journal: a bosses table outside any dungeon");
        }
        const table = new LuaReader(lua, match.index + match[0].length - 1).table();
        for (const boss of table.list) {
            if (!isTable(boss) || boss.fields.get("trash") === true || boss.fields.get("recipeTab") === true) {
                continue;
            }
            const name = boss.fields.get("name");
            const npc = boss.fields.get("npcID");
            if (typeof name === "string") {
                bosses.push({
                    dungeon: dungeon.name,
                    name,
                    npc: typeof npc === "number" && npc > 0 ? npc : undefined,
                    items: itemIDs(boss.fields.get("loot")),
                });
            }
        }
    }
    return bosses;
}

/** Data/SharedLoot.lua's items, added to the bosses it names (by dungeon and name). */
function addSharedLoot(lua: string, bosses: JournalBoss[]): number {
    // Its dungeon keys are locals: `local A, B = "Dungeon A", "Dungeon B"`.
    const locals = new Map<string, string>();
    for (const match of lua.matchAll(/^local\s+([A-Za-z_][\w, ]*?)\s*=\s*(".*)$/gm)) {
        const names = match[1].split(",").map((name) => name.trim());
        const values = [...match[2].matchAll(/"([^"]*)"/g)].map((value) => value[1]);
        names.forEach((name, index) => {
            if (values[index] !== undefined) {
                locals.set(name, values[index]);
            }
        });
    }
    const start = /\blocal\s+SHARED\s*=\s*\{/.exec(lua);
    if (!start) {
        throw new Error("Dungeon Journal: no SHARED table in its shared loot");
    }
    const byBoss = new Map(bosses.map((boss) => [`${boss.dungeon}\n${boss.name}`, boss]));
    let unknown = 0;
    for (const entry of new LuaReader(lua, start.index + start[0].length - 1).table().list) {
        const item = isTable(entry) ? entry.list[0] : undefined;
        const drops = isTable(entry) ? entry.list[2] : undefined;
        if (typeof item !== "number" || !isTable(drops)) {
            continue;
        }
        const places: [string | undefined, Value][] = [
            ...drops.named.map(([key, names]): [string | undefined, Value] => [locals.get(key.name), names]),
            ...[...drops.fields].map(([key, names]): [string | undefined, Value] => [String(key), names]),
        ];
        for (const [dungeon, names] of places) {
            for (const name of isTable(names) ? names.list : []) {
                const boss = byBoss.get(`${dungeon}\n${name}`);
                if (!boss) {
                    unknown++;
                } else if (!boss.items.includes(item)) {
                    boss.items.push(item);
                }
            }
        }
    }
    return unknown;
}

/**
 * The journal's bosses with their items, shared loot included, and how many shared-loot
 * names matched no boss. Kept in `<repoRoot>/tools/.cache/dungeonjournal/`.
 */
export async function journalBosses(
    repoRoot: string,
    refresh: boolean,
): Promise<{ bosses: JournalBoss[]; unknownShared: number }> {
    const url = `https://www.curseforge.com/api/v1/mods/${PROJECT}/files/${DUNGEONJOURNAL_FILE}/download`;
    const zip = await cached(path.join(repoRoot, CACHE, `${DUNGEONJOURNAL_FILE}.zip`), url, refresh);
    const files = unzip(zip, Object.values(FILES));
    const bosses = dungeonBosses(files.get(FILES.dungeons) ?? "");
    const unknownShared = addSharedLoot(files.get(FILES.shared) ?? "", bosses);
    return { bosses: bosses.filter((boss) => boss.items.length > 0), unknownShared };
}

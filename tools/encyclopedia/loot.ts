// Drop chances from CMaNGOS's loot tables (tools/cmangos.ts), as its LootMgr rolls them:
// - An entry outside a group rolls on its own, its chance (ChanceOrQuestChance: negative for
//   a quest drop, which only drops while on the quest) out of 100.
// - A group gives at most one of its entries: those with a chance first, in entry order,
//   each taking its chance of what the ones before it left (past 100 %, the last ones get
//   less, or nothing), then the others (chance 0) share what is left equally.
// - A reference (mincountOrRef < 0) always rolls on its own, even with a group: on success,
//   it processes reference_loot_template's -mincountOrRef maxcount times, only its group
//   `groupid` when that is set.
// An item reached several ways drops when any of them gives it.

import type { Row } from "../wago";

export type LootKind = "creature" | "gameobject" | "item" | "fishing" | "reference";

/** Item ID -> the chance (0 to 1) one loot of the template gives it. */
export type Chances = Map<number, number>;

type Entry = { item: number; chance: number; group: number; reference: number; rolls: number };

// References nest; a cycle or a deeper chain is a data error.
const MAX_DEPTH = 8;

const num = (row: Row, field: string) => {
    const value = Number(row[field]);
    if (!Number.isFinite(value)) {
        throw new Error(`loot field ${field} must be a number, got '${row[field]}'`);
    }
    return value;
};

export class Loot {
    private readonly templates = new Map<LootKind, Map<number, Entry[]>>();
    private readonly resolved = new Map<string, Chances>();

    constructor(tables: Record<LootKind, Row[]>) {
        for (const [kind, rows] of Object.entries(tables) as [LootKind, Row[]][]) {
            const byEntry = new Map<number, Entry[]>();
            for (const row of rows) {
                const ref = num(row, "mincountOrRef");
                const entry = {
                    item: num(row, "item"),
                    chance: Math.abs(num(row, "ChanceOrQuestChance")) / 100,
                    group: num(row, "groupid"),
                    reference: ref < 0 ? -ref : 0,
                    rolls: Math.max(1, num(row, "maxcount")),
                };
                const id = num(row, "entry");
                const list = byEntry.get(id);
                if (list) {
                    list.push(entry);
                } else {
                    byEntry.set(id, [entry]);
                }
            }
            this.templates.set(kind, byEntry);
        }
    }

    /** The templates of a kind (fishing's: AreaIDs). */
    entries(kind: LootKind): number[] {
        return [...(this.templates.get(kind)?.keys() ?? [])].sort((a, b) => a - b);
    }

    /** What one loot of template `entry` gives, or undefined when CMaNGOS has no such template. */
    chances(kind: LootKind, entry: number): Chances | undefined {
        return this.templates.get(kind)?.has(entry) ? this.resolve(kind, entry, 0, 0) : undefined;
    }

    private resolve(kind: LootKind, entry: number, onlyGroup: number, depth: number): Chances {
        const key = `${kind}:${entry}:${onlyGroup}`;
        const cached = this.resolved.get(key);
        if (cached) {
            return cached;
        }
        if (depth > MAX_DEPTH) {
            throw new Error(`loot references nest too deep at ${key}`);
        }
        const entries = this.templates.get(kind)?.get(entry) ?? [];
        // Each roll the loot makes: independent of the others.
        const rolls: Chances[] = [];
        const groups = new Map<number, Entry[]>();
        for (const item of entries) {
            if (item.reference) {
                if (onlyGroup === 0) {
                    rolls.push(this.reference(item, item.chance, depth));
                }
            } else if (item.group > 0) {
                const members = groups.get(item.group);
                if (members) {
                    members.push(item);
                } else {
                    groups.set(item.group, [item]);
                }
            } else if (onlyGroup === 0) {
                rolls.push(new Map([[item.item, item.chance]]));
            }
        }
        for (const [group, members] of [...groups].sort((a, b) => a[0] - b[0])) {
            if (onlyGroup !== 0 && group !== onlyGroup) {
                continue;
            }
            // The explicit chances, capped in entry order: CMaNGOS subtracts each from one roll.
            let left = 1;
            const explicit = new Map<Entry, number>();
            for (const member of members) {
                if (member.chance > 0) {
                    const chance = Math.min(member.chance, left);
                    explicit.set(member, chance);
                    // (rounding errors aren't chances)
                    left = left - chance < 1e-9 ? 0 : left - chance;
                }
            }
            const equal = members.filter((member) => member.chance === 0);
            // One entry at most: the chances of an item's entries add up.
            const roll: Chances = new Map();
            for (const member of members) {
                const chance = explicit.get(member) ?? left / equal.length;
                roll.set(member.item, Math.min(1, (roll.get(member.item) ?? 0) + chance));
            }
            rolls.push(roll);
        }
        const result: Chances = new Map();
        for (const roll of rolls) {
            for (const [item, chance] of roll) {
                result.set(item, 1 - (1 - (result.get(item) ?? 0)) * (1 - chance));
            }
        }
        this.resolved.set(key, result);
        return result;
    }

    /** A reference entry: rolled once with `chance`, then its template `rolls` times. */
    private reference(entry: Entry, chance: number, depth: number): Chances {
        const referenced = this.resolve("reference", entry.reference, entry.group, depth + 1);
        const result: Chances = new Map();
        for (const [item, each] of referenced) {
            result.set(item, chance * (1 - (1 - each) ** entry.rolls));
        }
        return result;
    }
}

/** A chance (0 to 1) as a percentage with at most 2 decimals; a nonzero one below 0.01 % is 0.01. */
export function percent(chance: number): string {
    const rounded = Math.round(chance * 10000) / 100;
    return String(rounded === 0 && chance > 0 ? 0.01 : rounded);
}

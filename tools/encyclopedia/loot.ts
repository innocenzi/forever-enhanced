// Drop chances: those EG Link measured on the Forever server (measuredLoot, below), and for the
// rest CMaNGOS's Classic loot tables (tools/cmangos.ts, Loot), as its LootMgr rolls them:
// - An entry outside a group rolls on its own, its chance (ChanceOrQuestChance: negative for
//   a quest drop, which only drops while on the quest) out of 100.
// - A group gives at most one of its entries: those with a chance first, in entry order,
//   each taking its chance of what the ones before it left (past 100 %, the last ones get
//   less, or nothing), then the others (chance 0) share what is left equally.
// - A reference (mincountOrRef < 0) always rolls on its own, even with a group: on success,
//   it processes reference_loot_template's -mincountOrRef maxcount times, only its group
//   `groupid` when that is set.
// An item reached several ways drops when any of them gives it.
//
// EG Link's loot (tools/eglink.ts: the loot windows players opened on Forever, counts summed
// over every build, each chance worked out again from them as its DATASETS.md defines it: the
// expected number of the item per kill, or per window where nothing is killed) says which items
// each source gives, where enough loot backs it, and how likely, where enough drops back that:
//   - a creature's corpse (`npc:<id>`, `npc:<id>|quest`), with MEASURED_DEATHS looked deaths
//     (corpses the game said had loot or not): an item's chance is the keys' chances, each
//     weighed by its looked deaths (it drops whether or not the creature was tied to a quest);
//   - a quest item (one any key marks `quest`: it drops only for a character on its quest), by
//     the corpses tied to its quest (`quests[questId]`, MEASURED_DEATHS of them: the quest whose
//     objectives or item drops, in EG Link's quests, name the item, else any listing it, the one
//     with the most looked deaths), with no chance: a corpse stays tied to the quest once its
//     items are all looted, when they stop dropping (at EGLINK_COMMIT no player's drops of a quest
//     item under its quest pass what the quest asks, in 71 of 73 pairs), so its chance runs low;
//   - a dungeon boss (`rolls`, encounter:<id>|threshold:<quality>, through the encounter's one
//     boss: an encounter naming none or several is left out; its other creatures' loot is rolled
//     there too, Scarlet Commander Mograine's in High Inquisitor Whitemane's, so
//     tools/encyclopedia.ts makes no pair of the boss and an item another NPC of its dungeon
//     drops): every item rolled for, its chance over the thresholds at or under its quality,
//     drops / (kills + kills with no roll seen), with
//     MEASURED_ROLL_KILLS kills (at EGLINK_COMMIT no boss has more);
//   - an object (`object:<id>|spell:<id>`, `object:<id>`), a container (`item:<id>`) and a fishing
//     zone (`fishing:<uiMap>`): drops / windows, every spell's windows summed, with
//     MEASURED_WINDOWS windows.
// A chance needs MEASURED_DROPS drops too: at EGLINK_COMMIT, from 5 drops up EG Link's corpse chances
// are CMaNGOS's within twice or half for 87 % to 100 % of pairs, while from 1 or 2 drops they
// are off by 3 to 6 times (a rare item seen once reads as 1 % in 90 kills). A chance is at most 1
// (an item filling two slots of one window is still one drop).
// Left out: `|group` keys (a corpse a group member could loot counts as empty, and a rolled item
// is missing from the window when another member opened it first), Legacy talents' keys
// (`|bountifulHarvest`, `|luremaster`: more than the loot itself gives) and a creature's
// skinning and pick pocket (`npc:<id>|spell:<id>`: the format has no place for them).
// Fewer deaths, kills, windows or drops leave CMaNGOS's chance, and an item never seen leaves it
// too: a rare drop goes unseen in a few dozen kills.
// Each item seen also says how many players saw it (Measured's `players`), for the pairs only
// EG Link has (tools/encyclopedia.ts, MEASURED_PAIR_PLAYERS).
// An item a creature's CMaNGOS loot gives only through references (tables many creatures share,
// the world's grey items: Loot.referencedOnly) keeps CMaNGOS's corpse chance (keepClassicChances):
// of a pool's items, those that happened to drop 5 times or more read 3 to 6 %, the others
// CMaNGOS's 0.39 % (Kobold Vermin's Frayed Gloves, Vile Familiar's Frayed Cloak).

import type { EgLink, LootItem, LootSource } from "../eglink";
import { lootKey } from "../eglink";
import { type Counts, count, listOf } from "./lists";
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

    /** The items template `entry` gives only through references (none of its own entries is the item). */
    referencedOnly(kind: LootKind, entry: number): Set<number> {
        const own = new Set<number>();
        const referenced = new Set<number>();
        for (const item of this.templates.get(kind)?.get(entry) ?? []) {
            if (item.reference) {
                for (const id of this.resolve("reference", item.reference, item.group, 1).keys()) {
                    referenced.add(id);
                }
            } else {
                own.add(item.item);
            }
        }
        return new Set([...referenced].filter((id) => !own.has(id)));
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

/** Looked deaths (corpses the game said had loot or not) a creature's corpse loot needs. */
export const MEASURED_DEATHS = 30;
/** Loot windows an object's, a container's or a fishing zone's loot needs. */
export const MEASURED_WINDOWS = 30;
/** Kills (kills with no roll seen included) a boss's rolled item needs for a chance. */
export const MEASURED_ROLL_KILLS = 10;
/** Drops an item's measured chance needs: with fewer, it is seen, its chance too rough to give. */
export const MEASURED_DROPS = 5;

/**
 * An item EG Link saw: its drops, the players whose records hold it (on each build, the most of
 * any of its keys, summed over builds: a player on two builds counts twice), and its chance when
 * MEASURED_DROPS back it.
 */
export type Measured = { chance?: number; drops: number; players: number };

/** Item ID -> what EG Link measured of it. */
export type MeasuredChances = Map<number, Measured>;

/** What EG Link measured of the Forever server's loot (measuredLoot), by source. */
export type MeasuredLoot = {
    /** Creature -> what its corpse gives (MEASURED_DEATHS). */
    corpses: Map<number, MeasuredChances>;
    /** Creature -> every item its encounter's rolls gave (a chance with MEASURED_ROLL_KILLS too). */
    rolls: Map<number, MeasuredChances>;
    /** Object -> what opening it gives (MEASURED_WINDOWS). */
    objects: Map<number, MeasuredChances>;
    /** Container item -> what opening it gives (MEASURED_WINDOWS). */
    containers: Map<number, MeasuredChances>;
    /** UiMapID -> the chance a catch there is each item (MEASURED_WINDOWS). */
    fishing: Map<number, MeasuredChances>;
    /** The loot sources read and left out, and the chances given, by kind. */
    counts: Counts;
};

/** The players whose records hold an item, from its entry in each of them: see Measured. */
function playersOf(items: ({ players?: Record<string, number> } | undefined)[]): number {
    const byBuild = new Map<string, number>();
    for (const item of items) {
        for (const [build, players] of Object.entries(item?.players ?? {})) {
            byBuild.set(build, Math.max(players, byBuild.get(build) ?? 0));
        }
    }
    return [...byBuild.values()].reduce((sum, players) => sum + players, 0);
}

/** An item's drops, with its chance (at most 1) when MEASURED_DROPS back it; counted in `counts`. */
function measured(chance: number | undefined, drops: number, players: number, counts: Counts): Measured {
    const enough = chance !== undefined && drops >= MEASURED_DROPS;
    count(counts, enough ? "pairs with a chance" : "pairs seen, too few drops or kills for a chance");
    return enough ? { chance: Math.min(1, chance), drops, players } : { drops, players };
}

/** Drops / windows over several sources, when MEASURED_WINDOWS windows back them. */
function perWindow(sources: LootSource[], counts: Counts): MeasuredChances | undefined {
    const windows = sources.reduce((sum, source) => sum + source.windows, 0);
    if (windows < MEASURED_WINDOWS) {
        return undefined;
    }
    const drops = new Map<number, number>();
    for (const source of sources) {
        for (const [item, drop] of Object.entries(source.items ?? {})) {
            drops.set(Number(item), (drops.get(Number(item)) ?? 0) + drop.drops);
        }
    }
    return new Map(
        [...drops].map(([item, dropped]) => {
            const players = playersOf(sources.map((source) => source.items?.[item]));
            return [item, measured(dropped / windows, dropped, players, counts)];
        }),
    );
}

/**
 * A creature's corpse loot from its keys without `|group` (`npc:<id>`, `npc:<id>|quest`), or
 * undefined when too few corpses back any: see the header. `needing`: the quests whose objectives
 * or item drops name an item.
 */
function corpseChances(
    sources: LootSource[],
    needing: Map<number, Set<number>>,
    counts: Counts,
): MeasuredChances | undefined {
    const items: Map<string, LootItem>[] = sources.map((source) => new Map(Object.entries(source.items ?? {})));
    const questItems = new Set(items.flatMap((map) => [...map].filter(([, drop]) => drop.quest).map(([id]) => id)));
    const looked = sources.reduce((sum, source) => sum + (source.lookedDeaths ?? 0), 0);
    const chances: MeasuredChances = new Map();
    for (const item of new Set(items.flatMap((map) => [...map.keys()]))) {
        const players = playersOf(items.map((map) => map.get(item)));
        if (questItems.has(item)) {
            // Under the quest it drops for (see the header).
            const counted = sources.flatMap((source) =>
                Object.entries(source.quests ?? {}).filter(([, quest]) => quest.items?.[item]),
            );
            const named = counted.filter(([quest]) => needing.get(Number(item))?.has(Number(quest)));
            const [, best] = (named.length > 0 ? named : counted).sort(
                (a, b) => (b[1].lookedDeaths ?? 0) - (a[1].lookedDeaths ?? 0),
            )[0] ?? [undefined, undefined];
            const drop = best?.items?.[item];
            if (drop && (best.lookedDeaths ?? 0) >= MEASURED_DEATHS) {
                count(counts, "quest items under their quest (seen, no chance)");
                chances.set(Number(item), { drops: drop.drops, players });
            }
        } else if (looked >= MEASURED_DEATHS) {
            // Each key's chance weighed by its looked deaths: a key without the item weighs 0.
            const weighed = sources.reduce(
                (sum, source, i) => sum + (items[i].get(item)?.chance ?? 0) * (source.lookedDeaths ?? 0),
                0,
            );
            const drops = items.reduce((sum, map) => sum + (map.get(item)?.drops ?? 0), 0);
            chances.set(Number(item), measured(weighed / looked, drops, players, counts));
        }
    }
    return chances.size > 0 ? chances : undefined;
}

/**
 * EG Link's loot (tools/eglink.ts) where enough kills or windows back it (see the header).
 * `quality`: an item's quality (ItemSparse), for the roll thresholds it was rolled at.
 */
export function measuredLoot(eg: EgLink, quality: (item: number) => number | undefined): MeasuredLoot {
    const counts: Counts = {};
    const corpses = new Map<number, LootSource[]>();
    const objects = new Map<number, LootSource[]>();
    const containers = new Map<number, LootSource[]>();
    const fishing = new Map<number, LootSource[]>();
    for (const [key, source] of eg.loot.sources) {
        const read = lootKey(key);
        if (read.group) {
            count(counts, "group keys (left out)");
        } else if (read.talent) {
            count(counts, "Legacy talent keys (left out)");
        } else if (read.kind === "npc" && read.spell !== undefined) {
            count(counts, "skinning and pick pocket keys (left out)");
        } else {
            const into = { npc: corpses, object: objects, item: containers, fishing }[read.kind];
            listOf(into, read.id).push(source);
        }
    }
    // The quests whose objectives or item drops name each item.
    const needing = new Map<number, Set<number>>();
    for (const [id, quest] of eg.quests) {
        const named = [
            ...(quest.objectives ?? []).filter((objective) => objective.type === "item").map((o) => o.objectId),
            ...(quest.itemDrops ?? []).map((drop) => drop.itemId),
        ];
        for (const item of named) {
            needing.set(item, (needing.get(item) ?? new Set()).add(id));
        }
    }
    const loot: MeasuredLoot = {
        corpses: new Map(),
        rolls: new Map(),
        objects: new Map(),
        containers: new Map(),
        fishing: new Map(),
        counts,
    };
    const keep = (into: Map<number, MeasuredChances>, kind: string, id: number, chances?: MeasuredChances) => {
        count(counts, chances ? `${kind} measured` : `${kind} with too few (CMaNGOS's kept)`);
        if (chances) {
            into.set(id, chances);
        }
    };
    for (const [npc, sources] of corpses) {
        keep(loot.corpses, "creatures", npc, corpseChances(sources, needing, counts));
    }
    for (const [object, sources] of objects) {
        keep(loot.objects, "objects", object, perWindow(sources, counts));
    }
    for (const [container, sources] of containers) {
        keep(loot.containers, "containers", container, perWindow(sources, counts));
    }
    for (const [uiMap, sources] of fishing) {
        keep(loot.fishing, "fishing zones", uiMap, perWindow(sources, counts));
    }
    // Rolls, by encounter: each item over the thresholds at or under its quality.
    type Rolled = {
        threshold: number;
        kills: number;
        items: Record<string, { drops: number; players?: Record<string, number> }>;
    };
    const byEncounter = new Map<number, Rolled[]>();
    for (const [key, roll] of eg.loot.rolls) {
        const [, encounter, threshold] = /^encounter:(\d+)\|threshold:(\d+)$/.exec(key) ?? [];
        if (encounter === undefined) {
            throw new Error(`EG Link roll key ${key}: unknown`);
        }
        listOf(byEncounter, Number(encounter)).push({
            threshold: Number(threshold),
            kills: roll.kills + roll.unconfirmed,
            items: roll.items ?? {},
        });
    }
    for (const [encounter, keys] of byEncounter) {
        const bosses = eg.encounters.get(encounter)?.bosses ?? [];
        if (bosses.length !== 1) {
            count(counts, "rolled encounters without one boss (left out)");
            continue;
        }
        const items: MeasuredChances = new Map();
        for (const item of new Set(keys.flatMap((key) => Object.keys(key.items)))) {
            const at = quality(Number(item));
            const counted = keys.filter((key) => (at === undefined ? key.items[item] : key.threshold <= at));
            const kills = counted.reduce((sum, key) => sum + key.kills, 0);
            const drops = counted.reduce((sum, key) => sum + (key.items[item]?.drops ?? 0), 0);
            const players = playersOf(counted.map((key) => key.items[item]));
            count(counts, "rolled items");
            const chance = kills >= MEASURED_ROLL_KILLS ? drops / kills : undefined;
            items.set(Number(item), measured(chance, drops, players, counts));
        }
        loot.rolls.set(bosses[0], items);
    }
    return loot;
}

/**
 * Takes EG Link's corpse chance off the items a creature's CMaNGOS loot gives only through
 * references (`referenced`: Loot.referencedOnly), for CMaNGOS's to stay: see the header.
 */
export function keepClassicChances(loot: MeasuredLoot, referenced: (npc: number) => Set<number> | undefined) {
    for (const [npc, chances] of loot.corpses) {
        const only = referenced(npc);
        for (const [item, { chance, drops, players }] of chances) {
            if (chance !== undefined && only?.has(item)) {
                chances.set(item, { drops, players });
                count(loot.counts, "corpse chances of CMaNGOS's items of references (CMaNGOS's kept)");
            }
        }
    }
}

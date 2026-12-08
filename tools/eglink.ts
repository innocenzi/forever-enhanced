// EG Link: Efficient Games' records of what the Forever server says (efficient.games). Players
// running its addon and app upload what their game saw (quests as the server describes them,
// creatures and objects, vendors, trainers, loot windows, boss encounters, quest turn-ins), and
// Efficient Games publishes the combined records once a day at
// github.com/JIVESCORP/eg-link-output-wowf, under CC BY 4.0. Credit line, wherever its data is
// used: "Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0". A
// generated file holding its data names it on line 1 (EGLINK_SOURCE) and gives that credit, the
// licence's link and what we changed on line 2 (EGLINK_NOTICE): the credit ships with the data.
// Its own documentation of every field is the repository's DATASETS.md: the types below follow
// it, a field optional where EG Link leaves it out.
//
// It is crowdsourced and partial: only what players met, on the builds they played, and the
// server's answers only to what their game asked. It holds test junk too (quest 1, The "Chow"
// Quest), so it never makes an entry exist alone: it fills fields of entries the other sources
// keep, or revives one only with measured evidence (an NPC seen giving and ending a quest).
// Only the `.enUS` datasets are in one language: every other name (an NPC's, a vendor's item, a
// trainer's spell, an encounter, a scanned quest's title) is in whichever language the
// contributing player's client used, Korean ones included: never write one as English text.
//
// Read at EGLINK_COMMIT, product `wowf` only (not the beta's `wow_classic_beta`), without its
// build 1.60.1.70532 (BETA_EVENT_BUILD). One player's beta files are filed under `wowf` too
// (builds 70205 to 70532, seen up to 2026-10-23; Forever's own first build, 70634, is of 10-27),
// and the beta's last build holds its end event (Gabbi Goodwhistle's Specialty Beta Goods,
// Endless elixirs and scrolls from Mottled Boars). The earlier ones show no event and are kept:
// they hold the only records of some trainers and vendors (Thurston Xane's, Jeeda's).
// data/index.json lists every build and the datasets each holds, then each build's
// data/wowf/<build>/<dataset>.json that exists is read, every build ordered by build number:
//   - quests.enUS (quests): title, levels, zone or category, flags, next quest, starting item,
//     race mask, texts, objectives (type, object, amount), item drops, rewards;
//   - quest_scan: the quests the server described (open) or gave no data for, pushable,
//     frequency, repeatable;
//   - npcs: the NPCs and objects players opened a window at (interactions, the quests each
//     gives and ends, positions), the objects walked up to, and the quests given and ended
//     inside instances (hidden);
//   - creature_details.enUS (creatures): name, title, type, family, classification, flags,
//     displays (models), quest items;
//   - creatures: the creature recorder's (levels, classifications, reactions, deaths, positions,
//     XP and reputation per kill) and the combat log's (health, power, casts, melee, positions);
//   - object_details.enUS (objects): type, display, name, size, data, quest items;
//   - loot: what loot windows held per source (corpses, skinning, nodes, fishing, containers),
//     the corpses counted per creature, and dungeon bosses' rolled items;
//   - vendors, trainers: what each sells or teaches and for how much;
//   - encounters: boss encounters from the combat log (bosses, map, where pulls began);
//   - item_hotfixes.enUS (items): the server's answer for an item's ItemSparse row (its name);
//   - turn_ins: what each turn-in paid; objectives: progress, completions and failures seen;
//   - quest_prerequisites: the quests every character accepting a quest had done.
// Every file must be schemaVersion 1 (loot format 3): another one stops the run, to check
// DATASETS.md against these types.
//
// A build's folder holds only what players recorded on that build, so records are merged across
// builds, newest build first:
//   - facts (a name, a level, a price, an objective's amount, a whole cache record) take the
//     newest build's value; each merged record says which build that is (`build`);
//   - counts add up across builds (kills, deaths, windows, drops, visits, pulls, sources), so a
//     player's files on two builds count twice in `sources`;
//   - sets are unions (interactions, classifications, the quests an NPC gives and ends, the
//     items a vendor sells, the spells a trainer teaches, each entry the newest build's, with
//     its build; a price per standing and a spell's level, the newest that isn't 0, are picked
//     the same way, entry by entry, a trainer's prices each with its build: costBuilds);
//   - positions are every build's, one kept per 5-yard square (the newest build's);
//   - a quest's prerequisites are intersected, as EG Link does within a build;
//   - a loot chance is worked out again from the summed counts, as DATASETS.md defines it (see
//     lootChances), with how many corpses back it (`lookedDeaths`) beside the windows;
//   - a loot key's item keeps, by build, the players whose record there holds it (`players`):
//     its drops, summed, can't tell one player's from several players'.
//
// Downloads are kept in tools/.cache/eglink/<commit>/ (gitignored), shared by every generator
// reading them; --refresh downloads them again. Bump EGLINK_COMMIT on purpose, alone, then rerun
// the generators reading it and compare their summaries.

import path from "node:path";
import { cached } from "./wago";

export const EGLINK_COMMIT = "2a8e1ca08a230b202298e07fc6be4247e8e27ec8";
/** How line 1 of a generated file names EG Link. */
export const EGLINK_SOURCE = `EG Link (Efficient Games, CC BY 4.0, ${EGLINK_COMMIT.slice(0, 7)})`;
/** The credit Efficient Games asks for, word for word. */
export const EGLINK_CREDIT = "Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0";

const REPOSITORY = "JIVESCORP/eg-link-output-wowf";
/**
 * Line 2 of a generated file holding EG Link's data: the credit, the licence (CC BY 4.0 asks for
 * its link and for what was changed to be said) and where the data was read.
 */
export const EGLINK_NOTICE =
    `-- EG Link: ${EGLINK_CREDIT} (https://creativecommons.org/licenses/by/4.0/). Read from` +
    ` github.com/${REPOSITORY} at ${EGLINK_COMMIT.slice(0, 7)} and changed: its builds merged,` +
    " its records picked from and combined with the other sources named above.";
const PRODUCT = "wowf";
/** The beta's last build, filed under PRODUCT too, holding the beta's end event (see the header). */
const BETA_EVENT_BUILD = "1.60.1.70532";
const CACHE = "tools/.cache/eglink";
const SCHEMA_VERSION = 1;
const LOOT_FORMAT = 3;
const DOWNLOADS_AT_ONCE = 8;
const POSITION_YARDS = 5;
/** Looked deaths a `|group` corpse key's share of corpses with loot needs (DATASETS.md, loot). */
const GROUP_SHARE_DEATHS = 10;

const DATASETS = [
    "quests.enUS",
    "quest_scan",
    "npcs",
    "creature_details.enUS",
    "creatures",
    "object_details.enUS",
    "loot",
    "vendors",
    "trainers",
    "encounters",
    "item_hotfixes.enUS",
    "turn_ins",
    "objectives",
    "quest_prerequisites",
] as const;
type Dataset = (typeof DATASETS)[number];

// Types ------------------------------------------------------------------------------------

/** The newest build holding the record. */
export type FromBuild = { build: string };

/** Counts by key (a level, a standing's price, a faction ...). */
export type Counts = Record<string, number>;

/**
 * Where the character stood: `mapX`/`mapY` 0-1 across `uiMap` (x right, y down), `worldX`/`worldY`
 * the game's world coordinates in yards on `instance`. Only objects walked up to (`approached`)
 * may lack the map (read after the character had moved).
 */
export type Position = {
    instance: number;
    uiMap?: number;
    mapX?: number;
    mapY?: number;
    worldX: number;
    worldY: number;
};

/** A combat log position, in world yards: `map` 0 Eastern Kingdoms, 1 Kalimdor, else an instance's map
 * (left out by logs read before 2026-10-02); `uiMap` 0 inside an instance. */
export type CombatPosition = { map?: number; uiMap: number; x: number; y: number };

export type QuestObjective = {
    id: number;
    typeId: number;
    /** monster, item, gameObject, talkTo, areaTrigger, criteriaTree, areaTriggerEnter; left out when unidentified. */
    type?: string;
    objectId: number;
    amount: number;
    storageIndex: number;
    text?: string;
};

export type ItemCount = { itemId: number; count: number };

export type QuestRewards = {
    /** The XP is the client's QuestXP row for the quest's level at this difficulty, times the multiplier. */
    xpDifficulty?: number;
    xpMultiplier?: number;
    /** Copper. */
    money?: number;
    spellId?: number;
    displaySpells?: { spellId: number; type: number }[];
    items?: ItemCount[];
    choices?: ItemCount[];
    /** `override`: an explicit amount, times 100, replacing the tier's. */
    reputation?: { factionId: number; tier: number; override?: number }[];
    currencies?: { currencyId: number; amount: number }[];
};

export type ConditionalText = { playerConditionId: number; creatureId: number; text: string };

/** A quest as the server described it (quests.enUS). */
export type Quest = {
    title: string;
    level: number;
    minLevel: number;
    /** The zone, an AreaTable ID; else `categoryId`, a QuestSort ID. */
    zoneAreaId?: number;
    categoryId?: number;
    questInfoId?: number;
    questType: number;
    flags: number;
    flagsEx?: number;
    flagsEx2?: number;
    nextQuestId?: number;
    startItemId?: number;
    timeLimitSeconds?: number;
    /** The races allowed, 16 hex digits of ChrRaces.PlayableRaceBit; every bit set means every race. */
    raceMask: string;
    objectivesText?: string;
    description?: string;
    completionText?: string;
    areaDescription?: string;
    portraitGiverText?: string;
    portraitGiverName?: string;
    portraitTurnInText?: string;
    portraitTurnInName?: string;
    objectives?: QuestObjective[];
    /** Items that drop for the quest. */
    itemDrops?: ItemCount[];
    rewards: QuestRewards;
    conditionalDescriptions?: ConditionalText[];
    conditionalCompletionTexts?: ConditionalText[];
    treasurePickerIds?: number[];
    sources: number;
};

/** A quest the server described to a scan: per faction, how many scans got it and how many got nothing. */
export type ScannedQuest = {
    /** In the newest scan's client language. */
    title: string;
    sources: number;
    factions: Partial<Record<"Alliance" | "Horde", number>>;
    noDataFactions?: Partial<Record<"Alliance" | "Horde", number>>;
};

export type QuestScan = {
    /** The quests some scan got described (open quests), with the newest build describing each. */
    described: Map<number, ScannedQuest & FromBuild>;
    /** The quests some build's scans asked about and got no answer for, with the newest such build:
     * open since when `described` names a newer build. */
    noData: Map<number, string>;
    /** Whether the quest can be shared: how many players' files said `true` and `false`. */
    pushable: Map<number, { true?: number; false?: number }>;
    /** What the quest log said, with how many files: 1 Daily, 2 Weekly, 3 resets on a schedule. */
    frequency: Map<number, Counts>;
    /** How many files had the game call the quest repeatable. */
    repeatable: Map<number, number>;
};

/** What a creature is, as the server answered (creature_details.enUS). */
export type CreatureDetails = {
    name: string;
    femaleName?: string;
    otherNames?: string[];
    title?: string;
    femaleTitle?: string;
    cursor?: string;
    leader?: boolean;
    /** A CreatureType ID (1 Beast, 7 Humanoid ...). */
    type: number;
    /** A CreatureFamily ID, for beasts and demons. */
    family?: number;
    /** 0 normal, 1 elite, 2 rare elite, 3 world boss, 4 rare, 5 trivial, 6 minus. */
    classification: number;
    unitClass: number;
    /** Three flag words; 0x1 in the first marks a tameable beast. */
    flags: number[];
    proxyCreatureIds?: number[];
    /** CreatureDisplayInfo IDs. */
    displays: { displayId: number; scale: number; probability: number }[];
    totalProbability: number;
    hpMultiplier: number;
    energyMultiplier: number;
    questItems?: number[];
    questCurrencies?: number[];
    movementInfoId?: number;
    healthScalingExpansion?: number;
    requiredExpansion?: number;
    vignetteId?: number;
    widgetSetId?: number;
    widgetSetUnitConditionId?: number;
    creatureDifficultyId: number;
    sources: number;
};

/** What a game object is, as the server answered (object_details.enUS). */
export type ObjectDetails = {
    type: number;
    displayId: number;
    name?: string;
    size: number;
    /** 35 numbers whose meaning depends on the type. */
    data: number[];
    questItems?: number[];
    sources: number;
};

export type CombatLog = {
    name?: string;
    /** Logging sessions it appeared in. */
    entries?: number;
    spawns?: number;
    deaths?: number;
    levels?: Counts;
    /** Every maximum health seen, by level. */
    maxHealth?: Record<string, number[]>;
    /** Every maximum power seen, by power type (as EG Link writes them: strings). */
    maxPower?: Record<string, string[]>;
    casts?: Record<string, { name?: string; starts?: number; successes?: number }>;
    /** Melee hits before armor, by level ("?" when unknown): the lowest and highest merged across builds. */
    melee?: Record<string, { hits: number; low: number; high: number }>;
    positions?: CombatPosition[];
    /** Players, here. */
    sources?: number;
};

/** A creature as players' creature recorder and combat logs saw it (creatures). */
export type Creature = {
    name?: string;
    /** Spawns seen. */
    seen?: number;
    levels?: Counts;
    classifications?: string[];
    /** The reactions shown to each faction's players. */
    reactions?: Record<string, number[]>;
    questBoss?: boolean;
    deaths?: number;
    /** Where the character stood when it died. */
    positions?: Position[];
    /** Kills by "<character level>:<creature level>", then by XP paid. */
    xp?: Record<string, Counts>;
    /** Kills by race, faction ID, then reputation change. */
    rep?: Record<string, Record<string, Counts>>;
    combatLog?: CombatLog;
    sources?: number;
};

/** A quest an NPC or object gives (`offers`) or ends (`takes`). */
export type QuestOffer = {
    title: string;
    level?: number;
    frequency?: number;
    repeatable?: boolean;
    legendary?: boolean;
    important?: boolean;
    meta?: boolean;
    /** The quest's QuestInfo ID (81 Dungeon ...). */
    infoId?: number;
};

/** An NPC or object a player opened a window at (npcs). */
export type Interacted = {
    name: string;
    side?: string;
    levels?: number[];
    windows: number;
    /** Merchant, Trainer, QuestGiver, Gossip, TaxiNode, Binder, Banker ... */
    interactions: string[];
    options?: Record<string, { name?: string; icon?: number; spellId?: number }>;
    /** The quests it gives, by quest ID. */
    offers?: Record<string, QuestOffer>;
    /** The quests it ends, by quest ID. */
    takes?: Record<string, QuestOffer>;
    lastSeen: string;
    positions: Position[];
    sources: number;
};

/** An object players walked up to without opening (an object ID is a kind: every Copper Vein shares one). */
export type Approached = { name?: string; times: number; positions: Position[]; sources: number };

/** Quests turned in (`takes`) or offered (`offers`) inside an instance, visits by instance map ID. */
export type Hidden = { takes?: Counts; offers?: Counts; sources: number };

export type Npcs = {
    npcs: Map<number, Interacted & FromBuild>;
    objects: Map<number, Interacted & FromBuild>;
    approached: Map<number, Approached & FromBuild>;
    /** By quest ID. */
    hidden: Map<number, Hidden>;
};

/** A price per standing (4 Neutral ... 8 Exalted), in copper; bartered prices by Legacy rank then standing. */
type Priced = { costs?: Counts; bartered?: Record<string, Counts> };

export type VendorEntry = Priced & {
    itemId?: number;
    currencyId?: number;
    spellId?: number;
    name: string;
    stack: number;
    startsQuest?: number;
    limited?: boolean;
    stockMax?: number;
    costItems?: { itemId?: number; currencyId?: number; name: string; amount: number }[];
    sources: number;
};

export type Vendor = {
    name: string;
    repairs: boolean;
    lastSeen: string;
    visits: number;
    positions: Position[];
    sources: number;
    /** Keyed `item:<id>`, `currency:<id>` or `spell:<id>` (`#2` for the same thing listed twice). */
    entries?: Record<string, VendorEntry & FromBuild>;
};

export type TrainerService = Priced & {
    spellId: number;
    name: string;
    rankText?: string;
    category?: string;
    /** A FileDataID. */
    icon: number;
    /** The level it can be learned at: the newest that isn't 0 (0 for a spell the character knew). */
    level: number;
    skill?: string;
    skillRank: number;
    abilities?: string[];
    profession?: boolean;
    step?: boolean;
    sources: number;
    /** By standing, the build its price in `costs` was seen on (prices change from build to build). */
    costBuilds: Record<string, string>;
};

export type Trainer = {
    name: string;
    /** 0 on class trainers, 2 on profession trainers so far. */
    trainerType: number;
    tradeskill: boolean;
    lastSeen: string;
    positions: Position[];
    sources: number;
    /** By spell ID. */
    services: Record<string, TrainerService & FromBuild>;
};

/** A boss encounter from the combat log (encounters). */
export type Encounter = {
    /** In the newest build's contributing client's language. */
    name: string;
    /** The instance's map ID. */
    map: number;
    pulls: number;
    kills: number;
    /** Pulls by difficulty ID. */
    difficulties: Counts;
    /** The creatures named as the encounter is. */
    bosses?: number[];
    /** Where pulls began. */
    positions?: CombatPosition[];
    runs: number;
    /** Runs each other encounter was fought in too. */
    sameRun?: Counts;
    entries: number;
    sources: number;
};

/** The server's answer for an item's ItemSparse row (item_hotfixes.enUS). */
export type ItemHotfix = {
    /** valid (the row was sent), removed (no such item), invalid (it exists and isn't shown yet). */
    status: "valid" | "removed" | "invalid";
    pushId: number;
    name?: string;
    description?: string;
    sources: number;
};

/** One item or currency of a loot source: `chance`, the expected number per kill (or per window). */
export type LootItem = {
    drops: number;
    quantity: number;
    /** Drops in a slot several sources shared, quantity unknown. */
    shared?: number;
    /** A quest item: the quest's ID when the game gave it, else true. */
    quest?: number | true;
    chance: number;
    /** By build: the players whose record there holds the item (its `sources`), for a key's items. */
    players?: Record<string, number>;
};

export type LootQuest = {
    windows: number;
    items?: Record<string, LootItem>;
    sources: number;
    /** The corpses tied to the quest behind `chance` (deaths less unknown), when a kill count was used. */
    lookedDeaths?: number;
};

/**
 * A loot source, keyed `npc:<id>` (a corpse), `npc:<id>|spell:<id>` (skinning, pick pocket),
 * `object:<id>|spell:<id>`, `fishing:<uiMap>` or `item:<id>`, then `|quest`, a Legacy talent
 * (`|bountifulHarvest:<rank>`, `|luremaster:<rank>`) and `|group` (lootKey reads it).
 */
export type LootSource = {
    windows: number;
    items?: Record<string, LootItem>;
    currencies?: Record<string, LootItem>;
    coins?: number;
    copper?: number;
    copperWindows?: number;
    positions?: Position[];
    /** Under a `|quest` key: the loot counted per quest the creature was tied to. */
    quests?: Record<string, LootQuest>;
    sources: number;
    /** The corpses behind `chance` (deaths less unknown), when a kill count was used. */
    lookedDeaths?: number;
};

/** Corpses counted under a corpse key (under a `|group` key, `empty` overcounts). */
export type LootKills = {
    deaths: number;
    empty: number;
    unknown: number;
    levels: Counts;
    quests?: Record<string, { deaths: number; empty: number; unknown: number; sources: number }>;
    sources: number;
};

/** A dungeon boss's items that went to a roll, keyed `encounter:<id>|threshold:<quality>`. */
export type LootRoll = {
    kills: number;
    unconfirmed: number;
    /** By client language. */
    names: Record<string, string>;
    items?: Record<string, { drops: number; quantity: number; chance: number; players?: Record<string, number> }>;
    sources: number;
};

export type Loot = {
    sources: Map<string, LootSource & FromBuild>;
    kills: Map<string, LootKills & FromBuild>;
    rolls: Map<string, LootRoll & FromBuild>;
};

export type ObjectiveProgress = {
    /** monster, item, object, event ... */
    type: string;
    required: number;
    gains: number;
    positions?: Position[];
    sources: number;
};

export type Objectives = {
    /** By quest ID, then objective index. */
    quests: Map<number, Record<string, ObjectiveProgress>>;
    /** Quests that became complete with no count going up (escorts, events: where they end). */
    completed: Map<number, { times: number; positions?: Position[]; sources: number }>;
    failed: Map<number, { times: number; sources: number }>;
    /** Gossip options chosen before the quest moved, by `npc:<id>|option:<id>` (or object, or `name:`). */
    gossip: Map<number, Record<string, { soon?: number; before?: number; sources: number }>>;
};

/** One distinct thing a turn-in paid. */
export type TurnIn = {
    level: number;
    race: string;
    faction: string;
    xp?: number;
    money?: number;
    maxLevel?: boolean;
    xpDisabled?: boolean;
    rep?: { factionId: number; change: number; to?: number; bonus?: number }[];
    repFrom?: string;
    /** The Legacy talent Diplomat's rank. */
    diplomat?: number | string;
    sources: number;
};

export type TurnIns = { quests: Map<number, TurnIn[]>; withLegacy: Map<number, TurnIn[]> };

/** The quests every character seen accepting the quest had done first. */
export type Prerequisites = {
    /** Both summed across builds: the same character (or member) on two builds counts twice. */
    characters: number;
    members: number;
    /** Intersected across builds, ascending. */
    before: number[];
};

export type EgLink = {
    /** Every wowf build read, oldest first. */
    builds: string[];
    quests: Map<number, Quest & FromBuild>;
    questScan: QuestScan;
    creatureDetails: Map<number, CreatureDetails & FromBuild>;
    creatures: Map<number, Creature & FromBuild>;
    objectDetails: Map<number, ObjectDetails & FromBuild>;
    npcs: Npcs;
    vendors: Map<number, Vendor & FromBuild>;
    trainers: Map<number, Trainer & FromBuild>;
    encounters: Map<number, Encounter & FromBuild>;
    itemHotfixes: Map<number, ItemHotfix & FromBuild>;
    loot: Loot;
    turnIns: TurnIns;
    objectives: Objectives;
    questPrerequisites: Map<number, Prerequisites & FromBuild>;
};

type Index = { products: Record<string, Record<string, Record<string, unknown>>> };
type File = { meta: { schemaVersion: number }; [collection: string]: unknown };

// Helpers ----------------------------------------------------------------------------------

const buildNumbers = (build: string) => build.split(".").map(Number);

function compareBuilds(a: string, b: string): number {
    const [x, y] = [buildNumbers(a), buildNumbers(b)];
    for (let i = 0; i < Math.max(x.length, y.length); i++) {
        if ((x[i] ?? 0) !== (y[i] ?? 0)) {
            return (x[i] ?? 0) - (y[i] ?? 0);
        }
    }
    return 0;
}

/** Adds `from`'s counts into `into`'s, returning it (or `from` when `into` has none). */
function addCounts(into: Counts | undefined, from: Counts | undefined): Counts | undefined {
    if (!into || !from) {
        return into ?? from;
    }
    for (const [key, count] of Object.entries(from)) {
        into[key] = (into[key] ?? 0) + count;
    }
    return into;
}

/** `into` with `from`'s counts added, nested one level deeper. */
function addNestedCounts(
    into: Record<string, Counts> | undefined,
    from: Record<string, Counts> | undefined,
): Record<string, Counts> | undefined {
    if (!into || !from) {
        return into ?? from;
    }
    for (const [key, counts] of Object.entries(from)) {
        into[key] = addCounts(into[key], counts) as Counts;
    }
    return into;
}

const add = (a: number | undefined, b: number | undefined) =>
    a === undefined && b === undefined ? undefined : (a ?? 0) + (b ?? 0);

/** `into`'s values with `from`'s not already in it appended. */
function union<T>(into: T[] | undefined, from: T[] | undefined): T[] | undefined {
    if (!into || !from) {
        return into ?? from;
    }
    const seen = new Set(into);
    for (const value of from) {
        if (!seen.has(value)) {
            seen.add(value);
            into.push(value);
        }
    }
    return into;
}

/** Each set of `from` joined to `into`'s by key. */
function unionByKey<T>(
    into: Record<string, T[]> | undefined,
    from: Record<string, T[]> | undefined,
): Record<string, T[]> | undefined {
    if (!into || !from) {
        return into ?? from;
    }
    for (const [key, values] of Object.entries(from)) {
        into[key] = union(into[key], values) as T[];
    }
    return into;
}

/** `into`'s keyed records with those only `from` has added (the newer's win: `into` is newer). */
function keepNewer<T>(into: Record<string, T> | undefined, from: Record<string, T> | undefined) {
    if (!into || !from) {
        return into ?? from;
    }
    for (const [key, value] of Object.entries(from)) {
        if (!(key in into)) {
            into[key] = value;
        }
    }
    return into;
}

/** One position per POSITION_YARDS square, the first (newest) of each. */
function spread<T extends Position | CombatPosition>(positions: T[] | undefined): T[] | undefined {
    if (!positions) {
        return undefined;
    }
    const seen = new Set<string>();
    return positions.filter((position) => {
        const [map, x, y] =
            "worldX" in position
                ? [position.instance, position.worldX, position.worldY]
                : [position.map ?? `ui${position.uiMap}`, position.x, position.y];
        const square = `${map}:${Math.floor(x / POSITION_YARDS)}:${Math.floor(y / POSITION_YARDS)}`;
        if (seen.has(square)) {
            return false;
        }
        seen.add(square);
        return true;
    });
}

const concat = <T>(a: T[] | undefined, b: T[] | undefined) => (a && b ? a.concat(b) : (a ?? b));

/** The later of two `YYYY-MM-DD` days. */
const later = (a: string, b: string) => (a >= b ? a : b);

/** Rounded half up to 4 decimals, as EG Link rounds its chances. */
const round4 = (value: number) => Math.round(value * 10000) / 10000;

/** Prices per standing, the newer's (`into`'s) first. */
function mergePrices(into: Priced, from: Priced) {
    into.costs = keepNewer(into.costs, from.costs);
    if (into.bartered && from.bartered) {
        for (const [rank, costs] of Object.entries(from.bartered)) {
            into.bartered[rank] = keepNewer(into.bartered[rank], costs) as Counts;
        }
    } else {
        into.bartered = into.bartered ?? from.bartered;
    }
}

/**
 * Merges a keyed collection over builds, newest first: a record a newer build holds is taken as
 * is with that build, then `merge(newer, older, olderBuild)` folds each older build's record into it.
 */
function collect<T, K extends string | number>(
    files: [string, File][],
    collection: string,
    key: (id: string) => K,
    merge?: (newer: T & FromBuild, older: T, olderBuild: string) => void,
): Map<K, T & FromBuild> {
    const merged = new Map<K, T & FromBuild>();
    for (const [build, file] of files) {
        for (const [id, record] of Object.entries((file[collection] ?? {}) as Record<string, T>)) {
            const at = key(id);
            const newer = merged.get(at);
            if (!newer) {
                merged.set(at, Object.assign(record as T & FromBuild, { build }));
            } else if (merge) {
                merge(newer, record, build);
            }
        }
    }
    return merged;
}

/** The same without the build, for records whose fields are all counts or sets. */
function collectPlain<T, K extends string | number>(
    files: [string, File][],
    collection: string,
    key: (id: string) => K,
    merge: (newer: T, older: T) => T,
): Map<K, T> {
    const merged = new Map<K, T>();
    for (const [, file] of files) {
        for (const [id, record] of Object.entries((file[collection] ?? {}) as Record<string, T>)) {
            const at = key(id);
            const newer = merged.get(at);
            merged.set(at, newer === undefined ? record : merge(newer, record));
        }
    }
    return merged;
}

const id = Number;

// Datasets ---------------------------------------------------------------------------------

function questScan(files: [string, File][]): QuestScan {
    const described = collect<ScannedQuest, number>(files, "described", id, (newer, older) => {
        newer.sources += older.sources;
        newer.factions = addCounts(newer.factions, older.factions) as ScannedQuest["factions"];
        newer.noDataFactions = addCounts(newer.noDataFactions, older.noDataFactions);
    });
    const noData = new Map<number, string>();
    for (const [build, file] of files) {
        for (const quest of (file.noData ?? []) as number[]) {
            if (!noData.has(quest)) {
                noData.set(quest, build);
            }
        }
    }
    const counts = (collection: string) =>
        collectPlain<Counts, number>(files, collection, id, (newer, older) => addCounts(newer, older) as Counts);
    return {
        described,
        noData,
        pushable: counts("pushable"),
        frequency: counts("frequency"),
        repeatable: collectPlain<number, number>(files, "repeatable", id, (newer, older) => newer + older),
    };
}

function mergeCombatLog(newer: CombatLog | undefined, older: CombatLog | undefined): CombatLog | undefined {
    if (!newer || !older) {
        return newer ?? older;
    }
    newer.name = newer.name ?? older.name;
    newer.entries = add(newer.entries, older.entries);
    newer.spawns = add(newer.spawns, older.spawns);
    newer.deaths = add(newer.deaths, older.deaths);
    newer.sources = add(newer.sources, older.sources);
    newer.levels = addCounts(newer.levels, older.levels);
    newer.maxHealth = unionByKey(newer.maxHealth, older.maxHealth);
    newer.maxPower = unionByKey(newer.maxPower, older.maxPower);
    if (newer.casts && older.casts) {
        for (const [spell, cast] of Object.entries(older.casts)) {
            const into = newer.casts[spell];
            if (!into) {
                newer.casts[spell] = cast;
                continue;
            }
            into.name = into.name ?? cast.name;
            into.starts = add(into.starts, cast.starts);
            into.successes = add(into.successes, cast.successes);
        }
    } else {
        newer.casts = newer.casts ?? older.casts;
    }
    if (newer.melee && older.melee) {
        for (const [level, melee] of Object.entries(older.melee)) {
            const into = newer.melee[level];
            if (!into) {
                newer.melee[level] = melee;
                continue;
            }
            into.hits += melee.hits;
            into.low = Math.min(into.low, melee.low);
            into.high = Math.max(into.high, melee.high);
        }
    } else {
        newer.melee = newer.melee ?? older.melee;
    }
    newer.positions = concat(newer.positions, older.positions);
    return newer;
}

function creatures(files: [string, File][]) {
    const merged = collect<Creature, number>(files, "creatures", id, (newer, older) => {
        newer.name = newer.name ?? older.name;
        newer.seen = add(newer.seen, older.seen);
        newer.deaths = add(newer.deaths, older.deaths);
        newer.sources = add(newer.sources, older.sources);
        newer.levels = addCounts(newer.levels, older.levels);
        newer.classifications = union(newer.classifications, older.classifications);
        newer.reactions = unionByKey(newer.reactions, older.reactions);
        newer.questBoss = newer.questBoss ?? older.questBoss;
        newer.positions = concat(newer.positions, older.positions);
        newer.xp = addNestedCounts(newer.xp, older.xp);
        if (newer.rep && older.rep) {
            for (const [race, factions] of Object.entries(older.rep)) {
                newer.rep[race] = addNestedCounts(newer.rep[race], factions) as Record<string, Counts>;
            }
        } else {
            newer.rep = newer.rep ?? older.rep;
        }
        newer.combatLog = mergeCombatLog(newer.combatLog, older.combatLog);
    });
    for (const creature of merged.values()) {
        creature.positions = spread(creature.positions);
        if (creature.combatLog) {
            creature.combatLog.positions = spread(creature.combatLog.positions);
        }
    }
    return merged;
}

function mergeInteracted(newer: Interacted, older: Interacted) {
    newer.side = newer.side ?? older.side;
    newer.levels = union(newer.levels, older.levels);
    newer.windows += older.windows;
    newer.interactions = union(newer.interactions, older.interactions) as string[];
    newer.options = keepNewer(newer.options, older.options);
    newer.offers = keepNewer(newer.offers, older.offers);
    newer.takes = keepNewer(newer.takes, older.takes);
    newer.lastSeen = later(newer.lastSeen, older.lastSeen);
    newer.positions = concat(newer.positions, older.positions) as Position[];
    newer.sources += older.sources;
}

function npcs(files: [string, File][]): Npcs {
    const interacted = (collection: string) => {
        const merged = collect<Interacted, number>(files, collection, id, mergeInteracted);
        for (const record of merged.values()) {
            record.positions = spread(record.positions) as Position[];
        }
        return merged;
    };
    const approached = collect<Approached, number>(files, "approached", id, (newer, older) => {
        newer.name = newer.name ?? older.name;
        newer.times += older.times;
        newer.positions = concat(newer.positions, older.positions) as Position[];
        newer.sources += older.sources;
    });
    for (const record of approached.values()) {
        record.positions = spread(record.positions) as Position[];
    }
    return {
        npcs: interacted("npcs"),
        objects: interacted("objects"),
        approached,
        hidden: collectPlain<Hidden, number>(files, "hidden", id, (newer, older) => {
            newer.takes = addCounts(newer.takes, older.takes);
            newer.offers = addCounts(newer.offers, older.offers);
            newer.sources += older.sources;
            return newer;
        }),
    };
}

function vendors(files: [string, File][]) {
    const merged = collect<Vendor, number>(files, "vendors", id, (newer, older, olderBuild) => {
        newer.lastSeen = later(newer.lastSeen, older.lastSeen);
        newer.visits += older.visits;
        newer.positions = concat(newer.positions, older.positions) as Position[];
        newer.sources += older.sources;
        newer.entries = newer.entries ?? {};
        for (const [key, entry] of Object.entries(older.entries ?? {})) {
            const into = newer.entries[key];
            if (!into) {
                newer.entries[key] = Object.assign(entry, { build: olderBuild });
                continue;
            }
            mergePrices(into, entry);
            into.sources += entry.sources;
        }
    });
    for (const vendor of merged.values()) {
        vendor.positions = spread(vendor.positions) as Position[];
        for (const entry of Object.values(vendor.entries ?? {})) {
            entry.build = entry.build ?? vendor.build;
        }
    }
    return merged;
}

function trainers(files: [string, File][]) {
    const merged = collect<Trainer, number>(files, "trainers", id, (newer, older, olderBuild) => {
        newer.lastSeen = later(newer.lastSeen, older.lastSeen);
        newer.positions = concat(newer.positions, older.positions) as Position[];
        newer.sources += older.sources;
        for (const [spell, service] of Object.entries(older.services)) {
            const into = newer.services[spell];
            if (!into) {
                newer.services[spell] = Object.assign(service, {
                    build: olderBuild,
                    costBuilds: priceBuilds(service, olderBuild),
                });
                continue;
            }
            // (a service without costBuilds yet is the newest build's record, the trainer's)
            into.costBuilds = into.costBuilds ?? priceBuilds(into, newer.build);
            for (const standing of Object.keys(service.costs ?? {})) {
                if (!(standing in (into.costs ?? {}))) {
                    into.costBuilds[standing] = olderBuild;
                }
            }
            if (into.level === 0) {
                into.level = service.level;
            }
            mergePrices(into, service);
            into.sources += service.sources;
        }
    });
    for (const trainer of merged.values()) {
        trainer.positions = spread(trainer.positions) as Position[];
        for (const service of Object.values(trainer.services)) {
            service.build = service.build ?? trainer.build;
            service.costBuilds = service.costBuilds ?? priceBuilds(service, service.build);
        }
    }
    return merged;
}

/** Each standing of a build's prices, that build. */
function priceBuilds(priced: Priced, build: string) {
    return Object.fromEntries(Object.keys(priced.costs ?? {}).map((standing) => [standing, build]));
}

function encounters(files: [string, File][]) {
    const merged = collect<Encounter, number>(files, "encounters", id, (newer, older) => {
        newer.pulls += older.pulls;
        newer.kills += older.kills;
        newer.runs += older.runs;
        newer.entries += older.entries;
        newer.sources += older.sources;
        newer.difficulties = addCounts(newer.difficulties, older.difficulties) as Counts;
        newer.sameRun = addCounts(newer.sameRun, older.sameRun);
        newer.bosses = union(newer.bosses, older.bosses);
        newer.positions = concat(newer.positions, older.positions);
    });
    for (const encounter of merged.values()) {
        encounter.positions = spread(encounter.positions);
    }
    return merged;
}

function mergeLootItems(newer: Record<string, LootItem> | undefined, older: Record<string, LootItem> | undefined) {
    if (!newer || !older) {
        return newer ?? older;
    }
    for (const [item, drop] of Object.entries(older)) {
        const into = newer[item];
        if (!into) {
            newer[item] = drop;
            continue;
        }
        into.drops += drop.drops;
        into.quantity += drop.quantity;
        into.shared = add(into.shared, drop.shared);
        if (typeof into.quest !== "number" && drop.quest !== undefined) {
            into.quest = drop.quest;
        }
        if (drop.players) {
            into.players = { ...drop.players, ...into.players };
        }
    }
    return newer;
}

function loot(files: [string, File][]): Loot {
    // Who saw each item of a key, by build, before the builds' counts are summed.
    for (const [build, file] of files) {
        for (const collection of ["sources", "rolls"]) {
            const records = Object.values((file[collection] ?? {}) as Record<string, LootSource | LootRoll>);
            for (const record of records) {
                for (const item of Object.values(record.items ?? {})) {
                    item.players = { [build]: record.sources };
                }
            }
        }
    }
    const sources = collect<LootSource, string>(files, "sources", String, (newer, older) => {
        newer.windows += older.windows;
        newer.sources += older.sources;
        newer.coins = add(newer.coins, older.coins);
        newer.copper = add(newer.copper, older.copper);
        newer.copperWindows = add(newer.copperWindows, older.copperWindows);
        newer.items = mergeLootItems(newer.items, older.items);
        newer.currencies = mergeLootItems(newer.currencies, older.currencies);
        newer.positions = concat(newer.positions, older.positions);
        if (newer.quests && older.quests) {
            for (const [quest, counted] of Object.entries(older.quests)) {
                const into = newer.quests[quest];
                if (!into) {
                    newer.quests[quest] = counted;
                    continue;
                }
                into.windows += counted.windows;
                into.sources += counted.sources;
                into.items = mergeLootItems(into.items, counted.items);
            }
        } else {
            newer.quests = newer.quests ?? older.quests;
        }
    });
    for (const source of sources.values()) {
        source.positions = spread(source.positions);
    }
    const kills = collect<LootKills, string>(files, "kills", String, (newer, older) => {
        newer.deaths += older.deaths;
        newer.empty += older.empty;
        newer.unknown += older.unknown;
        newer.sources += older.sources;
        newer.levels = addCounts(newer.levels, older.levels) as Counts;
        if (newer.quests && older.quests) {
            for (const [quest, counted] of Object.entries(older.quests)) {
                const into = newer.quests[quest];
                if (!into) {
                    newer.quests[quest] = counted;
                    continue;
                }
                into.deaths += counted.deaths;
                into.empty += counted.empty;
                into.unknown += counted.unknown;
                into.sources += counted.sources;
            }
        } else {
            newer.quests = newer.quests ?? older.quests;
        }
    });
    const rolls = collect<LootRoll, string>(files, "rolls", String, (newer, older) => {
        newer.kills += older.kills;
        newer.unconfirmed += older.unconfirmed;
        newer.sources += older.sources;
        newer.names = keepNewer(newer.names, older.names) as Record<string, string>;
        newer.items = mergeLootItems(newer.items as Record<string, LootItem>, older.items as Record<string, LootItem>);
    });
    const merged = { sources, kills, rolls };
    lootChances(merged);
    return merged;
}

type Kills = { deaths: number; empty: number; unknown: number };

/** The share of corpses with loot and the looked deaths behind it, when there are any (and `least`). */
function corpseShare(kills: Kills | undefined, least = 1): { share: number; looked: number } | undefined {
    const looked = kills ? kills.deaths - kills.unknown : 0;
    if (!kills || looked < least || looked <= 0) {
        return undefined;
    }
    return { share: (kills.deaths - kills.empty - kills.unknown) / looked, looked };
}

function setChances(items: Record<string, LootItem> | undefined, windows: number, share: number) {
    for (const item of Object.values(items ?? {})) {
        item.chance = windows > 0 ? round4((share * item.drops) / windows) : 0;
    }
}

/**
 * Works every loot chance out again from its counts, as DATASETS.md defines it: the expected
 * number of the item per kill, the share of corpses with loot ((deaths - empty - unknown) /
 * (deaths - unknown), from `kills` under the same key) times drops / windows, rounded half up to 4
 * decimals; drops / windows for a source with no kill count (nodes, chests, skinning, containers).
 * A `|group` key's share comes from the same key without `|group` (its count for the quest, under
 * `quests`, else its whole count), each only with GROUP_SHARE_DEATHS looked deaths. Under `quests`,
 * a key without `|group` takes that quest's own corpses. A roll's chance is drops / (kills +
 * unconfirmed). Sets `lookedDeaths` where a kill count was used, so callers can ask for enough.
 */
export function lootChances(loot: Loot) {
    const GROUP = "|group";
    for (const [key, source] of loot.sources) {
        const group = key.endsWith(GROUP);
        const kills = loot.kills.get(group ? key.slice(0, -GROUP.length) : key);
        const whole = corpseShare(kills, group ? GROUP_SHARE_DEATHS : 1);
        source.lookedDeaths = whole?.looked;
        setChances(source.items, source.windows, whole?.share ?? 1);
        setChances(source.currencies, source.windows, whole?.share ?? 1);
        for (const [quest, counted] of Object.entries(source.quests ?? {})) {
            const own = kills?.quests?.[quest];
            const share = group ? (corpseShare(own, GROUP_SHARE_DEATHS) ?? whole) : corpseShare(own);
            counted.lookedDeaths = share?.looked;
            setChances(counted.items, counted.windows, share?.share ?? 1);
        }
    }
    for (const roll of loot.rolls.values()) {
        const kills = roll.kills + roll.unconfirmed;
        for (const item of Object.values(roll.items ?? {})) {
            item.chance = kills > 0 ? round4(item.drops / kills) : 0;
        }
    }
}

function objectives(files: [string, File][]): Objectives {
    const quests = collectPlain<Record<string, ObjectiveProgress>, number>(files, "quests", id, (newer, older) => {
        for (const [objective, progress] of Object.entries(older)) {
            const into = newer[objective];
            if (!into) {
                newer[objective] = progress;
                continue;
            }
            into.gains += progress.gains;
            into.sources += progress.sources;
            into.positions = concat(into.positions, progress.positions);
        }
        return newer;
    });
    for (const quest of quests.values()) {
        for (const progress of Object.values(quest)) {
            progress.positions = spread(progress.positions);
        }
    }
    type Completed = { times: number; positions?: Position[]; sources: number };
    const completed = collectPlain<Completed, number>(files, "completed", id, (newer, older) => {
        newer.times += older.times;
        newer.sources += older.sources;
        newer.positions = concat(newer.positions, older.positions);
        return newer;
    });
    for (const record of completed.values()) {
        record.positions = spread(record.positions);
    }
    type Gossip = Record<string, { soon?: number; before?: number; sources: number }>;
    return {
        quests,
        completed,
        failed: collectPlain<{ times: number; sources: number }, number>(files, "failed", id, (newer, older) => {
            newer.times += older.times;
            newer.sources += older.sources;
            return newer;
        }),
        gossip: collectPlain<Gossip, number>(files, "gossip", id, (newer, older) => {
            for (const [choice, counted] of Object.entries(older)) {
                const into = newer[choice];
                if (!into) {
                    newer[choice] = counted;
                    continue;
                }
                into.soon = add(into.soon, counted.soon);
                into.before = add(into.before, counted.before);
                into.sources += counted.sources;
            }
            return newer;
        }),
    };
}

/** Each distinct turn-in once over builds, its `sources` added. */
function mergeTurnIns(newer: TurnIn[], older: TurnIn[]): TurnIn[] {
    const distinct = (turnIn: TurnIn) => JSON.stringify({ ...turnIn, sources: 0 });
    const byKey = new Map(newer.map((turnIn) => [distinct(turnIn), turnIn]));
    for (const turnIn of older) {
        const into = byKey.get(distinct(turnIn));
        if (into) {
            into.sources += turnIn.sources;
        } else {
            byKey.set(distinct(turnIn), turnIn);
            newer.push(turnIn);
        }
    }
    return newer;
}

// Loading ----------------------------------------------------------------------------------

const rawUrl = (file: string) => `https://raw.githubusercontent.com/${REPOSITORY}/${EGLINK_COMMIT}/data/${file}`;

async function readJson<T>(at: string, file: string, refresh: boolean): Promise<T> {
    return JSON.parse(new TextDecoder().decode(await cached(at, rawUrl(file), refresh))) as T;
}

/**
 * EG Link at EGLINK_COMMIT, every wowf build but BETA_EVENT_BUILD merged (see the header),
 * downloaded into `<repoRoot>/tools/.cache/eglink/<commit>/` (again when `refresh`).
 */
export async function loadEgLink(repoRoot: string, refresh: boolean): Promise<EgLink> {
    const cacheDir = path.join(repoRoot, CACHE, EGLINK_COMMIT);
    const index = await readJson<Index>(path.join(cacheDir, "index.json"), "index.json", refresh);
    const product = index.products[PRODUCT];
    if (!product) {
        throw new Error(`EG Link has no ${PRODUCT} builds at ${EGLINK_COMMIT}`);
    }
    const builds = Object.keys(product).filter((build) => build !== BETA_EVENT_BUILD).sort(compareBuilds);

    // Every file needed, downloaded DOWNLOADS_AT_ONCE at a time; then read dataset by dataset.
    const wanted = builds.flatMap((build) =>
        DATASETS.filter((dataset) => product[build][dataset]).map((dataset) => ({ build, dataset })),
    );
    const at = (build: string, dataset: Dataset) => path.join(cacheDir, build, `${dataset}.json`);
    let next = 0;
    await Promise.all(
        Array.from({ length: DOWNLOADS_AT_ONCE }, async () => {
            while (next < wanted.length) {
                const { build, dataset } = wanted[next++];
                await cached(at(build, dataset), rawUrl(`${PRODUCT}/${build}/${dataset}.json`), refresh);
            }
        }),
    );
    /** A dataset's files, newest build first. */
    const read = async (dataset: Dataset): Promise<[string, File][]> => {
        const files: [string, File][] = [];
        for (const build of builds.toReversed()) {
            if (!product[build][dataset]) {
                continue;
            }
            const file = await readJson<File>(at(build, dataset), `${PRODUCT}/${build}/${dataset}.json`, false);
            if (file.meta.schemaVersion !== SCHEMA_VERSION || (dataset === "loot" && file.format !== LOOT_FORMAT)) {
                throw new Error(
                    `EG Link's ${build} ${dataset} has another shape (schemaVersion ${file.meta.schemaVersion}, format ${file.format}): check DATASETS.md against tools/eglink.ts`,
                );
            }
            files.push([build, file]);
        }
        return files;
    };

    const prerequisites = collect<Prerequisites, number>(
        await read("quest_prerequisites"),
        "quests",
        id,
        (newer, older) => {
            const done = new Set(older.before);
            newer.before = newer.before.filter((quest) => done.has(quest));
            newer.characters += older.characters;
            newer.members += older.members;
        },
    );
    const turnIns = await read("turn_ins");
    return {
        builds,
        quests: collect<Quest, number>(await read("quests.enUS"), "quests", id),
        questScan: questScan(await read("quest_scan")),
        creatureDetails: collect<CreatureDetails, number>(await read("creature_details.enUS"), "creatures", id),
        creatures: creatures(await read("creatures")),
        objectDetails: collect<ObjectDetails, number>(await read("object_details.enUS"), "objects", id),
        npcs: npcs(await read("npcs")),
        vendors: vendors(await read("vendors")),
        trainers: trainers(await read("trainers")),
        encounters: encounters(await read("encounters")),
        itemHotfixes: collect<ItemHotfix, number>(await read("item_hotfixes.enUS"), "items", id),
        loot: loot(await read("loot")),
        turnIns: {
            quests: collectPlain<TurnIn[], number>(turnIns, "quests", id, mergeTurnIns),
            withLegacy: collectPlain<TurnIn[], number>(turnIns, "withLegacy", id, mergeTurnIns),
        },
        objectives: objectives(await read("objectives")),
        questPrerequisites: prerequisites,
    };
}

/** A loot source's key read: what was looted and how. */
export type LootKey = {
    /** npc, object, fishing (`id` a uiMap) or item (a container). */
    kind: "npc" | "object" | "fishing" | "item";
    id: number;
    /** The spell it was opened with (skinning, pick pocket, a node's). */
    spell?: number;
    /** The creature was tied to one of the character's active quests. */
    quest: boolean;
    group: boolean;
    /** A Legacy talent that was on (`bountifulHarvest`, `luremaster`), with its rank. */
    talent?: { name: string; rank: number };
};

export function lootKey(key: string): LootKey {
    const [first, ...parts] = key.split("|");
    const [kind, value] = first.split(":");
    if (kind !== "npc" && kind !== "object" && kind !== "fishing" && kind !== "item") {
        throw new Error(`EG Link loot key ${key}: unknown kind`);
    }
    const read: LootKey = { kind, id: Number(value), quest: false, group: false };
    for (const part of parts) {
        const [name, rank] = part.split(":");
        if (name === "spell") {
            read.spell = Number(rank);
        } else if (name === "quest") {
            read.quest = true;
        } else if (name === "group") {
            read.group = true;
        } else {
            read.talent = { name, rank: Number(rank) };
        }
    }
    return read;
}

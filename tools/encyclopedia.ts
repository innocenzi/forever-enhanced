// Generates encyclopedia/*.lua, the files of the load-on-demand addon
// ForeverEnhancedEncyclopedia: the NPCs, quests, objects and spells of
// `interface.encyclopedia`, and the items' relations to them. They fill the feature's Data through the addon's
// global (they don't share its namespace), once it loads them (database.lua).
//
// Item IDs are the Forever client's: those of ItemSparse, plus those of Item that QuestieDB
// knows (the client fetches them from the server: QuestieDB's live traces saw them drop).
// Everything else comes from QuestieDB's Forever data (github.com/Questie/QuestieDB, pinned
// at QUESTIEDB_COMMIT, downloaded once into tools/.cache/questiedb/): its own export
// (tools/export-forever.lua --include-authored) merges its entity tables, then
// tools/encyclopedia/dump.lua reads them with its zone support data and its frFR
// lookups (l10n/Forever, traces merged on top) and writes them as JSON. QuestieDB's
// code only runs in our Lua interpreter, never the binaries it bundles: LUA51 in .env (a
// path, relative to the repo root), else `lua` on the PATH, and never one inside its tree.
// Lua 5.2+ runs it through tools/encyclopedia/compat51.lua.
//
// QuestieDB keys spawns by AreaID, with coordinates on the map its zone support
// assigns that area (areaIdToUiMapId), else on its parent area's. Forever has no
// dungeon maps: a dungeon's NPCs and objects are placed at its entrances, and their
// `dungeon` field (a quest's too) names the dungeon's AreaID. Coordinates
// QuestieDB doesn't vouch for are left out: entrances its audit left unconverted, and
// its synthetic continent and world areas. A quest's tags come from its zone (a dungeon,
// raid or battleground, by the instance type of the dungeon's Map), `pvp` also from
// Wowhead's quest list (its type 41: a battleground's turn-ins in cities, world PvP),
// `elite` from CMaNGOS's quest type (quest_template.Type 1, of the quest it names the same)
// and `repeatable` from QuestieDB's specialFlags (bit 0). The items its objectives need are
// QuestieDB's, which doesn't say how many: the count is CMaNGOS's (ReqItemCount, of the
// quest it names the same, for an item it asks for too), so Forever's own quests have none.
// A quest QuestieDB files under a category (its zoneOrSort negative: a class, a profession,
// a holiday) names it (SORTS, from the client's QuestSort), its zone then being its first
// placed starter's (else ender's). A few it files under a zone are a category's by their
// name (CATEGORY_BY_NAME: the cloth donations, Reputation's; the Darkmoon Faire's coupon),
// and keep that zone.
// What a quest asks of the character comes from QuestieDB too: the races it is for (only
// when some, not all, of a faction's), the quests it excludes (exclusiveTo), the quest
// it is a breadcrumb for, the profession skill, the reputation (at least, below) and the
// maximum level it needs.
//
// Entries nothing ties to the game world are left out: NPCs and objects with no spawn,
// quest, drop, sale or content (totems, spell visuals, placeholders, doodads), quests
// with neither a starter nor an ender (unused and not yet implemented ones), quests the
// game retired (RETIRED_QUEST_TEXT), and the IDs they and anything else name nothing for
// in every list.
//
// Every client item has a record: its name and quality from ItemSparse (else QuestieDB's
// name and CMaNGOS's quality, when CMaNGOS names it the same), its French name from
// ItemSparse in frFR (else QuestieDB's frFR lookup). All but the items no player gets, when
// nothing here relates them to anything (their page would hold their name alone):
//   - those the game no longer has (ItemSparse's deprecated flag: beta's spell books and
//     class gear, test gear), left out before the spells are collected, so that they teach
//     none: a spell only they teach (a test mount's) goes with them;
//   - the test items the game tags "PTR Only" (ItemNameDescription: the enchants its test
//     realms' vendors sell);
//   - those named as only unused ones are (UNUSED_ITEM_NAMES: the weapons NPCs hold, test
//     gear, placeholders), which no flag tells apart.
//
// CMaNGOS's Classic database (tools/cmangos.ts) adds what Forever's data lacks, joined by
// ID, Classic values to check in game: drop chances (encyclopedia/loot.ts) on the pairs QuestieDB lists, the NPCs
// dropping an item QuestieDB lists none for (its loot tables, references followed: raid
// bosses' shared loot, cloth; only items and NPCs it names as Forever does), where
// items are fished (its fishing loot, by AreaID) and how likely (else only that they are,
// for those QuestieDB's traces saw fished; Wowhead's Forever counts first, see below),
// creature type, family, display (when Forever's CreatureDisplayInfo has it) and health
// (only when CMaNGOS's levels are Forever's), and an object's type and the skill its lock
// asks (Forever's Lock and LockType). Placeholder NPCs (triggers, kill credits) and
// objects with nothing but a position (scenery) are left out; a spell focus object names
// its focus (FOCI: its name and the professions, by their Apprentice spell, whose recipes
// need it). A French name is written only where it differs from the English one.
//
// The Dungeon Journal addon's boss loot (tools/dungeonjournal.ts: one pinned release, only
// which boss drops which item) adds the NPCs it lists an item under to those above: Forever's
// own dungeon loot, kept by hand and checked in game. No chance comes with it.
//
// Spells (encyclopedia/spells.ts): those a player learns from Forever's SkillLineAbility,
// unnamed (the client names them at run time), with their skill line (SKILLS, its French
// name in NAMES), classes, level, the trainers teaching them and their cost (CMaNGOS's
// npc_trainer, through Classic Era's client's teaching spells, CLASSIC_ERA_BUILD), the
// items teaching them (Forever's ItemEffect), the quests rewarding them (Wowhead's quest
// pages, see below, else CMaNGOS's quest_template), and a recipe's product and reagents.
// Items, NPCs and quests link back (createdBy, teaches, reagentFor, rewardSpells); items
// also name the quests whose objectives need them (requiredFor), and quests the quests
// they open (unlocks: those listing them as previous or previousAny, and their next), for
// quest chains.
//
// Wowhead's Forever pages, read beforehand into the committed dataset tools/data/wowhead
// (tools/wowhead/dataset.ts; `bun run wowhead fished`, with Wowhead's permission), give
// where items are fished on Forever itself: for an item whose page has a "Fished in" tab, its
// zones (AreaIDs) and chances (catches of it out of catches there) replace CMaNGOS's (the run
// says how many came from each). NPC pages (`bun run wowhead faces`) give the models of NPCs
// CMaNGOS doesn't know (Forever's own) or whose CMaNGOS model Forever lacks: an NPC's
// display is CMaNGOS's, else Wowhead's, when Forever's CreatureDisplayInfo has it. Its quest
// list and quest pages (`bun run wowhead quests`) give Forever's own quest rewards, which
// differ from Classic's here and there: a quest the list has takes its item rewards from
// it (those given and those to choose from) in place of QuestieDB's, and a quest whose
// page lists a spell CMaNGOS doesn't reward it with its reward spells from that page
// (encyclopedia/spells.ts).
//
//   bun run encyclopedia                     latest Forever (wowf) build
//   bun run encyclopedia --build 1.60.1.71139
//   bun run encyclopedia --refresh           download again instead of using tools/.cache
//                                            (Classic Era's build stays CLASSIC_ERA_BUILD)

import { existsSync, realpathSync } from "node:fs";
import { mkdir, readFile, rename, rm, stat, writeFile } from "node:fs/promises";
import path from "node:path";
import { CMANGOS_COMMIT, dump as cmangosDump, sqlTables } from "./cmangos";
import { DUNGEONJOURNAL_VERSION, type JournalBoss, journalBosses } from "./dungeonjournal";
import { type Counts, count, listOf, sorted } from "./encyclopedia/lists";
import { Loot, percent } from "./encyclopedia/loot";
import {
    CLASSIC_ERA_BUILD,
    collectSpells,
    type SpellRows,
    type Spells,
    type SpellTables,
    usualCost,
} from "./encyclopedia/spells";
import { buildArgument, cached, integer, latestBuild, parseCsv, type Row, table } from "./wago";
import {
    foundPages,
    loadDataset,
    rewardItems,
    chance as wowheadChance,
    type Row as WowheadRow,
} from "./wowhead/dataset";

export const QUESTIEDB_COMMIT = "0288caa3f15f8639540d5d90ffe90db25d350033";

const OUTPUT = "encyclopedia";
const CACHE = "tools/.cache/encyclopedia";
export const QUESTIEDB_CACHE = "tools/.cache/questiedb";

// At most this many points per map and entry, spread out.
const MAX_POINTS = 8;

// An item dropped by more NPCs than this is a world drop: listing them helps no one, and
// they would be most of the drop lists (Aquamarine alone drops from well over a thousand).
// Its droppedBy is WORLD_DROP instead, and no NPC lists it in its drops.
const WORLD_DROP_NPCS = 100;
const WORLD_DROP = "*";

// The fishing bobber: QuestieDB's traces list it among an item's objectDrops when the item
// was fished, without saying where. Such an item CMaNGOS doesn't place (Forever's own) is
// fished somewhere: FISHED_SOMEWHERE in its fishedIn. Only a marker: no item is in it.
const FISHING_BOBBER = 35591;
const FISHED_SOMEWHERE = "?";

// ItemNameDescription's text for the items of test realms (the line under their name).
const PTR_ONLY = "PTR Only";

// ItemSparse.Flags_0: the item no longer exists in the game.
const ITEM_FLAG_DEPRECATED = 0x10;

// Names only items no player gets have, the deprecated flag missing on most: the weapons
// NPCs hold ("Monster - Sword, Short Basic"), test gear ("Level 60 Test Gear Leather -
// Rogue 2"), placeholders ("[PH] Shining Dawn Gauntlets"), leftovers ("Unused Feathered
// Gauntlets", "Head of Instructor Razuvious DEP"). Real items match some ("High Test
// Eternium Fishing Line"): one is left out only when nothing relates it to anything.
const UNUSED_ITEM_NAMES = [
    /^(OLD)?Monster - /,
    /\btest\b/i,
    /dep[rt]ecated/i,
    /^OLD|\b(OLD|DEP)\b|\(old\)/,
    /\bunused\b/i,
    /\bPH\b/,
    /\b(DND|DNT|DNR)\b/,
    /\bDebug\b/i,
    /\bQA\b/,
];
const isUnusedItemName = (name: string) => UNUSED_ITEM_NAMES.some((pattern) => pattern.test(name));

// UiMap.Type of the maps spawns are on: zones (cities included) and orphans
// (battlegrounds). QuestieDB's synthetic areas on continents and the world (10073, 10074,
// 10089) are unresolved, by its own coordinate audit (docs/forever-coordinate-audit.md).
const ZONE_MAP_TYPES = new Set([3, 6]);

// Dungeons whose entrances QuestieDB's audit left in a later expansion's coordinates
// ("Forever placement unverified"): Darkmoon Faire Island, Bizmo's Brawlpub, and
// Stratholme's Gauntlet.
export const UNVERIFIED_ENTRANCES = new Set([5861, 6618, 10001]);

// CMaNGOS gameobject_template types.
const OBJECT_CHEST = 3;
const OBJECT_SPELL_FOCUS = 8;
const OBJECT_FISHING_HOLE = 25;
// The types whose data1 is their loot: chests (herbs and ore included) and fishing holes.
const LOOT_OBJECT_TYPES = new Set([OBJECT_CHEST, OBJECT_FISHING_HOLE]);
// Objects players use, kept even with nothing else to show: spell foci a profession's
// recipes need (cooking fires, anvils, forges; data0 is their SpellFocusObject),
// mailboxes, meeting stones.
const SERVICE_OBJECT_TYPES = new Set([OBJECT_SPELL_FOCUS, 19, 23]);

// Placeholder NPCs (triggers, kill credits, event generators), left out unless they start
// or end a quest: CMaNGOS's invisible trigger display (11686: its NPCs here are all
// triggers and quest doodads, at QUESTIEDB_COMMIT) or invisible flag (ExtraFlags 0x80),
// else a name only placeholders have. Not "Dummy" (training dummies are real), nor the
// not-selectable flag (ambient birds, statues, Nefarian), nor displays 7804 and 13069
// (towers, crystals).
const INVISIBLE_DISPLAYS = new Set([11686]);
const EXTRA_FLAG_INVISIBLE = 0x80;
const PLACEHOLDER_NAMES = [
    /^(Unknown|Credit)$/,
    /\bTrigger\b/i,
    /\b(DND|DNT|DNR)\b/,
    /\[[^\]]*\]/,
    /<(TXT|NYI)>/,
    /\bKill ?Credit\b|\bCredit Marker\b/i,
    /\bInvisible\b/i,
    /\bQuest Doodad\b/i,
    /\b(Event|Monster) Generator\b/i,
    /\bDebug\b/i,
    /\(Only GM can see it\)/i,
];
const isPlaceholder = (name: string) => PLACEHOLDER_NAMES.some((pattern) => pattern.test(name));

// SkillLine.CategoryID of professions (11) and secondary skills (9: Cooking, First Aid,
// Fishing); SpellEffect.Effect teaching a skill line (EffectMiscValue_0), at a step
// (EffectBasePointsF: 1 Apprentice).
const PROFESSION_CATEGORIES = new Set([9, 11]);
const EFFECT_SKILL = 118;

// The gameobject_template field holding an object's Lock ID, by type: doors and buttons,
// quest givers, chests, goobers.
const LOCK_FIELD = new Map([
    [0, "data1"],
    [1, "data1"],
    [2, "data0"],
    [OBJECT_CHEST, "data0"],
    [10, "data0"],
]);

// A Lock's requirements: Type_<n>, _Index_<n> and Skill_<n>, for n below LOCK_SLOTS.
const LOCK_SLOTS = 8;
// Lock.Type_<n> of a skill requirement: Lock._Index_<n> is then a LockType, Skill_<n> its rank.
const LOCK_KEY_SKILL = 2;
// LockType IDs -> their name in Forever's LockType (checked) and the skill written.
const LOCK_SKILLS = new Map([
    [1, { lockType: "Pick Lock", skill: "lockpicking" }],
    [2, { lockType: "Herbalism", skill: "herbalism" }],
    [3, { lockType: "Mining", skill: "mining" }],
    [19, { lockType: "Fishing", skill: "fishing" }],
]);

// Map.InstanceType.
const INSTANCE_PARTY = 1;
const INSTANCE_RAID = 2;
const INSTANCE_PVP = 3;

// QuestieDB's zoneOrSort for battleground quests.
const SORT_BATTLEGROUNDS = -25;
// The `type` of PvP quests in Wowhead's quest list (QuestInfo 41).
const WOWHEAD_TYPE_PVP = 41;

// QuestSort IDs.
const SORT_DARKMOON_FAIRE = 364;
const SORT_REPUTATION = 367;
// The quests of a category that every source files under the zone they are given in, by
// name, nothing else telling them apart: the cloth donations for a city's reputation
// (Forever's own cities' too) and the Darkmoon Faire's coupon. The Quests tab leaves a
// category's quests out by its kind (quests/catalog.lua's KIND_SORTS).
const CATEGORY_BY_NAME = new Map<string, number>([
    ["A Donation of Wool", SORT_REPUTATION],
    ["A Donation of Silk", SORT_REPUTATION],
    ["A Donation of Mageweave", SORT_REPUTATION],
    ["A Donation of Runecloth", SORT_REPUTATION],
    ["Additional Runecloth", SORT_REPUTATION],
    ["The Darkmoon Faire", SORT_DARKMOON_FAIRE],
]);

// CMaNGOS quest_template.Type of elite quests (QuestInfo 1).
const QUEST_TYPE_ELITE = 1;
// QuestieDB's specialFlags bit of repeatable quests.
const SPECIAL_FLAG_REPEATABLE = 1;
// What the game gives as the objectives of a quest it retired, the only thing telling one
// apart: no source flags them (Season of Discovery's Hinterlands and Feralas missions).
const RETIRED_QUEST_TEXT = "This quest is no longer available within the game.";

// requiredRaces bits (QuestieDB's raceMaskById; Forever's Skyborne on bits 32 and 33).
const ALLIANCE_RACES = [1n, 4n, 8n, 64n, 1024n, 2097152n, 16777216n, 1n << 32n].reduce((a, b) => a | b);
const HORDE_RACES = [2n, 16n, 32n, 128n, 256n, 512n, 33554432n, 1n << 33n].reduce((a, b) => a | b);
// The races Forever's players are, by faction (its quests' usual masks: 4294967373 and 8589934770).
const FOREVER_ALLIANCE_RACES = [1n, 4n, 8n, 64n, 1n << 32n].reduce((a, b) => a | b);
const FOREVER_HORDE_RACES = [2n, 16n, 32n, 128n, 1n << 33n].reduce((a, b) => a | b);

// Inputs --------------------------------------------------------------------------------

type Point = [number, number];
type Spawns = Record<string, Point[]>;

type Npc = {
    name?: string;
    subName?: string;
    minLevel?: number;
    maxLevel?: number;
    rank?: number;
    spawns?: Spawns;
    zone?: number;
    questStarts?: number[];
    questEnds?: number[];
    friendlyTo?: string;
    npcFlags?: number;
};

type GameObject = {
    name?: string;
    questStarts?: number[];
    questEnds?: number[];
    spawns?: Spawns;
    zone?: number;
};

type Item = {
    name?: string;
    npcDrops?: number[];
    objectDrops?: number[];
    itemDrops?: number[];
    startQuest?: number;
    questRewards?: number[];
    vendors?: number[];
};

type Quest = {
    name?: string;
    startNpcs?: number[];
    startObjects?: number[];
    startItems?: number[];
    endNpcs?: number[];
    endObjects?: number[];
    requiredLevel?: number;
    level?: number;
    requiredRaces?: string;
    /** The classes (bit classID - 1) it is for; 0 or none for every class. */
    requiredClasses?: number;
    objectivesText?: string[];
    objectiveItems?: number[];
    /**
     * Negative IDs are ignored: QuestieDB negates the other quest of a choice, which
     * exclusiveTo already names (The Completed Orb of Dar'Orahil: -4962 beside exclusiveTo
     * 4963; read as "not done", both orbs would be closed to everyone).
     */
    preQuestGroup?: number[];
    preQuestSingle?: number[];
    zoneOrSort?: number;
    nextQuestInChain?: number;
    /** The quests of which one taken or done closes this one. */
    exclusiveTo?: number[];
    /** [skillLine, rank]. */
    requiredSkill?: [number, number];
    /** [factionID, points]: at least that much reputation. */
    requiredMinRep?: [number, number];
    /** [factionID, points]: less reputation than that. */
    requiredMaxRep?: [number, number];
    /** Bit 0: repeatable. */
    specialFlags?: number;
    breadcrumbForQuestId?: number;
    requiredMaxLevel?: number;
};

type Dungeon = { alternatives?: number[]; entrances: [number, number, number][] };

/** QuestieDB's merged Forever data, as tools/encyclopedia/dump.lua writes it. */
type Dump = {
    npcs: Record<string, Npc>;
    objects: Record<string, GameObject>;
    items: Record<string, Item>;
    quests: Record<string, Quest>;
    zones: {
        areaToUiMap: Record<string, number>;
        areaToUiMapOverride: Record<string, number>;
        subZoneToParent: Record<string, number>;
        subZoneToParentOverride: Record<string, number>;
        dungeons: Record<string, Dungeon>;
    };
    frFR: {
        npcs: Record<string, { name?: string; subName?: string }>;
        quests: Record<string, { name?: string; objectivesText?: string[] }>;
        objects: Record<string, { name?: string }>;
        items: Record<string, { name?: string }>;
    };
};

/** The client's DB2 tables, as CSV (but those spells.ts reads too, parsed), and Classic Era's teaching spells. */
type Tables = SpellTables & {
    item: string;
    itemSparse: string;
    itemSparseFrFR: string;
    itemNameDescription: string;
    creatureDisplayInfo: string;
    lock: string;
    lockType: string;
    spellFocusObject: string;
    spellFocusObjectFrFR: string;
    questSort: string;
    questSortFrFR: string;
    spellCastingRequirements: string;
    uiMap: string;
    uiMapAssignment: string;
    areaTable: string;
    map: string;
};

function entries<T>(record: Record<string, T>): [number, T][] {
    return Object.entries(record)
        .map(([id, value]): [number, T] => [Number(id), value])
        .sort((a, b) => a[0] - b[0]);
}

// CMaNGOS -------------------------------------------------------------------------------

const CMANGOS_TABLES = [
    "creature_template",
    "gameobject_template",
    "item_template",
    "creature_loot_template",
    "gameobject_loot_template",
    "item_loot_template",
    "fishing_loot_template",
    "reference_loot_template",
    "npc_trainer",
    "npc_trainer_template",
    "quest_template",
] as const;

/** What CMaNGOS knows of the creatures, game objects, items and loot, by their IDs. */
class Cmangos {
    readonly creatures: Map<number, Row>;
    readonly gameobjects: Map<number, Row>;
    readonly items: Map<number, Row>;
    readonly quests: Map<number, Row>;
    /** What trainers teach and quests reward (encyclopedia/spells.ts). */
    readonly spellRows: SpellRows;
    private readonly loot: Loot;

    constructor(sql: string) {
        const tables = sqlTables(sql, CMANGOS_TABLES);
        this.creatures = new Map(tables.creature_template.map((row) => [Number(row.Entry), row]));
        this.gameobjects = new Map(tables.gameobject_template.map((row) => [Number(row.entry), row]));
        this.items = new Map(tables.item_template.map((row) => [Number(row.entry), row]));
        this.quests = new Map(tables.quest_template.map((row) => [Number(row.entry), row]));
        this.spellRows = {
            npcTrainer: tables.npc_trainer,
            npcTrainerTemplate: tables.npc_trainer_template,
            creatures: this.creatures,
            quests: tables.quest_template,
        };
        this.loot = new Loot({
            creature: tables.creature_loot_template,
            gameobject: tables.gameobject_loot_template,
            item: tables.item_loot_template,
            fishing: tables.fishing_loot_template,
            reference: tables.reference_loot_template,
        });
    }

    /** A creature's displays (ModelId1 to ModelId4), those set. */
    models(npcID: number): number[] {
        const creature = this.creatures.get(npcID);
        if (!creature) {
            return [];
        }
        return [1, 2, 3, 4].map((i) => Number(creature[`ModelId${i}`])).filter((model) => model > 0);
    }

    npcLoot(npcID: number) {
        const lootID = Number(this.creatures.get(npcID)?.LootId ?? 0);
        return lootID > 0 ? this.loot.chances("creature", lootID) : undefined;
    }

    private droppers?: Map<number, number[]>;

    /** The creatures whose loot gives the item (references followed), ascending. */
    droppersOf(itemID: number): number[] {
        if (!this.droppers) {
            this.droppers = new Map();
            for (const npcID of sorted([...this.creatures.keys()])) {
                for (const [item, chance] of this.npcLoot(npcID) ?? []) {
                    if (chance > 0) {
                        listOf(this.droppers, item).push(npcID);
                    }
                }
            }
        }
        return this.droppers.get(itemID) ?? [];
    }

    objectLoot(objectID: number) {
        const row = this.gameobjects.get(objectID);
        const lootID = row && LOOT_OBJECT_TYPES.has(Number(row.type)) ? Number(row.data1) : 0;
        return lootID > 0 ? this.loot.chances("gameobject", lootID) : undefined;
    }

    containerLoot(itemID: number) {
        return this.loot.chances("item", itemID);
    }

    /** The AreaIDs with fishing loot. */
    fishingAreas(): number[] {
        return this.loot.entries("fishing");
    }

    fishingLoot(area: number) {
        return this.loot.chances("fishing", area);
    }
}

// Zones ---------------------------------------------------------------------------------

type Place = { uiMap: number } | { entrances: { uiMap: number; point: Point }[] };
type DungeonEntry = { area: number; dungeon: Dungeon };

class Zones {
    private readonly zoneMaps = new Set<number>();
    private readonly assigned = new Map<number, number>();
    /** The client's areas (AreaTable). */
    private readonly areas = new Set<number>();
    private readonly parentArea = new Map<number, number>();
    /** AreaID -> the Map (its ContinentID) the area is on. */
    private readonly mapOfArea = new Map<number, number>();
    private readonly instanceType = new Map<number, number>();
    private readonly dungeons = new Map<number, DungeonEntry>();
    /** AreaIDs met that no map took, with the entries placed in them. */
    readonly unplaced = new Map<number, Set<string>>();

    constructor(
        tables: Tables,
        private readonly zones: Dump["zones"],
    ) {
        for (const row of parseCsv(tables.uiMap)) {
            if (ZONE_MAP_TYPES.has(integer(row, "Type"))) {
                this.zoneMaps.add(integer(row, "ID"));
            }
        }
        // The first (OrderIndex, then ID) spawn map each area is assigned to.
        const assignments = parseCsv(tables.uiMapAssignment)
            .filter((row) => integer(row, "AreaID") > 0 && this.zoneMaps.has(integer(row, "UiMapID")))
            .sort((a, b) => integer(a, "OrderIndex") - integer(b, "OrderIndex") || integer(a, "ID") - integer(b, "ID"));
        for (const row of assignments) {
            if (!this.assigned.has(integer(row, "AreaID"))) {
                this.assigned.set(integer(row, "AreaID"), integer(row, "UiMapID"));
            }
        }
        for (const row of parseCsv(tables.areaTable)) {
            const id = integer(row, "ID");
            this.areas.add(id);
            this.parentArea.set(id, integer(row, "ParentAreaID"));
            this.mapOfArea.set(id, integer(row, "ContinentID"));
        }
        for (const row of parseCsv(tables.map)) {
            this.instanceType.set(integer(row, "ID"), integer(row, "InstanceType"));
        }
        for (const [area, dungeon] of entries(zones.dungeons)) {
            for (const id of [area, ...(dungeon.alternatives ?? [])]) {
                if (!this.dungeons.has(id)) {
                    this.dungeons.set(id, { area, dungeon });
                }
            }
        }
    }

    /** The map QuestieDB, else the client, assigns this very area to. */
    private direct(area: number): number | undefined {
        const key = String(area);
        const { areaToUiMapOverride, areaToUiMap } = this.zones;
        for (const uiMap of [areaToUiMapOverride[key], areaToUiMap[key], this.assigned.get(area)]) {
            if (uiMap !== undefined && this.zoneMaps.has(uiMap)) {
                return uiMap;
            }
        }
        return undefined;
    }

    private parent(area: number): number | undefined {
        const key = String(area);
        const parent =
            this.zones.subZoneToParentOverride[key] ?? this.zones.subZoneToParent[key] ?? this.parentArea.get(area);
        return parent && parent !== area ? parent : undefined;
    }

    /** An area, then its parent, its parent's parent... (each once: the data may loop). */
    private *ancestors(area: number): Generator<number> {
        const seen = new Set<number>();
        for (let at: number | undefined = area; at !== undefined && !seen.has(at); at = this.parent(at)) {
            seen.add(at);
            yield at;
        }
    }

    /** The map an area's coordinates are on: its own, else its nearest ancestor's. */
    private uiMap(area: number): number | undefined {
        for (const at of this.ancestors(area)) {
            const uiMap = this.direct(at);
            if (uiMap !== undefined) {
                return uiMap;
            }
        }
        return undefined;
    }

    /** The dungeon an area is in (itself, an alternative ID or an ancestor). */
    private dungeon(area: number): DungeonEntry | undefined {
        for (const at of this.ancestors(area)) {
            const dungeon = this.dungeons.get(at);
            if (dungeon) {
                return dungeon;
            }
        }
        return undefined;
    }

    /** The dungeon an area is in when no map shows it: none from the area up to the dungeon's has one. */
    private unmappedDungeon(area: number): DungeonEntry | undefined {
        for (const at of this.ancestors(area)) {
            if (this.direct(at) !== undefined) {
                return undefined;
            }
            const dungeon = this.dungeons.get(at);
            if (dungeon) {
                return dungeon;
            }
        }
        return undefined;
    }

    /**
     * The AreaID of the dungeon an area is in, when no map shows the area (its entries are
     * placed at the dungeon's entrances), and the client knows the dungeon's area to name it.
     */
    dungeonArea(area: number | undefined): number | undefined {
        if (!area || area <= 0) {
            return undefined;
        }
        const dungeon = this.unmappedDungeon(area);
        return dungeon && this.areas.has(dungeon.area) ? dungeon.area : undefined;
    }

    /** Map.InstanceType of the dungeon an area is in, or undefined outside dungeons. */
    instance(area: number): number | undefined {
        const dungeon = this.dungeon(area);
        const mapID = dungeon && this.mapOfArea.get(dungeon.area);
        return mapID === undefined ? undefined : this.instanceType.get(mapID);
    }

    /**
     * Where an area's spawns are shown: on its map, or, in a dungeon no map shows, at its
     * entrances. `entry` (n123, o45...) is counted in `unplaced` when nowhere.
     */
    place(area: number, entry: string): Place | undefined {
        const dungeon = this.unmappedDungeon(area);
        if (dungeon) {
            const entrances = [];
            const verified = !UNVERIFIED_ENTRANCES.has(dungeon.area);
            for (const [entranceArea, x, y] of verified ? dungeon.dungeon.entrances : []) {
                const uiMap = this.uiMap(entranceArea);
                if (uiMap !== undefined) {
                    entrances.push({ uiMap, point: [x, y] as Point });
                }
            }
            if (entrances.length > 0) {
                return { entrances };
            }
        } else {
            const uiMap = this.uiMap(area);
            if (uiMap !== undefined) {
                return { uiMap };
            }
        }
        const placedHere = this.unplaced.get(area) ?? new Set<string>();
        this.unplaced.set(area, placedHere.add(entry));
        return undefined;
    }

    /** The map an entry's zone is shown as. */
    zone(area: number | undefined, entry: string): number | undefined {
        if (!area || area <= 0) {
            return undefined;
        }
        const place = this.place(area, entry);
        return place && ("uiMap" in place ? place.uiMap : place.entrances[0].uiMap);
    }
}

// Spawns --------------------------------------------------------------------------------

const round = (value: number) => Math.round(value * 10) / 10;

/** At most MAX_POINTS of `points`, spread out: the one nearest their middle, then each farthest from those taken. */
function spread(points: Point[]): Point[] {
    const unique = [...new Map(points.map((point) => [point.join(","), point])).values()].sort(
        (a, b) => a[0] - b[0] || a[1] - b[1],
    );
    if (unique.length <= MAX_POINTS) {
        return unique;
    }
    const distance = (a: Point, b: Point) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2;
    const middle: Point = [
        unique.reduce((sum, point) => sum + point[0], 0) / unique.length,
        unique.reduce((sum, point) => sum + point[1], 0) / unique.length,
    ];
    let first = 0;
    unique.forEach((point, i) => {
        if (distance(point, middle) < distance(unique[first], middle)) {
            first = i;
        }
    });
    const taken = [unique[first]];
    const nearest = unique.map((point) => distance(point, unique[first]));
    while (taken.length < MAX_POINTS) {
        let next = 0;
        nearest.forEach((value, i) => {
            if (value > nearest[next]) {
                next = i;
            }
        });
        taken.push(unique[next]);
        unique.forEach((point, i) => {
            nearest[i] = Math.min(nearest[i], distance(point, unique[next]));
        });
    }
    return taken;
}

/** `<uiMapID>@x,y;x,y/...`: the zone's map first, then the maps with the most spawns. */
function renderSpawns(zones: Zones, spawns: Spawns | undefined, zone: number | undefined, entry: string): string {
    const byMap = new Map<number, Point[]>();
    const add = (uiMap: number, [x, y]: Point) => {
        if (x >= 0 && x <= 100 && y >= 0 && y <= 100) {
            listOf(byMap, uiMap).push([round(x), round(y)]);
        }
    };
    for (const [area, points] of entries(spawns ?? {})) {
        const place = zones.place(area, entry);
        if (place && "uiMap" in place) {
            points.forEach((point) => add(place.uiMap, point));
        } else if (place) {
            place.entrances.forEach((entrance) => add(entrance.uiMap, entrance.point));
        }
    }
    return [...byMap]
        .sort((a, b) => Number(b[0] === zone) - Number(a[0] === zone) || b[1].length - a[1].length || a[0] - b[0])
        .map(([uiMap, points]) => `${uiMap}@${spread(points).join(";")}`)
        .join("/");
}

/** Where each NPC or object is: its zone's map and its spawns. */
type Placed = Map<number, { zone?: number; spawns: string }>;

function placeAll(zones: Zones, record: Record<string, Npc | GameObject>, letter: string): Placed {
    const placed: Placed = new Map();
    for (const [id, entry] of entries(record)) {
        const zone = zones.zone(entry.zone, letter + id);
        placed.set(id, { zone, spawns: renderSpawns(zones, entry.spawns, zone, letter + id) });
    }
    return placed;
}

// Records -------------------------------------------------------------------------------

/** A text field: its backslashes written as `\\`, newlines as `\n`, tabs as spaces. */
function text(value: string | string[] | undefined): string {
    const joined = Array.isArray(value) ? value.join("\n") : (value ?? "");
    return joined
        .replace(/\\/g, "\\\\")
        .replace(/\t/g, " ")
        .replace(/\r\n|\r|\n/g, "\\n");
}

const number = (value: number | undefined) => (value === undefined ? "" : String(value));

/** A line of tab-separated fields, its trailing empty ones left out (not the second: the reader finds `<id>\t`). */
function record(fields: string[]): string {
    while (fields.length > 2 && fields[fields.length - 1] === "") {
        fields.pop();
    }
    return fields.join("\t");
}

type IDs = number[] | number | undefined;

/** Sorted unique IDs of `ids` that `known` holds; counts the others under `what` in `dropped`, when given. */
function idList(known: Set<number>, ids: IDs, dropped?: Counts, what = "IDs"): number[] {
    const result = new Set<number>();
    for (const id of ids === undefined ? [] : Array.isArray(ids) ? ids : [ids]) {
        if (known.has(id)) {
            result.add(id);
        } else if (dropped && id > 0) {
            count(dropped, what);
        }
    }
    return [...result].sort((a, b) => a - b);
}

const idSet = (record: Record<string, unknown>) => new Set(Object.keys(record).map(Number));
const has = (known: Set<number>, list: number[] | undefined) => (list ?? []).some((id) => known.has(id));
const positive = (value: string | number | undefined) => (Number(value) > 0 ? String(Number(value)) : "");

/** The dungeon an NPC or object is in: its zone's, else the one all its spawns are in. */
function entryDungeon(zones: Zones, zone: number | undefined, spawns: Spawns | undefined): number | undefined {
    if (zone && zone > 0) {
        return zones.dungeonArea(zone);
    }
    const dungeons = new Set(Object.keys(spawns ?? {}).map((area) => zones.dungeonArea(Number(area))));
    const [only] = dungeons;
    return dungeons.size === 1 ? only : undefined;
}

function side(requiredRaces: string | undefined): string {
    const mask = BigInt(requiredRaces ?? "0");
    if (mask === 0n) {
        return "AH";
    }
    return ((mask & ALLIANCE_RACES) !== 0n ? "A" : "") + ((mask & HORDE_RACES) !== 0n ? "H" : "");
}

/**
 * The races a quest is for, as a decimal mask of Forever's races, only when its side doesn't
 * say it all: some, not all, of a faction's races. "" for every race of its side (or sides).
 */
function races(requiredRaces: string | undefined): string {
    const mask = BigInt(requiredRaces ?? "0");
    const alliance = mask & FOREVER_ALLIANCE_RACES;
    const horde = mask & FOREVER_HORDE_RACES;
    const whole = (part: bigint, all: bigint) => part === 0n || part === all;
    return whole(alliance, FOREVER_ALLIANCE_RACES) && whole(horde, FOREVER_HORDE_RACES)
        ? ""
        : String(alliance | horde);
}

/** `<id>:<points>` of a QuestieDB [factionID, points] or [skillLine, rank] pair, or "". */
function pair(value: [number, number] | undefined): string {
    return value && value[0] > 0 && Number.isInteger(value[1]) ? `${value[0]}:${value[1]}` : "";
}

// How many items a CMaNGOS quest can ask for (ReqItemId1 to 4, ReqItemCount1 to 4).
const REQUIRED_ITEM_SLOTS = [1, 2, 3, 4];

/** How many of each item a CMaNGOS quest asks for, by item. */
function requiredCounts(classic: Row): Map<number, number> {
    const counts = new Map<number, number>();
    for (const slot of REQUIRED_ITEM_SLOTS) {
        const item = Number(classic[`ReqItemId${slot}`]);
        const amount = Number(classic[`ReqItemCount${slot}`]);
        if (item > 0 && amount > 0) {
            counts.set(item, (counts.get(item) ?? 0) + amount);
        }
    }
    return counts;
}

/** A name without case or punctuation, to compare a quest's names across sources. */
function bare(name: string | undefined): string {
    return (name ?? "").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");
}

// Foci and locks ------------------------------------------------------------------------

type Focus = { name: string; french: string; professions: number[] };

/** `a` before `b`, comparing their elements in order. */
function compareTuples(a: number[], b: number[]): number {
    for (let i = 0; i < a.length; i++) {
        if (a[i] !== b[i]) {
            return a[i] - b[i];
        }
    }
    return 0;
}

/** SpellFocusObject ID -> its names and the professions (their Apprentice spell) whose recipes need it. */
function collectFoci(tables: Tables): Map<number, Focus> {
    const professionLines = new Set(
        tables.skillLine
            // (not test copies: "Test Profession [DNT]")
            .filter((row) => PROFESSION_CATEGORIES.has(integer(row, "CategoryID")))
            .filter((row) => !isPlaceholder(row.DisplayName_lang))
            .map((row) => integer(row, "ID")),
    );
    const linesOfSpell = new Map<number, number[]>();
    const abilities = new Set<string>();
    for (const row of tables.skillLineAbility) {
        const line = integer(row, "SkillLine");
        const spell = integer(row, "Spell");
        if (professionLines.has(line)) {
            listOf(linesOfSpell, spell).push(line);
            abilities.add(`${line}:${spell}`);
        }
    }
    // A profession's spell: the one teaching its first step, among its own abilities first,
    // then the lowest ID ([not its own ability, step, spell], least first).
    const professionSpell = new Map<number, [foreign: number, step: number, spell: number]>();
    for (const row of tables.spellEffect) {
        const line = integer(row, "EffectMiscValue_0");
        const teachesSkill = integer(row, "Effect") === EFFECT_SKILL && integer(row, "DifficultyID") === 0;
        if (!teachesSkill || !professionLines.has(line)) {
            continue;
        }
        const spell = integer(row, "SpellID");
        const candidate: [number, number, number] = [
            abilities.has(`${line}:${spell}`) ? 0 : 1,
            Number(row.EffectBasePointsF),
            spell,
        ];
        const best = professionSpell.get(line);
        if (!best || compareTuples(candidate, best) < 0) {
            professionSpell.set(line, candidate);
        }
    }
    const professions = new Map<number, Set<number>>();
    for (const row of parseCsv(tables.spellCastingRequirements)) {
        const focus = integer(row, "RequiresSpellFocus");
        for (const line of focus > 0 ? (linesOfSpell.get(integer(row, "SpellID")) ?? []) : []) {
            const spell = professionSpell.get(line)?.[2];
            if (spell !== undefined) {
                professions.set(focus, (professions.get(focus) ?? new Set()).add(spell));
            }
        }
    }
    const french = new Map(parseCsv(tables.spellFocusObjectFrFR).map((row) => [integer(row, "ID"), row.Name_lang]));
    const foci = new Map<number, Focus>();
    for (const row of parseCsv(tables.spellFocusObject)) {
        const id = integer(row, "ID");
        foci.set(id, {
            name: row.Name_lang,
            french: french.get(id) ?? "",
            professions: [...(professions.get(id) ?? [])].sort((a, b) => a - b),
        });
    }
    return foci;
}

/** `<skill>:<rank>` of the lock an object opens with, "fishing", or "" (no skill). */
function lockSkills(tables: Tables): (row: Row | undefined) => string {
    const locks = new Map(parseCsv(tables.lock).map((row) => [integer(row, "ID"), row]));
    const lockTypes = new Map(parseCsv(tables.lockType).map((row) => [integer(row, "ID"), row.Name_lang]));
    for (const [id, { lockType }] of LOCK_SKILLS) {
        if (lockTypes.get(id) !== lockType) {
            throw new Error(`LockType ${id} is '${lockTypes.get(id)}', expected '${lockType}'`);
        }
    }
    return (row) => {
        const type = Number(row?.type);
        if (!row || type === OBJECT_FISHING_HOLE) {
            return row ? "fishing" : "";
        }
        const lockField = LOCK_FIELD.get(type);
        const lock = lockField ? locks.get(Number(row[lockField])) : undefined;
        for (let i = 0; lock && i < LOCK_SLOTS; i++) {
            const skill = LOCK_SKILLS.get(integer(lock, `_Index_${i}`))?.skill;
            if (integer(lock, `Type_${i}`) === LOCK_KEY_SKILL && skill) {
                return skill === "fishing" ? skill : `${skill}:${integer(lock, `Skill_${i}`)}`;
            }
        }
        return "";
    };
}

// Generation ----------------------------------------------------------------------------

/** What every step reads, and the counts they keep. */
type Context = {
    dump: Dump;
    tables: Tables;
    zones: Zones;
    cmangos: Cmangos;
    foci: Map<number, Focus>;
    /** `<skill>:<rank>` of the lock an object opens with (lockSkills). */
    skill: (row: Row | undefined) => string;
    /** IDs left out, and why. */
    dropped: Counts;
    /** Drop pairs with and without a chance, and the items whose NPCs are CMaNGOS's. */
    chances: Counts;
    /** Where the qualities ItemSparse lacks came from. */
    qualities: Counts;
    /** Wowhead's "Fished in" rows by item (the dataset's item pages): zones by AreaID, with counts. */
    wowheadFishing: Map<number, WowheadRow[]>;
    /** Where each fished item's places came from. */
    fishing: Counts;
    /** Wowhead's model of each NPC whose page was read (the dataset's NPC pages): display IDs by NPC. */
    wowheadDisplays: Map<number, number>;
    /** Where each NPC's display came from, or that it has none. */
    faces: Counts;
    /** Wowhead's quest rewards and PvP quests (the dataset's quest list and quest pages). */
    wowheadQuests: WowheadQuests;
    /** Where each quest's item rewards came from, and how Wowhead's differ from QuestieDB's. */
    rewards: Counts;
    /** The NPCs the Dungeon Journal addon lists each item under (journalDroppers). */
    journal: Map<number, number[]>;
};

/**
 * Wowhead's quests: the items its list gives each quest, the spells each page read lists,
 * and the quests its list types as PvP.
 */
type WowheadQuests = { items: Map<number, number[]>; spells: Map<number, number[]>; pvp: Set<number> };

/** The entries written. */
type Kept = { items: Set<number>; quests: Set<number>; npcs: Set<number>; objects: Set<number> };

type Relation = {
    worldDrop: boolean;
    droppedBy: number[];
    inObjects: number[];
    inItems: number[];
    soldBy: number[];
    rewardFrom: number[];
    startsQuest: number[];
    fished: boolean;
};

/** The items' relations, and their inverses (an NPC's drops, an object's contents...). */
type Relations = {
    ofItem: Map<number, Relation>;
    dropsOfNpc: Map<number, number[]>;
    salesOfNpc: Map<number, number[]>;
    contentsOfObject: Map<number, number[]>;
    rewardsOfQuest: Map<number, number[]>;
    /** The quests whose objectives need an item. */
    requiredForOfItem: Map<number, number[]>;
};

/** The SpellFocusObject a spell focus object is (a cooking fire, an anvil...). */
function focusOf(ctx: Context, row: Row | undefined): number | undefined {
    const id = row && Number(row.type) === OBJECT_SPELL_FOCUS ? Number(row.data0) : 0;
    return ctx.foci.has(id) ? id : undefined;
}

/** IDs as `<id>:<chance>`, or `<id>` when CMaNGOS doesn't know the pair. */
function withChances(ctx: Context, ids: number[], chance: (id: number) => number | undefined): string {
    return ids
        .map((id) => {
            const value = chance(id);
            const known = value !== undefined && value > 0;
            count(ctx.chances, known ? "with a chance" : "without");
            return known ? `${id}:${percent(value)}` : String(id);
        })
        .join(",");
}

/** The client's items: ItemSparse's, and those of Item QuestieDB knows. */
function selectItems(ctx: Context, sparse: Map<number, Row>): Set<number> {
    const inClient = new Set(parseCsv(ctx.tables.item).map((row) => integer(row, "ID")));
    const items = new Set(sparse.keys());
    for (const id of idSet(ctx.dump.items)) {
        if (inClient.has(id)) {
            items.add(id);
        } else if (!items.has(id)) {
            count(ctx.dropped, "items not in the client");
        }
    }
    return items;
}

/** Quests something starts or ends, but for those the game retired. */
function selectQuests(ctx: Context, items: Set<number>): Set<number> {
    const npcs = idSet(ctx.dump.npcs);
    const objects = idSet(ctx.dump.objects);
    const quests = new Set<number>();
    for (const [id, quest] of entries(ctx.dump.quests)) {
        if (quest.objectivesText?.length === 1 && quest.objectivesText[0].trim() === RETIRED_QUEST_TEXT) {
            count(ctx.dropped, "retired quests");
        } else if (
            has(npcs, quest.startNpcs) ||
            has(objects, quest.startObjects) ||
            has(items, quest.startItems) ||
            has(npcs, quest.endNpcs) ||
            has(objects, quest.endObjects)
        ) {
            quests.add(id);
        } else {
            count(ctx.dropped, "quests nothing starts or ends");
        }
    }
    return quests;
}

const sameName = (a: string | undefined, b: unknown) =>
    a !== undefined && typeof b === "string" && a.trim().toLowerCase() === b.trim().toLowerCase();

/**
 * The NPCs CMaNGOS's loot gives the item from, for an item QuestieDB names none for: only
 * when CMaNGOS names the item as Forever does, and only the NPCs it names as Forever does
 * (an ID Forever reused is another item, another NPC).
 */
function classicDroppers(ctx: Context, id: number, item: Item): number[] {
    if (!sameName(item.name, ctx.cmangos.items.get(id)?.name)) {
        return [];
    }
    return ctx.cmangos
        .droppersOf(id)
        .filter((npc) => sameName(ctx.dump.npcs[npc]?.name, ctx.cmangos.creatures.get(npc)?.Name));
}

/**
 * The NPCs the Dungeon Journal addon (tools/dungeonjournal.ts) lists each item under: a boss
 * by its NPC ID, else by its name when one NPC alone bears it. Returns them by item, and
 * counts the bosses read and those left out (`counts`).
 */
function journalDroppers(dump: Dump, bosses: JournalBoss[], counts: Counts): Map<number, number[]> {
    const byName = new Map<string, number[]>();
    for (const [id, npc] of entries(dump.npcs)) {
        if (npc.name) {
            listOf(byName, npc.name.trim().toLowerCase()).push(id);
        }
    }
    const droppers = new Map<number, Set<number>>();
    for (const boss of bosses) {
        const named = byName.get(boss.name.trim().toLowerCase()) ?? [];
        const npc = boss.npc ?? (named.length === 1 ? named[0] : undefined);
        if (npc === undefined || !dump.npcs[npc]) {
            count(counts, npc === undefined ? "bosses no NPC is named after" : "bosses QuestieDB lacks");
            continue;
        }
        count(counts, "bosses");
        for (const item of boss.items) {
            const npcs = droppers.get(item) ?? new Set();
            npcs.add(npc);
            droppers.set(item, npcs);
        }
    }
    return new Map([...droppers].map(([item, npcs]) => [item, sorted([...npcs])]));
}

/**
 * The quests rewarding each item, ascending: Wowhead's rewards (Forever's own) for the
 * quests its list has, QuestieDB's for the others.
 */
function rewardingQuests(ctx: Context, items: Set<number>, quests: Set<number>): Map<number, number[]> {
    const questie = new Map<number, number[]>();
    for (const [id, item] of entries(ctx.dump.items)) {
        if (items.has(id)) {
            for (const quest of idList(quests, item.questRewards)) {
                listOf(questie, quest).push(id);
            }
        }
    }
    const rewardFrom = new Map<number, number[]>();
    for (const quest of sorted([...quests])) {
        const listed = ctx.wowheadQuests.items.get(quest);
        const known = questie.get(quest) ?? [];
        const rewards = listed ? idList(items, listed, ctx.dropped, "items") : known;
        count(ctx.rewards, rewards.length === 0 ? "none" : listed ? "from Wowhead" : "from QuestieDB");
        const added = rewards.some((item) => !known.includes(item));
        const removed = known.some((item) => !rewards.includes(item));
        if (added || removed) {
            count(ctx.rewards, added && removed ? "Wowhead changes" : added ? "Wowhead adds to" : "Wowhead takes from");
        }
        for (const item of rewards) {
            listOf(rewardFrom, item).push(quest);
        }
    }
    return rewardFrom;
}

function collectRelations(ctx: Context, items: Set<number>, quests: Set<number>): Relations {
    const npcs = idSet(ctx.dump.npcs);
    const objects = idSet(ctx.dump.objects);
    const relations: Relations = {
        ofItem: new Map(),
        dropsOfNpc: new Map(),
        salesOfNpc: new Map(),
        contentsOfObject: new Map(),
        rewardsOfQuest: new Map(),
        requiredForOfItem: new Map(),
    };
    const invert = (into: Map<number, number[]>, list: number[], itemID: number) => {
        for (const id of list) {
            listOf(into, id).push(itemID);
        }
    };
    const rewardFrom = rewardingQuests(ctx, items, quests);
    for (const [id, item] of entries(ctx.dump.items)) {
        if (!items.has(id)) {
            continue;
        }
        // QuestieDB names no NPC for many dropped items (raid bosses' shared loot, cloth):
        // CMaNGOS's Classic loot stands in for those, between an item and NPCs it names
        // as Forever does. Where QuestieDB names some, it is Forever's word: left as is.
        let droppers = item.npcDrops ?? [];
        if (droppers.length === 0) {
            droppers = classicDroppers(ctx, id, item);
            if (droppers.length > 0) {
                count(ctx.chances, "items whose NPCs are CMaNGOS's");
            }
        }
        // What the Dungeon Journal addon lists under a dungeon boss is Forever's own loot:
        // added to either (an item it lists stays listed under those bosses, however many
        // other NPCs drop it).
        const listed = ctx.journal.get(id) ?? [];
        const known = new Set(droppers);
        const added = listed.filter((npc) => !known.has(npc));
        if (added.length > 0) {
            count(ctx.chances, "items the Dungeon Journal adds NPCs to");
        }
        const worldDrop = droppers.length > WORLD_DROP_NPCS && listed.length === 0;
        droppers = droppers.length > WORLD_DROP_NPCS ? listed : sorted([...droppers, ...added]);
        if (worldDrop) {
            count(ctx.dropped, "world drops");
        }
        const relation: Relation = {
            worldDrop,
            droppedBy: worldDrop ? [] : idList(npcs, droppers),
            inObjects: idList(objects, item.objectDrops).filter((object) => object !== FISHING_BOBBER),
            inItems: idList(items, item.itemDrops),
            soldBy: idList(npcs, item.vendors),
            rewardFrom: rewardFrom.get(id) ?? [],
            startsQuest: idList(quests, item.startQuest),
            fished: item.objectDrops?.includes(FISHING_BOBBER) ?? false,
        };
        relations.ofItem.set(id, relation);
        invert(relations.dropsOfNpc, relation.droppedBy, id);
        invert(relations.contentsOfObject, relation.inObjects, id);
        invert(relations.salesOfNpc, relation.soldBy, id);
        invert(relations.rewardsOfQuest, relation.rewardFrom, id);
    }
    // Quests by ID: each item's list ascending.
    for (const [id, quest] of entries(ctx.dump.quests)) {
        if (quests.has(id)) {
            invert(relations.requiredForOfItem, idList(items, quest.objectiveItems), id);
        }
    }
    return relations;
}

/** The IDs the kept quests list in `pick`'s fields. */
function questReferences(ctx: Context, quests: Set<number>, pick: (quest: Quest) => (number[] | undefined)[]) {
    const referenced = new Set<number>();
    for (const id of quests) {
        for (const list of pick(ctx.dump.quests[id])) {
            list?.forEach((ref) => referenced.add(ref));
        }
    }
    return referenced;
}

/** Why an NPC is a placeholder (a trigger, a kill credit...), or undefined. */
function placeholder(ctx: Context, id: number, npc: Npc): string | undefined {
    const creature = ctx.cmangos.creatures.get(id);
    if (creature) {
        const models = ctx.cmangos.models(id);
        if (models.length > 0 && models.every((model) => INVISIBLE_DISPLAYS.has(model))) {
            return "placeholder NPCs: CMaNGOS's invisible display";
        }
        if (Number(creature.ExtraFlags) & EXTRA_FLAG_INVISIBLE) {
            return "placeholder NPCs: CMaNGOS's invisible flag";
        }
    }
    return isPlaceholder(npc.name ?? "") ? "placeholder NPCs: name" : undefined;
}

/** NPCs the game shows somewhere: spawned, or tied to a quest or an item. */
function selectNpcs(ctx: Context, quests: Set<number>, relations: Relations, placed: Placed): Set<number> {
    const questNpcs = questReferences(ctx, quests, (quest) => [quest.startNpcs, quest.endNpcs]);
    const npcs = new Set<number>();
    for (const [id, npc] of entries(ctx.dump.npcs)) {
        const questGiver = questNpcs.has(id) || has(quests, npc.questStarts) || has(quests, npc.questEnds);
        const reason = questGiver ? undefined : npc.name ? placeholder(ctx, id, npc) : "npcs without a name";
        if (reason) {
            count(ctx.dropped, reason);
        } else if (
            placed.get(id)?.spawns ||
            questGiver ||
            relations.dropsOfNpc.has(id) ||
            relations.salesOfNpc.has(id)
        ) {
            npcs.add(id);
        } else {
            count(ctx.dropped, "npcs nothing ties to the game");
        }
    }
    return npcs;
}

/**
 * Objects kept: quest givers, loot, locks, and the objects players use (a profession's
 * spell focus, mailboxes, meeting stones). The others are scenery a position is all we know
 * of: decorations, lampposts, a quest spell's focus no quest names. An object with neither
 * a spawn nor a quest or loot relation shows nothing (a cooking pot nowhere).
 */
function selectObjects(ctx: Context, quests: Set<number>, relations: Relations, placed: Placed): Set<number> {
    const questObjects = questReferences(ctx, quests, (quest) => [quest.startObjects, quest.endObjects]);
    const objects = new Set<number>();
    for (const [id, object] of entries(ctx.dump.objects)) {
        const row = ctx.cmangos.gameobjects.get(id);
        const type = row ? Number(row.type) : undefined;
        const service =
            type !== undefined &&
            SERVICE_OBJECT_TYPES.has(type) &&
            (type !== OBJECT_SPELL_FOCUS || (ctx.foci.get(focusOf(ctx, row) ?? 0)?.professions.length ?? 0) > 0);
        const questObject = questObjects.has(id) || has(quests, object.questStarts) || has(quests, object.questEnds);
        const contains = relations.contentsOfObject.has(id);
        if (!object.name && !questObject) {
            count(ctx.dropped, "objects without a name");
        } else if (!questObject && !contains && ctx.skill(row) === "" && !service) {
            count(ctx.dropped, row ? "objects without use (scenery)" : "objects without use (unknown to CMaNGOS)");
        } else if (!questObject && !contains && !placed.get(id)?.spawns) {
            count(ctx.dropped, `objects without a spawn or relation (type ${type})`);
        } else {
            objects.add(id);
        }
    }
    return objects;
}

/**
 * Where each item is fished, by zone or subzone (its AreaID), with the map that area is shown
 * on and the chance a catch there is that item: Wowhead's Forever counts for an item it has
 * them for, else CMaNGOS's fishing loot.
 */
function fishedIn(ctx: Context): Map<number, string[]> {
    const place = (area: number, chance: number) => {
        const uiMap = ctx.zones.zone(area, "fishing");
        return `${area}${uiMap === undefined ? "" : `@${uiMap}`}:${percent(chance)}`;
    };
    const places = new Map<number, string[]>();
    for (const [item, rows] of ctx.wowheadFishing) {
        for (const row of rows) {
            const chance = wowheadChance(row);
            if (chance !== undefined && Number(row.id) > 0) {
                listOf(places, item).push(place(Number(row.id), chance));
            }
        }
    }
    const fromWowhead = new Set(places.keys());
    for (const area of ctx.cmangos.fishingAreas()) {
        for (const [item, chance] of ctx.cmangos.fishingLoot(area) ?? []) {
            if (chance > 0 && !fromWowhead.has(item)) {
                listOf(places, item).push(place(area, chance));
            }
        }
    }
    for (const item of places.keys()) {
        count(ctx.fishing, fromWowhead.has(item) ? "from Wowhead" : "from CMaNGOS");
    }
    return places;
}

/** The items the game tags "PTR Only": test items, which only test realms' vendors sell. */
function ptrOnlyItems(ctx: Context, sparse: Map<number, Row>): Set<number> {
    const tags = new Set(
        parseCsv(ctx.tables.itemNameDescription)
            .filter((row) => row.Description_lang === PTR_ONLY)
            .map((row) => integer(row, "ID")),
    );
    if (tags.size === 0) {
        throw new Error(`ItemNameDescription has no "${PTR_ONLY}": the test items' tag changed`);
    }
    return new Set([...sparse].filter(([, row]) => tags.has(integer(row, "ItemNameDescriptionID"))).map(([id]) => id));
}

/** The items holding other items: kept whatever they are, their contents naming them. */
const containerItems = (relations: Relations) =>
    new Set([...relations.ofItem.values()].flatMap((relation) => relation.inItems));

/**
 * The items the game no longer has (ItemSparse's deprecated flag) that nothing kept drops,
 * holds, sells, rewards or asks for, in ascending order: for the caller to take out of
 * `kept.items` before the spells are collected, so that they teach none and nothing
 * written names them.
 */
function deprecatedItems(
    kept: Kept,
    relations: Relations,
    sparse: Map<number, Row>,
    fished: Map<number, string[]>,
): number[] {
    const containers = containerItems(relations);
    const related = (id: number) => {
        const relation = relations.ofItem.get(id);
        return (
            containers.has(id) ||
            fished.has(id) ||
            relations.requiredForOfItem.has(id) ||
            (relation !== undefined &&
                (relation.worldDrop ||
                    relation.fished ||
                    has(kept.npcs, relation.droppedBy) ||
                    has(kept.objects, relation.inObjects) ||
                    has(kept.items, relation.inItems) ||
                    has(kept.npcs, relation.soldBy) ||
                    has(kept.quests, relation.rewardFrom) ||
                    has(kept.quests, relation.startsQuest)))
        );
    };
    return sorted([...kept.items]).filter((id) => {
        const row = sparse.get(id);
        return row !== undefined && (integer(row, "Flags_0") & ITEM_FLAG_DEPRECATED) !== 0 && !related(id);
    });
}

/**
 * ITEMS, and each item's English name. A test or unused item with nothing to show (no
 * relation of its own, and in no other item's containedInItems) gets no line: `leftOut`,
 * for the caller to take out of `kept.items`, so nothing written after names it.
 */
function itemLines(
    ctx: Context,
    kept: Kept,
    relations: Relations,
    sparse: Map<number, Row>,
    spells: Spells,
    fished: Map<number, string[]>,
) {
    // An item ItemSparse lacks takes CMaNGOS's Classic quality, when CMaNGOS names it the
    // same (an ID Forever reused for another item keeps none).
    const normalize = (name: string) => name.trim().toLowerCase();
    const classicQuality = (id: number, name: string): string => {
        const row = ctx.cmangos.items.get(id);
        if (!row) {
            count(ctx.qualities, "not in CMaNGOS");
            return "";
        }
        if (normalize(row.name) !== normalize(name)) {
            count(ctx.qualities, "named otherwise in CMaNGOS");
            return "";
        }
        count(ctx.qualities, "from CMaNGOS");
        return String(Number(row.Quality));
    };
    const { cmangos, dropped } = ctx;
    const ptrOnly = ptrOnlyItems(ctx, sparse);
    const containers = containerItems(relations);
    const lines: string[] = [];
    const names = new Map<number, string>();
    const leftOut: number[] = [];
    for (const id of sorted([...kept.items])) {
        const relation = relations.ofItem.get(id);
        const row = sparse.get(id);
        const name = row ? row.Display_lang : (ctx.dump.items[id]?.name ?? "");
        const droppedBy = idList(kept.npcs, relation?.droppedBy, dropped, "npcs");
        const inObjects = idList(kept.objects, relation?.inObjects, dropped, "objects");
        const inItems = idList(kept.items, relation?.inItems, dropped, "items");
        // (after its ID, name and quality)
        const related = [
            !relation
                ? ""
                : relation.worldDrop
                  ? WORLD_DROP
                  : withChances(ctx, droppedBy, (npc) => cmangos.npcLoot(npc)?.get(id)),
            withChances(ctx, inObjects, (object) => cmangos.objectLoot(object)?.get(id)),
            withChances(ctx, inItems, (container) => cmangos.containerLoot(container)?.get(id)),
            idList(kept.npcs, relation?.soldBy, dropped, "npcs").join(","),
            idList(kept.quests, relation?.rewardFrom, dropped, "quests").join(","),
            idList(kept.quests, relation?.startsQuest, dropped, "quests").join(","),
            fished.get(id)?.join(",") ?? (relation?.fished ? FISHED_SOMEWHERE : ""),
            (spells.createdByOfItem.get(id) ?? []).join(","),
            (spells.teachesOfItem.get(id) ?? []).join(","),
            (spells.reagentForOfItem.get(id) ?? []).map(([spell, quantity]) => `${spell}:${quantity}`).join(","),
            (relations.requiredForOfItem.get(id) ?? []).join(","),
        ];
        const unused = ptrOnly.has(id) ? "test items (PTR Only)" : isUnusedItemName(name) ? "unused items (by name)" : "";
        if (unused && !containers.has(id) && related.every((field) => field === "")) {
            count(dropped, `${unused} with nothing to show`);
            leftOut.push(id);
            continue;
        }
        names.set(id, name);
        const quality = row ? String(integer(row, "OverallQualityID")) : classicQuality(id, name);
        lines.push(record([String(id), text(name), quality, ...related]));
    }
    return { lines, names, leftOut };
}

function npcLines(ctx: Context, kept: Kept, relations: Relations, placed: Placed, spells: Spells): string[] {
    const displays = new Set(parseCsv(ctx.tables.creatureDisplayInfo).map((row) => integer(row, "ID")));
    const lines: string[] = [];
    for (const [id, npc] of entries(ctx.dump.npcs)) {
        if (!kept.npcs.has(id)) {
            continue;
        }
        const creature = ctx.cmangos.creatures.get(id);
        // Health from CMaNGOS only when its levels are Forever's (they differ for some NPCs).
        const sameLevels =
            creature && Number(creature.MinLevel) === npc.minLevel && Number(creature.MaxLevel) === npc.maxLevel;
        // CMaNGOS's model, else Wowhead's (Forever's own NPCs), when Forever's client has it.
        const cmangosModel = ctx.cmangos.models(id)[0];
        const wowheadModel = ctx.wowheadDisplays.get(id);
        const model = [cmangosModel, wowheadModel].find((display) => display !== undefined && displays.has(display));
        count(ctx.faces, model === undefined ? "none" : model === cmangosModel ? "from CMaNGOS" : "from Wowhead");
        const loot = ctx.cmangos.npcLoot(id);
        const place = placed.get(id);
        lines.push(
            record([
                String(id),
                text(npc.name),
                text(npc.subName),
                number(npc.minLevel),
                number(npc.maxLevel),
                number(npc.rank),
                number(place?.zone),
                place?.spawns ?? "",
                idList(kept.quests, npc.questStarts, ctx.dropped, "quests").join(","),
                idList(kept.quests, npc.questEnds, ctx.dropped, "quests").join(","),
                withChances(ctx, sorted(relations.dropsOfNpc.get(id)), (item) => loot?.get(item)),
                sorted(relations.salesOfNpc.get(id)).join(","),
                number(npc.npcFlags),
                npc.friendlyTo ?? "",
                number(entryDungeon(ctx.zones, npc.zone, npc.spawns)),
                positive(creature?.CreatureType),
                positive(creature?.Family),
                sameLevels ? positive(creature.MinLevelHealth) : "",
                sameLevels ? positive(creature.MaxLevelHealth) : "",
                model !== undefined ? String(model) : "",
                (spells.teachesOfNpc.get(id) ?? []).join(","),
            ]),
        );
    }
    return lines;
}

type SortName = { name: string; french: string };

/** QuestSort: the categories quests are filed under, by name (Blizzard's placeholders, "REUSE - ...", left out). */
function questSorts(tables: Tables): Map<number, SortName> {
    const sortNames = new Map<number, SortName>();
    const frenchSorts = new Map(parseCsv(tables.questSortFrFR).map((row) => [integer(row, "ID"), row.SortName_lang]));
    for (const row of parseCsv(tables.questSort)) {
        const id = integer(row, "ID");
        if (row.SortName_lang && !row.SortName_lang.startsWith("REUSE")) {
            sortNames.set(id, { name: row.SortName_lang, french: frenchSorts.get(id) ?? "" });
        }
    }
    return sortNames;
}

/** QUESTS, the categories they are filed under, and how many quests have each tag and requirement. */
function questLines(
    ctx: Context,
    kept: Kept,
    relations: Relations,
    places: { npcs: Placed; objects: Placed },
    sortNames: Map<number, SortName>,
    spells: Spells,
) {
    const { zones, dropped } = ctx;
    const usedSorts = new Set<number>();
    const lines: string[] = [];
    /** The quests with each tag and requirement. */
    const counted: Counts = {};
    // The quests each one opens (unlocks): those listing it in previous or previousAny,
    // and its own next.
    const unlocks = new Map<number, Set<number>>();
    const unlock = (earlier: number, later: number) => {
        if (earlier !== later) {
            unlocks.set(earlier, (unlocks.get(earlier) ?? new Set()).add(later));
        }
    };
    for (const [id, quest] of entries(ctx.dump.quests)) {
        if (!kept.quests.has(id)) {
            continue;
        }
        for (const earlier of idList(kept.quests, [...(quest.preQuestGroup ?? []), ...(quest.preQuestSingle ?? [])])) {
            unlock(earlier, id);
        }
        for (const later of idList(kept.quests, quest.nextQuestInChain)) {
            unlock(id, later);
        }
    }
    for (const [id, quest] of entries(ctx.dump.quests)) {
        if (!kept.quests.has(id)) {
            continue;
        }
        const area = quest.zoneOrSort;
        const instance = area !== undefined && area > 0 ? zones.instance(area) : undefined;
        const tags: string[] = [];
        if (instance === INSTANCE_PARTY) {
            tags.push("dungeon");
        } else if (instance === INSTANCE_RAID) {
            tags.push("raid");
        }
        // A battleground's, or one Wowhead types as PvP: those given outside a battleground
        // (its turn-ins in cities, world PvP) are filed under the zone they are given in.
        if (instance === INSTANCE_PVP || area === SORT_BATTLEGROUNDS) {
            tags.push("pvp");
        } else if (ctx.wowheadQuests.pvp.has(id)) {
            tags.push("pvp");
            count(counted, "pvp by Wowhead's type alone");
        }
        // CMaNGOS's quest type, when CMaNGOS names it the same, but for case and punctuation
        // ("Wanted:  \"Hogger\""), not one Forever's ID reused.
        const classic = ctx.cmangos.quests.get(id);
        const elite = classic !== undefined && Number(classic.Type) === QUEST_TYPE_ELITE;
        const sameQuest = classic !== undefined && bare(classic.Title) === bare(quest.name);
        if (elite && sameQuest) {
            tags.push("elite");
        } else if (elite) {
            count(counted, "elite in CMaNGOS, named otherwise");
        }
        if ((quest.specialFlags ?? 0) & SPECIAL_FLAG_REPEATABLE) {
            tags.push("repeatable");
        }
        tags.forEach((tag) => count(counted, tag));
        // Counted, so a QuestieDB update adding a negative prerequisite that isn't a
        // choice's other quest shows in the summary (preQuestGroup's comment).
        const negated = [...(quest.preQuestGroup ?? []), ...(quest.preQuestSingle ?? [])].filter((ref) => ref < 0);
        if (negated.length > 0) {
            count(counted, "negative prerequisites ignored", negated.length);
        }
        const startNpcs = idList(kept.npcs, quest.startNpcs, dropped, "npcs");
        const startObjects = idList(kept.objects, quest.startObjects, dropped, "objects");
        const startItems = idList(kept.items, quest.startItems, dropped, "items");
        const endNpcs = idList(kept.npcs, quest.endNpcs, dropped, "npcs");
        const endObjects = idList(kept.objects, quest.endObjects, dropped, "objects");
        // A quest QuestieDB files under a category (a class, a profession, a holiday) is
        // where the first of its starters (else enders) placed on a map is.
        // One it files under a zone though it is a category's (CATEGORY_BY_NAME) keeps that zone.
        const named = area !== undefined && area > 0 ? CATEGORY_BY_NAME.get(quest.name ?? "") : undefined;
        if (named !== undefined) {
            if (!sortNames.has(named)) {
                throw new Error(`quest ${id} (${quest.name}): no QuestSort ${named} to file it under`);
            }
            count(counted, "filed under a category by name");
        }
        const category = area !== undefined && area < 0 && sortNames.has(-area) ? -area : named;
        const npcZone = (npc: number) => places.npcs.get(npc)?.zone;
        const objectZone = (object: number) => places.objects.get(object)?.zone;
        const zone =
            area !== undefined && area > 0
                ? zones.zone(area, `q${id}`)
                : [
                      ...startNpcs.map(npcZone),
                      ...startObjects.map(objectZone),
                      ...endNpcs.map(npcZone),
                      ...endObjects.map(objectZone),
                  ].find((uiMap) => uiMap !== undefined);
        if (category !== undefined) {
            usedSorts.add(category);
        }
        const letters = (letter: string, ids: number[]) => ids.map((ref) => letter + ref);
        // The quests that close it.
        const exclusive = idList(kept.quests, quest.exclusiveTo, dropped, "quests").filter((ref) => ref !== id);
        const requirements: [string, string][] = [
            ["races", races(quest.requiredRaces)],
            ["exclusive", exclusive.join(",")],
            ["breadcrumbFor", idList(kept.quests, quest.breadcrumbForQuestId, dropped, "quests").join(",")],
            ["skill", pair(quest.requiredSkill)],
            ["minRep", pair(quest.requiredMinRep)],
            ["maxRep", pair(quest.requiredMaxRep)],
            ["maxLevel", positive(quest.requiredMaxLevel)],
        ];
        for (const [what, value] of requirements) {
            if (value !== "") {
                count(counted, what);
            }
        }
        // How many of each item it needs, where CMaNGOS knows the same quest asking for it.
        const amounts = sameQuest ? requiredCounts(classic) : undefined;
        const requiredItems = idList(kept.items, quest.objectiveItems, dropped, "items").map((item) => {
            const amount = amounts?.get(item);
            count(counted, amount ? "required items counted" : "required items uncounted");
            return amount ? `${item}:${amount}` : String(item);
        });
        lines.push(
            record([
                String(id),
                text(quest.name),
                number(quest.level),
                number(quest.requiredLevel),
                side(quest.requiredRaces),
                [...letters("n", startNpcs), ...letters("o", startObjects), ...letters("i", startItems)].join(","),
                [...letters("n", endNpcs), ...letters("o", endObjects)].join(","),
                text(quest.objectivesText),
                requiredItems.join(","),
                // previous: every one of them; previousAny: any one of them.
                idList(kept.quests, quest.preQuestGroup, dropped, "quests").join(","),
                idList(kept.quests, quest.preQuestSingle, dropped, "quests").join(","),
                idList(kept.quests, quest.nextQuestInChain, dropped, "quests").join(","),
                sorted(relations.rewardsOfQuest.get(id)).join(","),
                number(zone),
                tags.join(","),
                number(zones.dungeonArea(area)),
                number(category),
                (spells.rewardSpellsOfQuest.get(id) ?? []).join(","),
                [...(unlocks.get(id) ?? [])].sort((a, b) => a - b).join(","),
                positive(quest.requiredClasses),
                ...requirements.map(([, value]) => value),
            ]),
        );
    }
    return { lines, usedSorts, counted };
}

function objectLines(ctx: Context, kept: Kept, relations: Relations, placed: Placed): string[] {
    const lines: string[] = [];
    for (const [id, object] of entries(ctx.dump.objects)) {
        if (!kept.objects.has(id)) {
            continue;
        }
        const row = ctx.cmangos.gameobjects.get(id);
        const loot = ctx.cmangos.objectLoot(id);
        const place = placed.get(id);
        lines.push(
            record([
                String(id),
                text(object.name),
                number(place?.zone),
                place?.spawns ?? "",
                idList(kept.quests, object.questStarts, ctx.dropped, "quests").join(","),
                idList(kept.quests, object.questEnds, ctx.dropped, "quests").join(","),
                withChances(ctx, sorted(relations.contentsOfObject.get(id)), (item) => loot?.get(item)),
                number(entryDungeon(ctx.zones, object.zone, object.spawns)),
                row ? String(Number(row.type)) : "",
                ctx.skill(row),
                number(focusOf(ctx, row)),
            ]),
        );
    }
    return lines;
}

/** SPELLS (no names: the client names spells), and SKILLS, the skill lines' names. */
function spellLines(spells: Spells) {
    const counted = (list: [number, number][], always: boolean) =>
        list.map(([item, count]) => (always || count > 1 ? `${item}:${count}` : String(item))).join(",");
    const lines = [...spells.spells.values()].map((spell) => {
        const cost = usualCost(spell);
        return record([
            String(spell.id),
            String(spell.line),
            positive(spell.classMask),
            positive(spell.level),
            positive(spell.skillRank),
            positive(cost),
            // A trainer asking another cost than the usual one says it.
            spell.trainers.map(({ npc, cost: own }) => (own === cost ? String(npc) : `${npc}:${own}`)).join(","),
            spell.items.join(","),
            spell.quests.join(","),
            // A product's count only when it isn't one; a reagent's always.
            counted(spell.creates, false),
            counted(spell.reagents, true),
        ]);
    });
    const skillLines = [...spells.skills].map(([id, { name }]) => record([String(id), text(name)]));
    return { lines, skillLines };
}

/**
 * A NAMES line, or undefined when the French texts are the English ones: the French name
 * (the English one when QuestieDB has none), and the second text (subname, objectives)
 * only when it differs (the reader falls back to the English one field by field).
 */
function nameLine(
    key: string,
    english: [name: string | string[] | undefined, second?: string | string[]],
    french: [name: string | string[] | undefined, second?: string | string[]],
): string | undefined {
    const name = text(french[0]) || text(english[0]);
    const second = text(french[1]);
    const otherSecond = second !== "" && second !== text(english[1]);
    if (name === text(english[0]) && !otherSecond) {
        return undefined;
    }
    return record([key, name, otherSecond ? second : ""]);
}

/** NAMES: the French texts, by kind (NPCs, quests, objects, foci, sorts, items, skill lines), then ID. */
function nameLines(
    ctx: Context,
    kept: Kept,
    names: { items: Map<number, string>; frenchItems: Map<number, string>; foci: number[]; sorts: number[] },
    sortNames: Map<number, SortName>,
    spells: Spells,
): string[] {
    const { dump } = ctx;
    const lines: (string | undefined)[] = [];
    for (const [id, french] of entries(dump.frFR.npcs)) {
        if (kept.npcs.has(id)) {
            const npc = dump.npcs[id];
            lines.push(nameLine(`n${id}`, [npc.name, npc.subName], [french.name, french.subName]));
        }
    }
    for (const [id, french] of entries(dump.frFR.quests)) {
        if (kept.quests.has(id)) {
            const quest = dump.quests[id];
            lines.push(nameLine(`q${id}`, [quest.name, quest.objectivesText], [french.name, french.objectivesText]));
        }
    }
    for (const [id, french] of entries(dump.frFR.objects)) {
        if (kept.objects.has(id)) {
            lines.push(nameLine(`o${id}`, [dump.objects[id].name], [french.name]));
        }
    }
    for (const id of names.foci) {
        const { name, french } = ctx.foci.get(id)!;
        lines.push(french ? nameLine(`f${id}`, [name], [french]) : undefined);
    }
    for (const id of names.sorts) {
        const { name, french } = sortNames.get(id)!;
        lines.push(french ? nameLine(`s${id}`, [name], [french]) : undefined);
    }
    // An item's French name: the client's, else QuestieDB's.
    for (const id of sorted([...kept.items])) {
        const french = names.frenchItems.get(id) || dump.frFR.items[id]?.name;
        lines.push(french ? nameLine(`i${id}`, [names.items.get(id)], [french]) : undefined);
    }
    for (const [id, { name, french }] of spells.skills) {
        lines.push(french ? nameLine(`k${id}`, [name], [french]) : undefined);
    }
    return lines.filter((line): line is string => line !== undefined);
}

type Output = {
    files: Map<string, string>;
    counts: Counts;
    dropped: Counts;
    chances: Counts;
    qualities: Counts;
    fishing: Counts;
    faces: Counts;
    rewards: Counts;
    /** The Dungeon Journal's bosses read, and those left out. */
    journal: Counts;
    spells: Counts;
    /** The quests with each tag and requirement. */
    quests: Counts;
    unplaced: Map<number, Set<string>>;
};

function generate(
    dump: Dump,
    tables: Tables,
    cmangos: Cmangos,
    wowheadFishing: Map<number, WowheadRow[]>,
    wowheadDisplays: Map<number, number>,
    wowheadQuests: WowheadQuests,
    journal: JournalBoss[],
    header: string,
): Output {
    const journalCounts: Counts = {};
    const ctx: Context = {
        dump,
        tables,
        zones: new Zones(tables, dump.zones),
        cmangos,
        foci: collectFoci(tables),
        skill: lockSkills(tables),
        dropped: {},
        chances: {},
        qualities: {},
        wowheadFishing,
        fishing: {},
        wowheadDisplays,
        faces: {},
        wowheadQuests,
        rewards: {},
        journal: journalDroppers(dump, journal, journalCounts),
    };
    const sparse = new Map(parseCsv(tables.itemSparse).map((row) => [integer(row, "ID"), row]));
    const items = selectItems(ctx, sparse);
    const quests = selectQuests(ctx, items);
    const relations = collectRelations(ctx, items, quests);
    const places = { npcs: placeAll(ctx.zones, dump.npcs, "n"), objects: placeAll(ctx.zones, dump.objects, "o") };
    const kept: Kept = {
        items,
        quests,
        npcs: selectNpcs(ctx, quests, relations, places.npcs),
        objects: selectObjects(ctx, quests, relations, places.objects),
    };
    const fished = fishedIn(ctx);
    for (const id of deprecatedItems(kept, relations, sparse, fished)) {
        kept.items.delete(id);
        count(ctx.dropped, "deprecated items with nothing to show");
    }
    const spells = collectSpells(tables, cmangos.spellRows, kept, isPlaceholder, wowheadQuests.spells);

    const itemsOut = itemLines(ctx, kept, relations, sparse, spells, fished);
    itemsOut.leftOut.forEach((id) => kept.items.delete(id));
    const npcsOut = npcLines(ctx, kept, relations, places.npcs, spells);
    const sortNames = questSorts(tables);
    const questsOut = questLines(ctx, kept, relations, places, sortNames, spells);
    const spellsOut = spellLines(spells);
    const objectsOut = objectLines(ctx, kept, relations, places.objects);
    // The spell foci the objects are: their names and the professions needing them.
    const usedFoci = sorted(
        [...kept.objects]
            .map((id) => focusOf(ctx, cmangos.gameobjects.get(id)))
            .filter((id): id is number => id !== undefined),
    );
    const fociLines = usedFoci.map((id) => {
        const { name, professions } = ctx.foci.get(id)!;
        return record([String(id), text(name), professions.join(",")]);
    });
    // The categories quests are filed under: their names.
    const usedSorts = sorted([...questsOut.usedSorts]);
    const sortLines = usedSorts.map((id) => record([String(id), text(sortNames.get(id)!.name)]));
    const frenchItems = new Map(parseCsv(tables.itemSparseFrFR).map((row) => [integer(row, "ID"), row.Display_lang]));
    const names = nameLines(
        ctx,
        kept,
        { items: itemsOut.names, frenchItems, foci: usedFoci, sorts: usedSorts },
        sortNames,
        spells,
    );

    const files = new Map([
        ["items.lua", renderFile(header, [["ITEMS", itemsOut.lines.join("\n")]])],
        ["npcs.lua", renderFile(header, [["NPCS", npcsOut.join("\n")]])],
        [
            "quests.lua",
            renderFile(header, [
                ["QUESTS", questsOut.lines.join("\n")],
                ["SORTS", sortLines.join("\n")],
            ]),
        ],
        [
            "objects.lua",
            renderFile(header, [
                ["OBJECTS", objectsOut.join("\n")],
                ["FOCI", fociLines.join("\n")],
            ]),
        ],
        [
            "spells.lua",
            renderFile(header, [
                ["SPELLS", spellsOut.lines.join("\n")],
                ["SKILLS", spellsOut.skillLines.join("\n")],
            ]),
        ],
        ["names.frFR.lua", renderFile(header, [["NAMES", names.join("\n")]], "frFR")],
    ]);
    const counts = {
        items: itemsOut.lines.length,
        npcs: npcsOut.length,
        quests: questsOut.lines.length,
        objects: objectsOut.length,
        spells: spellsOut.lines.length,
        "skill lines": spellsOut.skillLines.length,
        "spell foci": fociLines.length,
        "quest categories": sortLines.length,
        "frFR names": names.length,
    };
    const { dropped, chances, qualities, fishing, faces, rewards } = ctx;
    return {
        files,
        counts,
        dropped,
        chances,
        qualities,
        fishing,
        faces,
        rewards,
        journal: journalCounts,
        spells: spells.counts,
        quests: questsOut.counted,
        unplaced: ctx.zones.unplaced,
    };
}

// Files ---------------------------------------------------------------------------------

/** `content` as a long string, at the lowest bracket level it can't close. */
function longString(content: string): string {
    let level = 2;
    while (content.includes(`]${"=".repeat(level)}]`)) {
        level++;
    }
    const equals = "=".repeat(level);
    // (the newline after the opening bracket isn't part of the string)
    return `[${equals}[\n${content}\n]${equals}]`;
}

function renderFile(header: string, strings: [string, string][], locale?: string): string {
    const lines = [header, ""];
    if (locale) {
        lines.push(`if GetLocale() ~= "${locale}" then`, "    return", "end", "");
    }
    lines.push('local Encyclopedia = ForeverEnhanced:GetFeature("interface", "encyclopedia")', "");
    for (const [name, content] of strings) {
        lines.push(`Encyclopedia.Data.${name} = ${longString(content)}`, "");
    }
    return lines.join("\n");
}

// QuestieDB -----------------------------------------------------------------------------

function spawn(command: string[], cwd: string): void {
    const result = Bun.spawnSync(command, { cwd, stdout: "inherit", stderr: "inherit" });
    if (result.exitCode !== 0) {
        throw new Error(`${command.join(" ")} failed (exit code ${result.exitCode})`);
    }
}

/** QuestieDB at QUESTIEDB_COMMIT, extracted into `cacheDir/<commit>/` (only once tar succeeded). */
export async function questieDB(cacheDir: string, refresh: boolean): Promise<string> {
    const archive = path.join(cacheDir, `${QUESTIEDB_COMMIT}.tar.gz`);
    const url = `https://codeload.github.com/Questie/QuestieDB/tar.gz/${QUESTIEDB_COMMIT}`;
    await cached(archive, url, refresh);
    const root = path.join(cacheDir, QUESTIEDB_COMMIT);
    if (refresh || !existsSync(root)) {
        const partial = `${root}.partial`;
        await rm(partial, { recursive: true, force: true });
        await mkdir(partial, { recursive: true });
        // (relative paths: GNU tar reads a drive letter's colon as a remote host)
        spawn(["tar", "-xzf", `../${QUESTIEDB_COMMIT}.tar.gz`, "--strip-components=1"], partial);
        await rm(root, { recursive: true, force: true });
        await rename(partial, root);
    }
    return root;
}

/** `inner` is `outer` or inside it. */
function isInside(inner: string, outer: string): boolean {
    const relative = path.relative(outer, inner);
    return !relative.startsWith("..") && !path.isAbsolute(relative);
}

/**
 * The Lua interpreter QuestieDB's code runs in: LUA51 (from .env, relative to the repo
 * root), else `lua` on the PATH. Never one inside QuestieDB's tree (it bundles its own).
 */
function luaInterpreter(repoRoot: string): string {
    const configured = process.env.LUA51;
    const found = configured ? path.resolve(repoRoot, configured) : Bun.which("lua");
    if (!found || !existsSync(found)) {
        throw new Error(
            configured ? `LUA51 is ${found}: no such file` : "no lua on the PATH: install Lua, or set LUA51 in .env",
        );
    }
    const lua = realpathSync(found);
    const cache = path.resolve(repoRoot, QUESTIEDB_CACHE);
    if (isInside(lua, cache) || (existsSync(cache) && isInside(lua, realpathSync(cache)))) {
        throw new Error(`refusing ${lua}: an interpreter inside QuestieDB's download`);
    }
    return lua;
}

/** The interpreter's _VERSION. */
function luaVersion(lua: string, repoRoot: string): string {
    const result = Bun.spawnSync([lua, "-e", "io.write(_VERSION)"], { cwd: repoRoot });
    return result.exitCode === 0 ? result.stdout.toString().trim() : "unknown version";
}

/** QuestieDB's merged Forever data, as tools/encyclopedia/dump.lua writes it. */
async function dumpQuestieDB(repoRoot: string, lua: string, refresh: boolean): Promise<Dump> {
    const cacheDir = path.join(repoRoot, QUESTIEDB_CACHE);
    const root = await questieDB(cacheDir, refresh);
    const scripts = path.join(repoRoot, "tools", "encyclopedia");
    spawn([lua, path.join(scripts, "compat51.lua"), "tools/export-forever.lua", "--include-authored"], root);
    const output = path.join(cacheDir, `${QUESTIEDB_COMMIT}.json`);
    spawn([lua, path.join(scripts, "dump.lua"), root, output], repoRoot);
    return JSON.parse(await readFile(output, "utf8")) as Dump;
}

if (import.meta.main) {
    const args = Bun.argv.slice(2);
    const build = buildArgument(args) ?? (await latestBuild());
    const refresh = args.includes("--refresh");
    const repoRoot = path.resolve(import.meta.dir, "..");
    const cacheDir = path.join(repoRoot, CACHE);
    // (a French table's other columns are the English one's)
    const load = (name: string, locale?: string) => table(cacheDir, name, build, refresh, locale);

    const tables: Tables = {
        item: await load("Item"),
        itemSparse: await load("ItemSparse"),
        itemSparseFrFR: await load("ItemSparse", "frFR"),
        itemNameDescription: await load("ItemNameDescription"),
        creatureDisplayInfo: await load("CreatureDisplayInfo"),
        lock: await load("Lock"),
        lockType: await load("LockType"),
        spellFocusObject: await load("SpellFocusObject"),
        spellFocusObjectFrFR: await load("SpellFocusObject", "frFR"),
        questSort: await load("QuestSort"),
        questSortFrFR: await load("QuestSort", "frFR"),
        spellCastingRequirements: await load("SpellCastingRequirements"),
        // (parsed once: the foci and the spells both read them)
        skillLineAbility: parseCsv(await load("SkillLineAbility")),
        skillLine: parseCsv(await load("SkillLine")),
        spellEffect: parseCsv(await load("SpellEffect")),
        uiMap: await load("UiMap"),
        uiMapAssignment: await load("UiMapAssignment"),
        areaTable: await load("AreaTable"),
        map: await load("Map"),
        skillLineFrFR: await load("SkillLine", "frFR"),
        skillRaceClassInfo: await load("SkillRaceClassInfo"),
        spellName: await load("SpellName"),
        spellLevels: await load("SpellLevels"),
        spellReagents: await load("SpellReagents"),
        itemEffect: await load("ItemEffect"),
        itemXItemEffect: await load("ItemXItemEffect"),
        classicSpellEffect: await table(cacheDir, "SpellEffect", CLASSIC_ERA_BUILD, refresh),
    };
    const lua = luaInterpreter(repoRoot);
    const dump = await dumpQuestieDB(repoRoot, lua, refresh);
    const cmangos = new Cmangos(await cmangosDump(repoRoot, refresh));
    const questie = QUESTIEDB_COMMIT.slice(0, 7);
    const mangos = CMANGOS_COMMIT.slice(0, 7);
    const source = `build ${build}, Classic Era ${CLASSIC_ERA_BUILD}, QuestieDB ${questie}, CMaNGOS ${mangos}`;
    // Wowhead's data, from the committed dataset tools/wowhead.ts fills (tools/data/wowhead).
    const wowheadData = loadDataset();
    // Its "Fished in" tabs.
    const wowheadFishing = new Map<number, WowheadRow[]>();
    for (const [id, page] of foundPages(wowheadData, "item")) {
        const rows = page.tabs["fished-in"];
        if (rows?.length) {
            wowheadFishing.set(id, rows);
        }
    }
    // Its NPC models (`bun run wowhead faces`).
    const wowheadDisplays = new Map<number, number>();
    for (const [id, page] of foundPages(wowheadData, "npc")) {
        if (page.displayID) {
            wowheadDisplays.set(id, page.displayID);
        }
    }
    // Its quest rewards: the items of every quest its list has, the spells of each quest
    // page read (`bun run wowhead quests` reads both).
    const wowheadQuests: WowheadQuests = { items: new Map(), spells: new Map(), pvp: new Set() };
    for (const [id, row] of wowheadData.quests) {
        wowheadQuests.items.set(id, rewardItems(row));
        if (row.type === WOWHEAD_TYPE_PVP) {
            wowheadQuests.pvp.add(id);
        }
    }
    for (const [id, page] of foundPages(wowheadData, "quest")) {
        if (page.rewards) {
            wowheadQuests.spells.set(id, page.rewards.spells);
        }
    }
    const wowheadParts: [string, number][] = [
        ["fishing", wowheadFishing.size],
        ["faces", wowheadDisplays.size],
        ["item rewards", wowheadQuests.items.size],
        ["reward spells", wowheadQuests.spells.size],
    ];
    // The dataset is committed: a part of it missing is a broken checkout, never a reason to
    // write the encyclopedia without it (CMaNGOS's and QuestieDB's Classic data in its place).
    const missing = wowheadParts.filter(([, size]) => size === 0).map(([part]) => part);
    if (missing.length > 0) {
        throw new Error(`tools/data/wowhead holds nothing for ${missing.join(", ")}: restore it (it is committed)`);
    }
    const [fishingItems, faceNpcs, rewardQuests, spellQuests] = wowheadParts.map(([, size]) => size);
    const wowhead =
        `, Wowhead (fishing, ${fishingItems} items; faces, ${faceNpcs} NPCs;` +
        ` item rewards, ${rewardQuests} quests; reward spells, ${spellQuests} quests)`;
    const header =
        `-- Generated by tools/encyclopedia.ts from Forever's DB2 tables (build ${build},` +
        ` Classic Era's ${CLASSIC_ERA_BUILD}),` +
        ` QuestieDB (${questie})${wowhead}, the Dungeon Journal addon's boss loot (${DUNGEONJOURNAL_VERSION})` +
        ` and CMaNGOS (${mangos}). Do not edit.`;
    const journal = await journalBosses(repoRoot, refresh);
    const { files, counts, dropped, chances, qualities, fishing, faces, rewards, spells, quests, unplaced, journal: journalCounts } = generate(
        dump,
        tables,
        cmangos,
        wowheadFishing,
        wowheadDisplays,
        wowheadQuests,
        journal.bosses,
        header,
    );

    const outputDir = path.join(repoRoot, OUTPUT);
    await mkdir(outputDir, { recursive: true });
    const paths = [...files.keys()].map((name) => path.join(outputDir, name));
    for (const [name, content] of files) {
        await writeFile(path.join(outputDir, name), content);
    }
    // StyLua's layout, so `bun run lint` passes on the generated files.
    spawn(["stylua", ...paths], repoRoot);

    let total = 0;
    for (const file of paths) {
        const { size } = await stat(file);
        total += size;
        console.log(`${path.relative(repoRoot, file)}: ${(size / 1024).toFixed(0)} KB`);
    }
    console.log(`total: ${(total / 1024 / 1024).toFixed(2)} MB (${source})`);
    console.log(`QuestieDB's export ran in ${lua} (${luaVersion(lua, repoRoot)})`);
    console.log(Object.entries(counts).map(([what, count]) => `${what}: ${count}`).join(", "));
    console.log(`left out: ${JSON.stringify(dropped)}`);
    console.log(`drop pairs (both directions): ${JSON.stringify(chances)}`);
    console.log(`qualities outside ItemSparse: ${JSON.stringify(qualities)}`);
    console.log(`Dungeon Journal ${DUNGEONJOURNAL_VERSION}: ${JSON.stringify(journalCounts)}, shared loot of unknown bosses: ${journal.unknownShared}`);
    console.log(`spells: ${JSON.stringify(spells)}`);
    console.log(`quests' tags and requirements: ${JSON.stringify(quests)}`);
    console.log(`fished items' places: ${JSON.stringify(fishing)}`);
    console.log(`NPCs' faces: ${JSON.stringify(faces)}`);
    console.log(`quests' item rewards: ${JSON.stringify(rewards)}`);
    const unplacedAreas = [...unplaced]
        .map(([area, placed]): [number, number] => [area, placed.size])
        .sort((a, b) => b[1] - a[1] || a[0] - b[0])
        .map(([area, size]) => `${area}×${size}`);
    console.log(`areas on no map (AreaID×entries): ${unplacedAreas.join(", ") || "none"}`);
}

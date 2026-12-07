// Generates encyclopedia/*.lua, the files of the load-on-demand addon
// ForeverEnhancedEncyclopedia: the NPCs, quests, objects and spells of
// `interface.encyclopedia`, and the items' relations to them. They fill the feature's Data through the addon's
// global (they don't share its namespace), once it loads them (database.lua).
//
// Item IDs are the Forever client's: those of ItemSparse, plus those of Item that QuestieDB
// knows (the client fetches them from the server: QuestieDB's live traces saw them drop) or
// that EG Link's item_hotfixes name (the server sent their ItemSparse row: status valid, never
// removed or invalid, see below).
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
// its synthetic continent and world areas. A quest's tags come from its type (the client's
// QuestInfo: Elite, Dungeon, Raid, PvP), EG Link's for a quest it describes (see below), else
// CMaNGOS's (quest_template.Type 1, elite, of the quest it names the same) and Wowhead's
// (its quest list's type 41, PvP: a battleground's turn-ins in cities, world PvP); from its
// zone too (a dungeon, raid or battleground, by the instance type of the dungeon's Map; a
// dungeon's zone with a Raid type is a raid's, Gnomeregan's); `repeatable` from QuestieDB's
// specialFlags (bit 0), or EG Link's word. The items its objectives need are QuestieDB's
// (but those EG Link's leave out or add, below), which doesn't say how many: the count is EG Link's
// (its objectives), else CMaNGOS's (ReqItemCount, of the quest it names the same, for an item it
// asks for too).
// A quest QuestieDB files under a category (its zoneOrSort negative: a class, a profession,
// a holiday) names it (SORTS, from the client's QuestSort), its zone then being its first
// placed starter's (else ender's). A few it files under a zone are a category's by their
// name (CATEGORY_BY_NAME: the cloth donations, Reputation's; the Darkmoon Faire's coupon),
// and keep that zone.
// What a quest asks of the character comes from QuestieDB too: the races it is for (only
// when some, not all, of a faction's; EG Link's first, see below), the quests it excludes
// (exclusiveTo), the quest it is a breadcrumb for, the profession skill, the reputation (at
// least, below) and the maximum level it needs.
//
// EG Link (tools/eglink.ts: Efficient Games' crowdsourced records of what the Forever server
// says, CC BY 4.0, pinned at EGLINK_COMMIT; line 2 of every file gives the credit its licence
// asks for, EGLINK_NOTICE) comes first for a quest the server described to a
// player (its quests, by ID: the server's own, so no name is compared; a name it changed,
// "Chastise" for A Lack of Fear, stays QuestieDB's with its French one):
//   - its level and required level, but a level of 0 or less (scaled) and a required level of
//     0, 1 or above MAX_PLAYER_LEVEL, which leave QuestieDB's;
//   - its races and side, from its race mask (ChrRaces.PlayableRaceBit, as QuestieDB's
//     requiredRaces), but a mask of every race (EVERY_RACE_MASK: also sent for quests of one
//     faction) or of none of Forever's, which leaves QuestieDB's;
//   - how many of each item its objectives need, else CMaNGOS's, and when they need some, which:
//     QuestieDB's items they don't name are left out (Seasoned Wolf Kabobs no longer asks for
//     Stormwind Seasoning Herbs) and theirs QuestieDB lacks added (Three Kings of Flame's Ash of
//     Asharell; objectiveItems), but the item the quest gives when taken (a letter to deliver,
//     which QuestieDB lists on 3 quests only: no one looks for it);
//   - its item rewards (those given and those to choose from), when it lists some: the
//     server describes 159 quests with none that Wowhead lists some for, QuestieDB too for
//     most (Coldridge Valley Mail Delivery's profession books: given some other way, unmeasured),
//     so one listing none takes Wowhead's (see below), else QuestieDB's; but not an item the
//     client names as gone (GONE_ITEM_NAMES: Metzen the Reindeer's 5 DEPRECATED ITEM);
//   - its objectives text, its codes read ($B a new line, $1oa the first objective's amount),
//     but a placeholder (PLACEHOLDER_OBJECTIVES) or one with a code left unread (naming the
//     player: $n, $g), which leave
//     QuestieDB's (objectivesText: QuestieDB's still asks for 6 discolored worg hearts where the
//     server asks for 3);
//   - its reward spells (encyclopedia/spells.ts);
//   - its type (questInfoId) in place of CMaNGOS's and Wowhead's;
//   - `repeatable`, added to QuestieDB's flag when the quest has the daily or weekly flag, a
//     scan found it repeatable or with a frequency, or an NPC offered it as such; nothing in
//     it says a quest doesn't repeat.
// Its next quest fills the one QuestieDB doesn't name (QuestieDB's chains first), but one that
// comes before the quest (comesBefore: A Second Home's, the undead paladin's first class quest).
// A quest QuestieDB names nothing starting or ending is revived when EG Link saw an NPC or object
// QuestieDB has give it and one end it (reviveQuests). EG Link never adds a quest QuestieDB
// lacks: it holds test quests (the run counts those the server describes that it saw given
// and ended). Its prerequisites (the quests every character taking one had done) aren't
// written: QuestieDB's chains stay (at EGLINK_COMMIT they contradict none of its previous, and 5
// previousAny); they only tell a next that comes before its quest.
// It comes first for what NPCs, objects and items are too, on the entries the other sources
// keep (it never makes one exist):
//   - an NPC's rank, creature type, family and display, from its creature_details (the server's
//     answer for the creature), and its health, from its combat logs (creatureFields: its
//     classification is QuestieDB's rank, its display the likeliest Forever's client has, its
//     health only when seen at both ends of QuestieDB's level range); else CMaNGOS's, below
//     (but a health EG Link contradicts);
//   - what a vendor sells, for one whose list it saw: its items, and of QuestieDB's only those a
//     visit may not show, in limited stock or under a condition (CMaNGOS's npc_vendor), or, at a
//     vendor it saw once, that every other vendor of its title sells, the rest taken off
//     (vendorSales: but equipment of classes no player seeing the list was, which the merchant
//     window hides, unless the vendor's stock was replaced); a vendor it didn't see sells what
//     QuestieDB lists;
//   - an object's type and data (its lock, its spell focus: the skill its lock asks still from
//     Forever's Lock and LockType), from its object_details (objectRows), else CMaNGOS's (and
//     CMaNGOS's for a spell focus it names none for where CMaNGOS names one: Idol Oven Fire);
//   - the name of an item without an ItemSparse row, the one the server sent for its row
//     (item_hotfixes, status valid: Gypsy Buckler is Nomad Buckler), else QuestieDB's;
//   - loot (encyclopedia/loot.ts, measuredLoot: only where enough kills, windows and drops back
//     it): the chance an NPC's corpse, an object or a container gives an item, before CMaNGOS's
//     (not of an item a creature's CMaNGOS loot gives only through references: keepClassicChances);
//     the items a dungeon boss's encounter rolled for, through its one boss (but those another
//     NPC of its dungeon drops: the encounter's other creatures' loot); and the pairs it saw
//     that QuestieDB and CMaNGOS lack (Forever's own drops: those CMaNGOS's loot lacks too seen
//     MEASURED_PAIR_DROPS times, by MEASURED_PAIR_PLAYERS players or MEASURED_DROPS times, never
//     of an item the server marks removed or not shown yet), added to theirs. Where an
//     item is fished comes after Wowhead's (fishedIn).
// NPC levels stay QuestieDB's: EG Link's are only the levels players met.
//
// Entries nothing ties to the game world are left out: NPCs and objects with no spawn,
// quest, drop, sale or content (totems, spell visuals, placeholders, doodads), quests
// with neither a starter nor an ender (unused and not yet implemented ones), quests the
// game retired (RETIRED_QUEST_TEXT), and the IDs they and anything else name nothing for
// in every list. So are the Classic mailboxes Forever gave a new ID (replacedMailboxes).
//
// Every client item has a record: its name and quality from ItemSparse (else EG Link's, else
// QuestieDB's name, and CMaNGOS's quality, when CMaNGOS names it as either), its French name from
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
// ID, Classic values to check in game: drop chances (encyclopedia/loot.ts) where EG Link's are too few, the NPCs
// dropping an item QuestieDB lists none for (its loot tables, references followed: raid
// bosses' shared loot, cloth; only items and NPCs it names as Forever does), where
// items are fished (its fishing loot, by AreaID) and how likely (else only that they are,
// for those QuestieDB's traces saw fished; Wowhead's Forever counts and EG Link's first, see below),
// and, for what EG Link lacks, creature type, family, display (when Forever's
// CreatureDisplayInfo has it) and health (only when CMaNGOS's levels are Forever's, and EG Link
// saw no other in that range), and an
// object's type and the skill its lock asks (Forever's Lock and LockType); and the vendor
// items it sells in limited stock or under a condition (above). Placeholder NPCs (triggers, kill credits) and
// objects with nothing but a position (scenery) are left out; a spell focus object names
// its focus (FOCI: its name and the professions, by their Apprentice spell, whose recipes
// need it). A French name is written only where it differs from the English one.
//
// The Dungeon Journal addon's boss loot (tools/dungeonjournal.ts: one pinned release, only
// which boss drops which item) adds the NPCs it lists an item under to those above: Forever's
// own dungeon loot, kept by hand and checked in game. No chance comes with it: EG Link's (its
// corpses, else its rolls) where it measured one, else CMaNGOS's.
//
// Spells (encyclopedia/spells.ts): those a player learns from Forever's SkillLineAbility,
// unnamed (the client names them at run time), with their skill line (SKILLS, its French
// name in NAMES), classes, level, the trainers teaching them and their cost (EG Link's
// trainers for those it saw, its prices for the others too; CMaNGOS's npc_trainer for the
// trainers it didn't see, through Classic Era's client's teaching spells, CLASSIC_ERA_BUILD), the
// items teaching them (Forever's ItemEffect), the quests rewarding them (EG Link's quest
// records, else CMaNGOS's quest_template), and a recipe's product and reagents.
// Items, NPCs and quests link back (createdBy, teaches, reagentFor, rewardSpells); items
// also name the quests whose objectives need them (requiredFor), and quests the quests
// they open (unlocks: those listing them as previous or previousAny, and their next), for
// quest chains.
//
// Hunter pets (encyclopedia/pets.ts): the beasts a hunter tames (the server's flag in EG Link's
// creature_details, else CMaNGOS's; a beast of a pet family that neither knows), the abilities
// each teaches (CMaNGOS's PetSpellDataId, through Classic Era's client's CreatureSpellData),
// each pet spell's copy the hunter knows it by (Beast Training's) and the beasts teaching it, and
// the families: their diet and abilities (Forever's CreatureFamily and SkillLineAbility), their
// health, armor and damage (CMaNGOS's pet_familystats).
//
// Wowhead's Forever pages, read beforehand into the committed dataset tools/data/wowhead
// (tools/wowhead/dataset.ts, with Wowhead's permission), fill what EG Link doesn't cover yet
// (the run says how many values are Wowhead's alone; measured at EGLINK_COMMIT):
//   - where items are fished on Forever itself (`bun run wowhead fished`): for an item whose
//     page has a "Fished in" tab, its zones (AreaIDs) and chances (catches of it out of catches
//     there) replace CMaNGOS's, EG Link's adding the zones Wowhead doesn't place it in
//     (fishedIn, which says why Wowhead comes first: 516 items' places are Wowhead's, none
//     EG Link's);
//   - the models of NPCs EG Link and CMaNGOS don't know (Forever's own) or whose model Forever
//     lacks (`bun run wowhead faces`): an NPC's display is EG Link's, else CMaNGOS's, else
//     Wowhead's, when Forever's CreatureDisplayInfo has it (65 NPCs', 14 of them dungeon and
//     raid bosses, EG Link lacking every one);
//   - its quest list (`bun run wowhead quests`): the item rewards (those given and those to
//     choose from) of a quest EG Link lacks or lists none for, in place of QuestieDB's (they
//     differ on 166 quests, 164 of them ones the server lists none for: Craftsman's Writs' Coin
//     Pouches added, Season of Discovery's Comprehension Charms taken off), and the PvP type of
//     a quest EG Link doesn't describe (6 quests: the Darkspear Islands ones).
// Its quest pages are not read: EG Link's quest records give every reward spell they gave
// (without them, none of the encyclopedia's values changes).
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
import { EGLINK_NOTICE, EGLINK_SOURCE, type EgLink, loadEgLink, type Quest as EgQuest } from "./eglink";
import { type Counts, count, listOf, sorted } from "./encyclopedia/lists";
import { collectPets, type PetCandidate, type PetRows, type PetTables } from "./encyclopedia/pets";
import {
    keepClassicChances,
    Loot,
    MEASURED_DROPS,
    type MeasuredChances,
    type MeasuredLoot,
    measuredLoot,
    percent,
} from "./encyclopedia/loot";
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
// Its droppedBy is WORLD_DROP instead, and no NPC lists it in its drops. Only QuestieDB's or
// CMaNGOS's NPCs count: those EG Link's loot adds, a few players' kills, make no world drop
// (Green Hills of Stranglethorn's Pages 4 and 24 have 100, and one EG Link saw).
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

// Item.ClassID of equipment: weapons and armor.
const EQUIPMENT_CLASSES = new Set([2, 4]);
// ItemSparse.AllowableClass bits (classID - 1) of the classes Forever's players are: warrior,
// paladin, hunter, rogue, priest, shaman, mage, warlock, druid.
const FOREVER_CLASSES = 0x5df;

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
// Names saying an item is gone ("DEPRECATED ITEM", "Unused Feathered Gauntlets"): no reward to
// show, though the server lists one (Metzen the Reindeer's 5 DEPRECATED ITEM). Not the rest of
// UNUSED_ITEM_NAMES: real rewards match them (High Test Eternium Fishing Line).
const GONE_ITEM_NAMES = [/dep[rt]ecated/i, /\bunused\b/i];
const isGoneItemName = (name: string) => GONE_ITEM_NAMES.some((pattern) => pattern.test(name));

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
const OBJECT_MAILBOX = 19;
// Objects players use, kept even with nothing else to show: spell foci a profession's
// recipes need (cooking fires, anvils, forges; data0 is their SpellFocusObject),
// mailboxes, meeting stones.
const SERVICE_OBJECT_TYPES = new Set([OBJECT_SPELL_FOCUS, OBJECT_MAILBOX, 23]);
// A mailbox EG Link doesn't describe whose every spot is this close to one of the same name it
// describes is the Classic ID Forever's took the place of: both would show at one spot (at
// 2a8e1ca, the 11 such stand 0 to 4.3 yards from theirs).
const REPLACED_MAILBOX_YARDS = 10;

// Placeholder NPCs (triggers, kill credits, event generators), left out unless they start
// or end a quest: CMaNGOS's invisible trigger display (11686: its NPCs here are all
// triggers and quest doodads, at QUESTIEDB_COMMIT) or invisible flag (ExtraFlags 0x80),
// else a name only placeholders have, QuestieDB's or EG Link's (Generic Hunter Pet). Not
// "Dummy" (training dummies are real), nor the not-selectable flag (ambient birds, statues,
// Nefarian), nor displays 7804 and 13069 (towers, crystals).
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
    /^Generic\b/,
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
// LockType.Verb_lang of the lock types anyone opens with, no skill asked (Open, Open Kneeling).
const LOCK_VERB_OPEN = "Open";
// Lock.Action_<n> of a slot that unlocks (a key, Pick Lock): the lock's Open slots then only
// open what it unlocked (a locked chest).
const LOCK_ACTION_UNLOCK = 1;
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
// The tags a quest's type (the client's QuestInfo, by its InfoName) gives: read from the
// table, so that IDs are the client's (EG Link's questInfoId, Wowhead's type).
const QUEST_INFO_TAGS = new Map([
    ["Elite", "elite"],
    ["Dungeon", "dungeon"],
    ["Raid", "raid"],
    ["PvP", "pvp"],
]);
// The quest flags of daily and weekly quests (EG Link's flags: every quest a scan found daily
// in a player's log has the daily one, measured).
const QUEST_FLAG_DAILY = 0x1000;
const QUEST_FLAG_WEEKLY = 0x8000;
// EG Link's race mask allowing every race: the server sends it for quests of one faction too
// (2304 of those QuestieDB gives a side, at EGLINK_COMMIT), so it says nothing.
const EVERY_RACE_MASK = 0xffffffffffffffffn;
// The highest level a quest can ask for, Forever's level cap: a required level above it from
// EG Link (100, With Wind Beneath Your Wings, where QuestieDB says 30) is left for QuestieDB's.
const MAX_PLAYER_LEVEL = 60;
// What the game gives as the objectives of a quest it retired, the only thing telling one
// apart: no source flags them (Season of Discovery's Hinterlands and Feralas missions).
const RETIRED_QUEST_TEXT = "This quest is no longer available within the game.";
// What the server sends as the objectives of a quest it has no text for (EG Link's quests.enUS):
// QuestieDB's stays.
const PLACEHOLDER_OBJECTIVES = [/^temp text\b/i, /^<NO LOG DESCRIPTION>$/, /^\[PH\]/];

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
type Tables = SpellTables &
    PetTables & {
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
    questInfo: string;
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
    "npc_vendor",
    "npc_vendor_template",
    "quest_template",
    "pet_familystats",
] as const;

/** How CMaNGOS has a vendor sell an item: in limited stock (maxcount), under a condition (an event's). */
type VendorItem = { limited: boolean; conditional: boolean };

/** What CMaNGOS knows of the creatures, game objects, items and loot, by their IDs. */
class Cmangos {
    readonly creatures: Map<number, Row>;
    readonly gameobjects: Map<number, Row>;
    readonly items: Map<number, Row>;
    readonly quests: Map<number, Row>;
    /** What trainers teach and quests reward (encyclopedia/spells.ts). */
    readonly spellRows: SpellRows;
    /** What families are like and beasts teach (encyclopedia/pets.ts). */
    readonly petRows: PetRows;
    private readonly loot: Loot;
    /** What each vendor sells (npc_vendor, and npc_vendor_template through VendorTemplateId), by NPC, then item. */
    private readonly vendors = new Map<number, Map<number, VendorItem>>();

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
        this.petRows = { creatures: this.creatures, familyStats: tables.pet_familystats };
        const vendorRows = (rows: Row[]) => {
            const byEntry = new Map<number, Map<number, VendorItem>>();
            for (const row of rows) {
                const sold = byEntry.get(Number(row.entry)) ?? new Map<number, VendorItem>();
                const item = { limited: Number(row.maxcount) > 0, conditional: Number(row.condition_id) > 0 };
                byEntry.set(Number(row.entry), sold.set(Number(row.item), item));
            }
            return byEntry;
        };
        const own = vendorRows(tables.npc_vendor);
        const templates = vendorRows(tables.npc_vendor_template);
        for (const [id, creature] of this.creatures) {
            const sold = new Map([
                ...(templates.get(Number(creature.VendorTemplateId)) ?? []),
                ...(own.get(id) ?? []),
            ]);
            if (sold.size > 0) {
                this.vendors.set(id, sold);
            }
        }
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

    /** How CMaNGOS has the vendor sell the item, or undefined when it doesn't have it sell the item. */
    vendorItem(npcID: number, itemID: number): VendorItem | undefined {
        return this.vendors.get(npcID)?.get(itemID);
    }

    npcLoot(npcID: number) {
        const lootID = Number(this.creatures.get(npcID)?.LootId ?? 0);
        return lootID > 0 ? this.loot.chances("creature", lootID) : undefined;
    }

    /** The items a creature's loot gives only through references (Loot.referencedOnly). */
    npcReferencedLoot(npcID: number) {
        const lootID = Number(this.creatures.get(npcID)?.LootId ?? 0);
        return lootID > 0 ? this.loot.referencedOnly("creature", lootID) : undefined;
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
    /** A zone's map (UiMapID) -> the zone's area: the first area without a parent assigned to it. */
    private readonly zoneAreas = new Map<number, number>();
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
        for (const row of assignments) {
            const [area, uiMap] = [integer(row, "AreaID"), integer(row, "UiMapID")];
            if (this.parentArea.get(area) === 0 && !this.zoneAreas.has(uiMap)) {
                this.zoneAreas.set(uiMap, area);
            }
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

    /** The zone (an AreaID without a parent) a zone's map shows, or undefined. */
    zoneArea(uiMap: number): number | undefined {
        return this.zoneAreas.get(uiMap);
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

/**
 * `<skill>:<rank>` of the lock an object opens with, "fishing", or "" (no skill). A lock with
 * a slot anyone opens with and none that unlocks first asks no skill, though another slot names
 * one (Lock 259: Open Kneeling or Herbalism, on quest herbs such as Tomb Weed and Gloom Weed).
 */
function lockSkills(tables: Tables): (row: Row | undefined) => string {
    const locks = new Map(parseCsv(tables.lock).map((row) => [integer(row, "ID"), row]));
    const lockTypes = new Map(parseCsv(tables.lockType).map((row) => [integer(row, "ID"), row.Name_lang]));
    const openTypes = new Set(
        parseCsv(tables.lockType)
            .filter((row) => row.Verb_lang === LOCK_VERB_OPEN)
            .map((row) => integer(row, "ID")),
    );
    const slots = Array.from({ length: LOCK_SLOTS }, (_, i) => i);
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
        if (!lock) {
            return "";
        }
        const opens = (i: number) =>
            integer(lock, `Type_${i}`) === LOCK_KEY_SKILL && openTypes.has(integer(lock, `_Index_${i}`));
        const unlocks = (i: number) => integer(lock, `Action_${i}`) === LOCK_ACTION_UNLOCK;
        if (slots.some(opens) && !slots.some(unlocks)) {
            return "";
        }
        for (let i = 0; i < LOCK_SLOTS; i++) {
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
    /** Where the NPCs' types, families, ranks and health came from. */
    creatures: Counts;
    /** Where the vendors' items came from (vendorSales). */
    sales: Counts;
    /** The classes (AllowableClass, FOREVER_CLASSES' bits) of the equipment only some may use, by item. */
    equipmentClasses: Map<number, number>;
    /** Each object's type and data fields (data0, data1 ...): EG Link's, else CMaNGOS's (objectRows). */
    objectRows: Map<number, Row>;
    /** Where the objects' types came from. */
    objectTypes: Counts;
    /** Where the names of the items ItemSparse lacks came from. */
    itemNames: Counts;
    /** Wowhead's quest rewards and PvP quests (the dataset's quest list). */
    wowheadQuests: WowheadQuests;
    /** Where each quest's item rewards came from, and how they differ from QuestieDB's. */
    rewards: Counts;
    /** EG Link's records (tools/eglink.ts): the quests the Forever server described, and what players saw of them. */
    eglink: EgLink;
    /** The tag each quest type gives (QUEST_INFO_TAGS), by the client's QuestInfo ID. */
    questInfoTags: Map<number, string>;
    /** The NPCs the Dungeon Journal addon lists each item under (journalDroppers). */
    journal: Map<number, number[]>;
    /** EG Link's loot where enough backs it (encyclopedia/loot.ts), with its counts and those of the pairs it adds. */
    measured: MeasuredLoot;
};

/** Wowhead's quests: the items its list gives each quest, and the quests its list types as PvP. */
type WowheadQuests = { items: Map<number, number[]>; pvp: Set<number> };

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
    /** The pairs only EG Link's loot gives (measuredPair), the other sources listing none. */
    measuredOnly: Set<string>;
};

// A pair only EG Link's loot gives, CMaNGOS's lacking it too, needs this many drops: one drop
// alone may be a mistake (294 such pairs seen once, at 2a8e1ca).
const MEASURED_PAIR_DROPS = 2;
// And this many players (Measured's), or MEASURED_DROPS drops: one player's few drops may be a
// one-off (Season of Discovery scrolls one player saw drop twice from low-level creatures: 15
// such pairs at 2a8e1ca).
const MEASURED_PAIR_PLAYERS = 2;

/** A pair's key in Relations' measuredOnly: n (an NPC's drop), o (an object's) or i (a container's). */
const measuredPair = (kind: "n" | "o" | "i", source: number, item: number) => `${kind}${source}:${item}`;

/** The chance EG Link measured of an NPC dropping an item: from its corpses, else its encounter's rolls. */
const measuredDrop = (ctx: Context, npc: number, item: number) =>
    ctx.measured.corpses.get(npc)?.get(item)?.chance ?? ctx.measured.rolls.get(npc)?.get(item)?.chance;

/** The SpellFocusObject a spell focus object is (a cooking fire, an anvil...). */
function focusOf(ctx: Context, row: Row | undefined): number | undefined {
    const id = row && Number(row.type) === OBJECT_SPELL_FOCUS ? Number(row.data0) : 0;
    return ctx.foci.has(id) ? id : undefined;
}

/**
 * IDs as `<id>:<chance>`, or `<id>` when no source knows the pair's chance: EG Link's
 * (`measured`), else CMaNGOS's (`classic`).
 */
function withChances(
    ctx: Context,
    ids: number[],
    measured: (id: number) => number | undefined,
    classic: (id: number) => number | undefined,
): string {
    return ids
        .map((id) => {
            const server = measured(id);
            const fallback = classic(id);
            const value = server ?? fallback;
            const known = value !== undefined && value > 0;
            const from = server ? "with a chance from EG Link" : known ? "with a chance from CMaNGOS" : "without";
            count(ctx.chances, from);
            if (server && fallback) {
                count(ctx.chances, "EG Link's in place of CMaNGOS's");
            }
            return known ? `${id}:${percent(value)}` : String(id);
        })
        .join(",");
}

/**
 * The name the server sent for an item's ItemSparse row (EG Link's item_hotfixes with the status
 * valid), or undefined: never one it said is removed or not shown yet (invalid).
 */
function hotfixName(ctx: Context, id: number): string | undefined {
    const hotfix = ctx.eglink.itemHotfixes.get(id);
    return hotfix?.status === "valid" && hotfix.name ? hotfix.name : undefined;
}

/** An item's name: ItemSparse's, else the one the server sent for its row, else QuestieDB's. */
function itemName(ctx: Context, sparse: Map<number, Row>, id: number): string {
    const row = sparse.get(id);
    return row ? row.Display_lang : (hotfixName(ctx, id) ?? ctx.dump.items[id]?.name ?? "");
}

/** The client's items: ItemSparse's, and those of Item QuestieDB knows or the server named (hotfixName). */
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
    for (const id of sorted([...inClient])) {
        if (!items.has(id) && hotfixName(ctx, id) !== undefined) {
            items.add(id);
            count(ctx.itemNames, "items only EG Link's hotfixes name (QuestieDB lacks them)");
        }
    }
    return items;
}

const isRetired = (quest: Quest) =>
    quest.objectivesText?.length === 1 && quest.objectivesText[0].trim() === RETIRED_QUEST_TEXT;

/** The NPCs, objects and items QuestieDB has. */
type Known = { npcs: Set<number>; objects: Set<number>; items: Set<number> };

/** Whether QuestieDB names something it has starting or ending the quest. */
function startedOrEnded({ npcs, objects, items }: Known, quest: Quest): boolean {
    return (
        has(npcs, quest.startNpcs) ||
        has(objects, quest.startObjects) ||
        has(items, quest.startItems) ||
        has(npcs, quest.endNpcs) ||
        has(objects, quest.endObjects)
    );
}

/** The NPCs and objects EG Link saw giving (start...) and ending (end...) each quest. */
type Givers = { startNpcs: number[]; startObjects: number[]; endNpcs: number[]; endObjects: number[] };

function egLinkGivers(eglink: EgLink): Map<number, Givers> {
    const givers = new Map<number, Givers>();
    const add = (quest: string, field: keyof Givers, id: number) => {
        const entry = givers.get(Number(quest)) ?? { startNpcs: [], startObjects: [], endNpcs: [], endObjects: [] };
        entry[field].push(id);
        givers.set(Number(quest), entry);
    };
    for (const [kind, seen] of [
        ["Npcs", eglink.npcs.npcs],
        ["Objects", eglink.npcs.objects],
    ] as const) {
        for (const [id, entry] of seen) {
            Object.keys(entry.offers ?? {}).forEach((quest) => add(quest, `start${kind}`, id));
            Object.keys(entry.takes ?? {}).forEach((quest) => add(quest, `end${kind}`, id));
        }
    }
    return givers;
}

/**
 * Revives the quests QuestieDB names nothing starting or ending, when EG Link saw an NPC or
 * object QuestieDB has give one and another end it: they are written into QuestieDB's records
 * (the quest's starters and enders, their questStarts and questEnds), so that every step below
 * keeps them as the others. Returns how many it revived, and how many quests QuestieDB lacks
 * the server describes and EG Link saw given and ended (never added: EG Link holds test quests,
 * so they are only counted, to look at after a bump).
 */
function reviveQuests(ctx: Context, items: Set<number>): { revived: number; unknown: number } {
    const givers = egLinkGivers(ctx.eglink);
    const given = (seen: Givers | undefined) =>
        seen !== undefined &&
        seen.startNpcs.length + seen.startObjects.length > 0 &&
        seen.endNpcs.length + seen.endObjects.length > 0;
    const known = { npcs: idSet(ctx.dump.npcs), objects: idSet(ctx.dump.objects), items };
    let revived = 0;
    for (const [id, quest] of entries(ctx.dump.quests)) {
        const seen = givers.get(id);
        if (isRetired(quest) || startedOrEnded(known, quest) || !seen) {
            continue;
        }
        const found: Givers = {
            startNpcs: seen.startNpcs.filter((npc) => known.npcs.has(npc)),
            startObjects: seen.startObjects.filter((object) => known.objects.has(object)),
            endNpcs: seen.endNpcs.filter((npc) => known.npcs.has(npc)),
            endObjects: seen.endObjects.filter((object) => known.objects.has(object)),
        };
        if (!given(found)) {
            continue;
        }
        Object.assign(quest, found);
        const link = (entry: Npc | GameObject, field: "questStarts" | "questEnds") => {
            entry[field] = [...(entry[field] ?? []), id];
        };
        found.startNpcs.forEach((npc) => link(ctx.dump.npcs[npc], "questStarts"));
        found.startObjects.forEach((object) => link(ctx.dump.objects[object], "questStarts"));
        found.endNpcs.forEach((npc) => link(ctx.dump.npcs[npc], "questEnds"));
        found.endObjects.forEach((object) => link(ctx.dump.objects[object], "questEnds"));
        revived++;
    }
    let unknown = 0;
    for (const id of ctx.eglink.quests.keys()) {
        if (!ctx.dump.quests[id] && ctx.eglink.questScan.described.has(id) && given(givers.get(id))) {
            unknown++;
        }
    }
    return { revived, unknown };
}

/** Quests something starts or ends, but for those the game retired. */
function selectQuests(ctx: Context, items: Set<number>): Set<number> {
    const known = { npcs: idSet(ctx.dump.npcs), objects: idSet(ctx.dump.objects), items };
    const quests = new Set<number>();
    for (const [id, quest] of entries(ctx.dump.quests)) {
        if (isRetired(quest)) {
            count(ctx.dropped, "retired quests");
        } else if (startedOrEnded(known, quest)) {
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

/** The items EG Link's quest rewards (those given and those to choose from), each once, by ID. */
function egRewardItems(quest: EgQuest | undefined): number[] {
    const pairs = [...(quest?.rewards.items ?? []), ...(quest?.rewards.choices ?? [])];
    return sorted([...new Set(pairs.map((pair) => pair.itemId).filter((item) => item > 0))]);
}

/**
 * The quests rewarding each item, ascending: EG Link's rewards (the Forever server's) for the
 * quests it lists some for, else Wowhead's (Forever's own) for the quests its list has, else
 * QuestieDB's. EG Link listing none isn't taken for none: the server describes quests with no
 * reward that Wowhead and QuestieDB both list some for (Coldridge Valley Mail Delivery's books).
 * Of EG Link's, an item the client names as gone (GONE_ITEM_NAMES) is left out.
 */
function rewardingQuests(
    ctx: Context,
    items: Set<number>,
    quests: Set<number>,
    sparse: Map<number, Row>,
): Map<number, number[]> {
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
        const described = ctx.eglink.quests.get(quest);
        const server = egRewardItems(described);
        const listed = ctx.wowheadQuests.items.get(quest);
        const known = questie.get(quest) ?? [];
        const same = (a: number[], b: number[]) => a.join(",") === b.join(",");
        let rewards = known;
        let source = "from QuestieDB";
        if (server.length > 0) {
            const gone = server.filter((item) => isGoneItemName(itemName(ctx, sparse, item)));
            if (gone.length > 0) {
                count(ctx.rewards, "EG Link's items the client names as gone (left out)", gone.length);
            }
            const shown = server.filter((item) => !gone.includes(item));
            rewards = idList(items, shown, ctx.dropped, "items");
            source = "from EG Link";
            if (listed) {
                const agree = same(server, listed);
                count(ctx.rewards, agree ? "EG Link's are Wowhead's" : "EG Link's differ from Wowhead's");
            }
        } else if (listed) {
            rewards = idList(items, listed, ctx.dropped, "items");
            source = described ? "from Wowhead (EG Link lists none)" : "from Wowhead (EG Link lacks the quest)";
            if (!same(rewards, known)) {
                const why = described ? "EG Link lists none" : "EG Link lacks the quest";
                count(ctx.rewards, `Wowhead's alone (QuestieDB's differ, ${why})`);
            }
        }
        count(ctx.rewards, rewards.length === 0 ? "none" : source);
        const added = rewards.some((item) => !known.includes(item));
        const removed = known.some((item) => !rewards.includes(item));
        if (added || removed) {
            const change = added && removed ? "changed" : added ? "added to" : "taken from";
            count(ctx.rewards, `QuestieDB's ${change}`);
        }
        for (const item of rewards) {
            listOf(rewardFrom, item).push(quest);
        }
    }
    return rewardFrom;
}

/**
 * The NPCs selling each item, unsorted. A vendor whose list EG Link saw sells what it listed
 * (every build's, an item listed once staying listed), and of QuestieDB's items only those a
 * visit may not show: those CMaNGOS sells in limited stock (gone from the list once sold out,
 * EG Link's `limited` at any vendor too) or under a condition (an event's: Love Is in the Air's
 * tokens at innkeepers), and at a vendor EG Link saw once, those every other vendor of its title
 * (QuestieDB's subName) it saw sells: one visit's list may be partial (Burbik Gearspanner's lacked
 * the dyes, Fishing Pole and Skinning Knife Edna Mullby, the other Trade Supplier, sells), while
 * an item some of them don't sell stays off (Mikhail's food and soft drinks: two other bartenders
 * sell only alcohol, as he does). The others QuestieDB lists for it are taken off: the
 * server's lists leave them out (Season of Discovery's Comprehension Charm and Chronoboon
 * Displacer, Classic's items a Forever vendor sells no more). A vendor EG Link didn't see, or saw selling no item
 * (an empty list says nothing), sells what QuestieDB lists.
 * The merchant window shows a character only the equipment its class may use (Blizzard's code on
 * the forever branch, unmeasured in game: MerchantFrame_OnShow sets the class filter at every
 * opening, the MerchantFilterDisabled game rule hiding the dropdown changing it), and EG Link's
 * lists agree: a vendor's holds the equipment of the classes its players were (Pix Xizzix's, from
 * shamans, hunters and warriors, only their belts of Forever's nine). Equipment only some classes
 * use (ItemSparse's AllowableClass) missing from it is taken off only when the list holds
 * equipment only those classes use, which a player of one of them saw (Lady Palanseer's
 * Warlord's Plate, a warrior having seen her Premier Mortarplate), else kept (Pix Xizzix's
 * priests' belt), but when the list holds none of QuestieDB's equipment for the classes its
 * players were: the vendor's stock was replaced, the other classes' too (Lady Palanseer's Classic
 * sets, Forever's Premier ones in their place).
 */
function vendorSales(ctx: Context, items: Set<number>): Map<number, number[]> {
    const npcs = idSet(ctx.dump.npcs);
    const listed = new Map<number, Set<number>>();
    const limited = new Set<number>();
    // Whether a player of one of `classes` saw a vendor's list: it holds equipment only they use.
    const seenBy = (seen: Set<number>, classes: number) =>
        [...seen].some((id) => {
            const usable = ctx.equipmentClasses.get(id);
            return usable !== undefined && (usable & ~classes) === 0;
        });
    for (const [npc, vendor] of ctx.eglink.vendors) {
        for (const entry of Object.values(vendor.entries ?? {})) {
            if (entry.itemId === undefined) {
                continue;
            }
            if (entry.limited) {
                limited.add(entry.itemId);
            }
            if (npcs.has(npc)) {
                listed.set(npc, (listed.get(npc) ?? new Set()).add(entry.itemId));
            }
        }
    }
    // The vendors whose list EG Link saw, by title (QuestieDB's subName).
    const titled = new Map<string, number[]>();
    for (const npc of listed.keys()) {
        const title = ctx.dump.npcs[npc]?.subName;
        if (title !== undefined) {
            listOf(titled, title).push(npc);
        }
    }
    // Whether every other vendor of its title EG Link saw sells the item (and there is one).
    const titleSells = (npc: number, id: number) => {
        const title = ctx.dump.npcs[npc]?.subName;
        const others = (title === undefined ? [] : (titled.get(title) ?? [])).filter((other) => other !== npc);
        return others.length > 0 && others.every((other) => listed.get(other)?.has(id));
    };
    // By vendor, whether its list holds some of QuestieDB's equipment for the classes its players
    // were (false: none, its stock replaced; unset: QuestieDB has none they would see).
    const keepsClassGear = new Map<number, boolean>();
    for (const [id, item] of entries(ctx.dump.items)) {
        const usable = ctx.equipmentClasses.get(id);
        if (usable === undefined) {
            continue;
        }
        for (const npc of item.vendors ?? []) {
            const seen = listed.get(npc);
            if (seen && seenBy(seen, usable)) {
                keepsClassGear.set(npc, (keepsClassGear.get(npc) ?? false) || seen.has(id));
            }
        }
    }
    const sellers = new Map<number, number[]>();
    for (const [id, item] of entries(ctx.dump.items)) {
        for (const npc of items.has(id) ? (item.vendors ?? []) : []) {
            const seen = listed.get(npc);
            const sold = ctx.cmangos.vendorItem(npc, id);
            if (!seen) {
                count(ctx.sales, "QuestieDB's (EG Link didn't see the vendor)");
                listOf(sellers, id).push(npc);
            } else if (seen.has(id)) {
                count(ctx.sales, "QuestieDB's EG Link confirms");
            } else if (sold?.limited || sold?.conditional || limited.has(id)) {
                const why = sold?.conditional ? "conditional" : "limited";
                count(ctx.sales, `QuestieDB's EG Link doesn't list, kept (${why})`);
                listOf(sellers, id).push(npc);
            } else if (ctx.eglink.vendors.get(npc)?.visits === 1 && titleSells(npc, id)) {
                count(ctx.sales, "QuestieDB's EG Link doesn't list, kept (its title's others sell it)");
                listOf(sellers, id).push(npc);
            } else if (
                ctx.equipmentClasses.has(id) &&
                !seenBy(seen, ctx.equipmentClasses.get(id)!) &&
                keepsClassGear.get(npc) !== false
            ) {
                count(ctx.sales, "QuestieDB's EG Link doesn't list, kept (class-filtered)");
                listOf(sellers, id).push(npc);
            } else {
                count(ctx.sales, "QuestieDB's EG Link doesn't list, taken off");
            }
        }
    }
    for (const [npc, seen] of listed) {
        for (const id of sorted([...seen])) {
            if (!items.has(id)) {
                count(ctx.sales, "EG Link's not in the client");
                continue;
            }
            if (!(ctx.dump.items[id]?.vendors?.includes(npc) ?? false)) {
                count(ctx.sales, "EG Link's QuestieDB lacks");
            }
            listOf(sellers, id).push(npc);
        }
    }
    return sellers;
}

function collectRelations(ctx: Context, items: Set<number>, quests: Set<number>, sparse: Map<number, Row>): Relations {
    const npcs = idSet(ctx.dump.npcs);
    const objects = idSet(ctx.dump.objects);
    const relations: Relations = {
        ofItem: new Map(),
        dropsOfNpc: new Map(),
        salesOfNpc: new Map(),
        contentsOfObject: new Map(),
        rewardsOfQuest: new Map(),
        requiredForOfItem: new Map(),
        measuredOnly: new Set(),
    };
    const invert = (into: Map<number, number[]>, list: number[], itemID: number) => {
        for (const id of list) {
            listOf(into, id).push(itemID);
        }
    };
    const rewardFrom = rewardingQuests(ctx, items, quests, sparse);
    const sellers = vendorSales(ctx, items);
    // What EG Link's loot gives, by item: the NPCs (their corpses, their encounters' rolls), the
    // objects and the containers.
    const measuredFrom = (...sources: Map<number, MeasuredChances>[]) => {
        const by = new Map<number, Map<number, { drops: number; players: number }>>();
        for (const from of sources) {
            for (const [source, chances] of from) {
                for (const [item, { drops, players }] of chances) {
                    const droppers = by.get(item) ?? new Map<number, { drops: number; players: number }>();
                    const before = droppers.get(source) ?? { drops: 0, players: 0 };
                    const most = { drops: Math.max(drops, before.drops), players: Math.max(players, before.players) };
                    by.set(item, droppers.set(source, most));
                }
            }
        }
        return by;
    };
    const measured = {
        npcs: measuredFrom(ctx.measured.corpses, ctx.measured.rolls),
        objects: measuredFrom(ctx.measured.objects),
        containers: measuredFrom(ctx.measured.containers),
    };
    // `listed` and the sources EG Link's loot adds to them (`known` ones), those marked
    // measuredOnly: one CMaNGOS's loot lacks too only when seen MEASURED_PAIR_DROPS times, by
    // MEASURED_PAIR_PLAYERS players or MEASURED_DROPS times, and not of an item the server marks
    // removed or not shown yet (item_hotfixes: invalid).
    const classic = {
        n: (npc: number, item: number) => ctx.cmangos.npcLoot(npc)?.get(item),
        o: (object: number, item: number) => ctx.cmangos.objectLoot(object)?.get(item),
        i: (container: number, item: number) => ctx.cmangos.containerLoot(container)?.get(item),
    };
    // Whether an NPC other than `boss` in its dungeon (QuestieDB's zone of each) drops an item, by
    // `listed` or the Dungeon Journal.
    const dungeonOf = (npc: number) => ctx.zones.dungeonArea(ctx.dump.npcs[npc]?.zone);
    const dropsInInstance = (boss: number, id: number, listed: number[]) => {
        const dungeon = dungeonOf(boss);
        return (
            dungeon !== undefined &&
            [...listed, ...(ctx.journal.get(id) ?? [])].some((npc) => npc !== boss && dungeonOf(npc) === dungeon)
        );
    };
    const withMeasured = (kind: "n" | "o" | "i", id: number, listed: number[], known: Set<number>) => {
        const from = { n: measured.npcs, o: measured.objects, i: measured.containers }[kind].get(id) ?? new Map();
        const have = new Set(listed);
        const added = sorted([...from.keys()]).filter((source) => {
            if (!known.has(source) || have.has(source)) {
                return false;
            }
            if ((classic[kind](source, id) ?? 0) > 0) {
                return true;
            }
            // A boss's rolls are its encounter's, whatever creature of it dropped the item: one
            // another NPC of its instance drops (QuestieDB's, CMaNGOS's, the Dungeon Journal's)
            // is that NPC's (Scarlet Commander Mograine's, rolled in High Inquisitor Whitemane's
            // encounter).
            if (kind === "n" && !ctx.measured.corpses.get(source)?.has(id) && dropsInInstance(source, id, listed)) {
                count(ctx.measured.counts, "boss pairs rolled that another NPC of its instance drops (left out)");
                return false;
            }
            const status = ctx.eglink.itemHotfixes.get(id)?.status;
            const { drops, players } = from.get(source);
            const why =
                status !== undefined && status !== "valid"
                    ? `of items the server marks ${status}`
                    : drops < MEASURED_PAIR_DROPS
                      ? "seen once"
                      : players < MEASURED_PAIR_PLAYERS && drops < MEASURED_DROPS
                        ? "seen a few times by one player"
                        : undefined;
            if (why) {
                count(ctx.measured.counts, `pairs only EG Link has, ${why} (left out)`);
            }
            return why === undefined;
        });
        added.forEach((source) => relations.measuredOnly.add(measuredPair(kind, source, id)));
        return added.length > 0 ? sorted([...listed, ...added]) : listed;
    };
    // QuestieDB's items, and those only EG Link's quest rewards, vendors and loot name.
    const related = new Set([
        ...idSet(ctx.dump.items),
        ...rewardFrom.keys(),
        ...sellers.keys(),
        ...measured.npcs.keys(),
        ...measured.objects.keys(),
        ...measured.containers.keys(),
    ]);
    for (const id of sorted([...related])) {
        const item: Item = ctx.dump.items[id] ?? {};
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
        // What EG Link saw drop (from corpses, in a boss's rolls) is Forever's own loot: added to
        // either (but not counted toward a world drop: WORLD_DROP_NPCS).
        const counted = droppers.length;
        droppers = withMeasured("n", id, droppers, npcs);
        // What the Dungeon Journal addon lists under a dungeon boss is Forever's own loot:
        // added to either (an item it lists stays listed under those bosses, however many
        // other NPCs drop it).
        const listed = ctx.journal.get(id) ?? [];
        const known = new Set(droppers);
        const added = listed.filter((npc) => !known.has(npc));
        if (added.length > 0) {
            count(ctx.chances, "items the Dungeon Journal adds NPCs to");
        }
        const worldDrop = counted > WORLD_DROP_NPCS && listed.length === 0;
        droppers = counted > WORLD_DROP_NPCS ? listed : sorted([...droppers, ...added]);
        if (worldDrop) {
            count(ctx.dropped, "world drops");
        }
        const relation: Relation = {
            worldDrop,
            droppedBy: worldDrop ? [] : idList(npcs, droppers),
            inObjects: withMeasured(
                "o",
                id,
                idList(objects, item.objectDrops).filter((object) => object !== FISHING_BOBBER),
                objects,
            ),
            inItems: withMeasured("i", id, idList(items, item.itemDrops), items),
            soldBy: idList(npcs, sorted(sellers.get(id))),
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
            invert(relations.requiredForOfItem, idList(items, objectiveItems(ctx, id, quest)), id);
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
    if (isPlaceholder(npc.name ?? "")) {
        return "placeholder NPCs: name";
    }
    // EG Link's name for a template QuestieDB names otherwise: Generic Hunter Pet, its Cat, is
    // players' hunter pets (its spawns are where they stood, in every city).
    const details = ctx.eglink.creatureDetails.get(id);
    return details && isPlaceholder(details.name) ? "placeholder NPCs: EG Link's name" : undefined;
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
            const drops = relations.dropsOfNpc.get(id) ?? [];
            if (
                !placed.get(id)?.spawns &&
                !questGiver &&
                !relations.salesOfNpc.has(id) &&
                drops.every((item) => relations.measuredOnly.has(measuredPair("n", id, item)))
            ) {
                count(ctx.measured.counts, "NPCs kept by EG Link's drops alone");
            }
        } else {
            count(ctx.dropped, "npcs nothing ties to the game");
        }
    }
    return npcs;
}

/**
 * Each object's type and data fields (data0, data1 ...: its lock, its spell focus), as
 * lockSkills and focusOf read them: EG Link's object_details (the server's) for an object it
 * describes, else CMaNGOS's gameobject_template row. Its loot stays CMaNGOS's (Cmangos's
 * objectLoot reads its own row: a loot ID is CMaNGOS's). A spell focus whose EG Link data0
 * is no SpellFocusObject, where CMaNGOS's is one, keeps CMaNGOS's row: Idol Oven Fire's record
 * reads 2061,15,0 for CMaNGOS's 4,15,2061 (data0 and data2 swapped), the only one at 2a8e1ca.
 */
function objectRows(ctx: Context): Map<number, Row> {
    const rows = new Map<number, Row>();
    for (const id of idSet(ctx.dump.objects)) {
        const described = ctx.eglink.objectDetails.get(id);
        const row = ctx.cmangos.gameobjects.get(id);
        const focusLost =
            described?.type === OBJECT_SPELL_FOCUS &&
            !ctx.foci.has(described.data[0]) &&
            focusOf(ctx, row) !== undefined;
        if (described && !focusLost) {
            const data = Object.fromEntries(described.data.map((value, i) => [`data${i}`, String(value)]));
            rows.set(id, { type: String(described.type), ...data });
        } else if (row) {
            rows.set(id, row);
        }
    }
    return rows;
}

/** Each map's size in yards, across then down (the UiMapAssignment covering it whole). */
function mapYards(tables: Tables): Map<number, Point> {
    const sizes = new Map<number, Point>();
    for (const row of parseCsv(tables.uiMapAssignment)) {
        const whole = [row.UiMin_0, row.UiMin_1, row.UiMax_0, row.UiMax_1].map(Number).join() === "0,0,1,1";
        if (whole && !sizes.has(integer(row, "UiMapID"))) {
            sizes.set(integer(row, "UiMapID"), [
                Math.abs(Number(row.Region_4) - Number(row.Region_1)),
                Math.abs(Number(row.Region_3) - Number(row.Region_0)),
            ]);
        }
    }
    return sizes;
}

/**
 * The Classic mailboxes Forever gave a new ID (Stormwind's Trade District 144131, now 696751):
 * those EG Link doesn't describe whose every spot is within REPLACED_MAILBOX_YARDS of a
 * mailbox of the same name it describes (EG Link saw none of the Classic IDs of the cities').
 */
function replacedMailboxes(ctx: Context, placed: Placed): Set<number> {
    const yards = mapYards(ctx.tables);
    const spots = (id: number) =>
        (placed.get(id)?.spawns ?? "")
            .split("/")
            .filter(Boolean)
            .flatMap((onMap) => {
                const [uiMap, points] = onMap.split("@");
                return points.split(";").map((point) => [Number(uiMap), ...point.split(",").map(Number)]);
            });
    const near = ([map, x, y]: number[], [otherMap, otherX, otherY]: number[]) => {
        const size = yards.get(map);
        return (
            map === otherMap &&
            size !== undefined &&
            Math.hypot(((x - otherX) / 100) * size[0], ((y - otherY) / 100) * size[1]) <= REPLACED_MAILBOX_YARDS
        );
    };
    const mailboxes = [...ctx.objectRows]
        .filter(([, row]) => Number(row.type) === OBJECT_MAILBOX)
        .map(([id]) => ({
            id,
            name: ctx.dump.objects[id]?.name,
            spots: spots(id),
            described: ctx.eglink.objectDetails.has(id),
        }));
    const replaced = new Set<number>();
    for (const { id, name, spots: own, described } of mailboxes) {
        const theirs = mailboxes
            .filter((other) => other.described && other.name === name)
            .flatMap((other) => other.spots);
        if (!described && own.length > 0 && own.every((spot) => theirs.some((other) => near(spot, other)))) {
            replaced.add(id);
        }
    }
    return replaced;
}

/**
 * Objects kept: quest givers, loot, locks, and the objects players use (a profession's
 * spell focus, mailboxes, meeting stones). The others are scenery a position is all we know
 * of: decorations, lampposts, a quest spell's focus no quest names. An object with neither
 * a spawn nor a quest or loot relation shows nothing (a cooking pot nowhere).
 */
function selectObjects(ctx: Context, quests: Set<number>, relations: Relations, placed: Placed): Set<number> {
    const questObjects = questReferences(ctx, quests, (quest) => [quest.startObjects, quest.endObjects]);
    const replaced = replacedMailboxes(ctx, placed);
    const objects = new Set<number>();
    for (const [id, object] of entries(ctx.dump.objects)) {
        const row = ctx.objectRows.get(id);
        const type = row ? Number(row.type) : undefined;
        const service =
            type !== undefined &&
            SERVICE_OBJECT_TYPES.has(type) &&
            (type !== OBJECT_SPELL_FOCUS || (ctx.foci.get(focusOf(ctx, row) ?? 0)?.professions.length ?? 0) > 0);
        const questObject = questObjects.has(id) || has(quests, object.questStarts) || has(quests, object.questEnds);
        const contains = relations.contentsOfObject.has(id);
        if (!object.name && !questObject) {
            count(ctx.dropped, "objects without a name");
        } else if (!questObject && !contains && replaced.has(id)) {
            count(ctx.dropped, "mailboxes Forever gave a new ID");
        } else if (!questObject && !contains && ctx.skill(row) === "" && !service) {
            const why = row ? "scenery" : "unknown to EG Link and CMaNGOS";
            count(ctx.dropped, `objects without use (${why})`);
        } else if (!questObject && !contains && !placed.get(id)?.spawns) {
            count(ctx.dropped, `objects without a spawn or relation (type ${type})`);
        } else {
            objects.add(id);
            const contents = relations.contentsOfObject.get(id) ?? [];
            const measuredOnly = contents.every((item) => relations.measuredOnly.has(measuredPair("o", id, item)));
            const usedAnyway = (ctx.skill(row) !== "" || service) && placed.get(id)?.spawns;
            if (contains && !questObject && measuredOnly && !usedAnyway) {
                count(ctx.measured.counts, "objects kept by EG Link's contents alone");
            }
        }
    }
    return objects;
}

/**
 * Where each item is fished, by zone or subzone (its AreaID), with the map that area is shown
 * on and the chance a catch there is that item: Wowhead's Forever counts for an item it has
 * them for; EG Link's catches (the Forever server's, by zone: encyclopedia/loot.ts) in the zones
 * Wowhead doesn't place the item in; then, for an item Wowhead lacks, CMaNGOS's fishing loot in
 * the zones EG Link doesn't place it in. Wowhead comes first: at EGLINK_COMMIT it counts 5,000 to
 * 115,000 catches in a zone where EG Link counts 30 to 300 (its chances there are off by up to
 * four times, its players fishing for what they seek).
 */
function fishedIn(ctx: Context): Map<number, string[]> {
    type Place = { uiMap: number | undefined; text: string };
    const place = (area: number, chance: number, uiMap = ctx.zones.zone(area, "fishing")): Place => ({
        uiMap,
        text: `${area}${uiMap === undefined ? "" : `@${uiMap}`}:${percent(chance)}`,
    });
    const measured = new Map<number, Place[]>();
    for (const [uiMap, chances] of ctx.measured.fishing) {
        const area = ctx.zones.zoneArea(uiMap);
        if (area === undefined) {
            count(ctx.fishing, "EG Link's zones on no zone's map (left out)");
            continue;
        }
        for (const [item, { chance }] of chances) {
            if (chance === undefined) {
                count(ctx.fishing, "EG Link's places with too few catches (left out)");
            } else {
                listOf(measured, item).push(place(area, chance, uiMap));
            }
        }
    }
    const wowhead = new Map<number, Place[]>();
    for (const [item, rows] of ctx.wowheadFishing) {
        for (const row of rows) {
            const chance = wowheadChance(row);
            if (chance !== undefined && Number(row.id) > 0) {
                listOf(wowhead, item).push(place(Number(row.id), chance));
            }
        }
    }
    const classic = new Map<number, Place[]>();
    for (const area of ctx.cmangos.fishingAreas()) {
        for (const [item, chance] of ctx.cmangos.fishingLoot(area) ?? []) {
            if (chance > 0) {
                listOf(classic, item).push(place(area, chance));
            }
        }
    }
    // `places` but those in `zones` (a place on no map can't be told apart: kept).
    const elsewhere = (places: Place[], zones: Place[]) => {
        const maps = new Set(zones.map((at) => at.uiMap).filter((uiMap) => uiMap !== undefined));
        return places.filter((at) => at.uiMap === undefined || !maps.has(at.uiMap));
    };
    const places = new Map<number, string[]>();
    for (const item of sorted([...wowhead.keys(), ...measured.keys(), ...classic.keys()])) {
        const counted = wowhead.get(item) ?? [];
        const server = elsewhere(measured.get(item) ?? [], counted);
        const fallback = counted.length > 0 ? [] : elsewhere(classic.get(item) ?? [], server);
        const from = [
            counted.length > 0 ? "Wowhead" : "",
            server.length > 0 ? "EG Link" : "",
            fallback.length > 0 ? "CMaNGOS" : "",
        ].filter((source) => source !== "");
        count(ctx.fishing, `from ${from.join(" and ")}`);
        const outweighed = (measured.get(item)?.length ?? 0) - server.length;
        if (outweighed > 0) {
            count(ctx.fishing, "EG Link's places in Wowhead's zones (left out)", outweighed);
        }
        places.set(item, [...counted, ...server, ...fallback].map((at) => at.text));
    }
    return places;
}

/**
 * The equipment (weapons and armor, Item's ClassID) only some of Forever's classes may use:
 * ItemSparse's AllowableClass, of FOREVER_CLASSES' bits, by item.
 */
function equipmentClasses(tables: Tables, sparse: Map<number, Row>): Map<number, number> {
    const classes = new Map<number, number>();
    for (const row of parseCsv(tables.item)) {
        const id = integer(row, "ID");
        const allowed = sparse.get(id);
        const usable = allowed ? integer(allowed, "AllowableClass") & FOREVER_CLASSES : FOREVER_CLASSES;
        if (EQUIPMENT_CLASSES.has(integer(row, "ClassID")) && usable !== 0 && usable !== FOREVER_CLASSES) {
            classes.set(id, usable);
        }
    }
    return classes;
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
 * Counts an item's written pairs that EG Link's loot gives (ctx.measured.counts): those only it
 * has, and those CMaNGOS's loot has too (QuestieDB listing other sources); a boss's rolled items,
 * with a chance or not; the Dungeon Journal's pairs it saw rolled, and those it gives a chance.
 */
function countMeasuredPairs(
    ctx: Context,
    relations: Relations,
    id: number,
    written: { droppedBy: number[]; inObjects: number[]; inItems: number[] },
) {
    const { cmangos } = ctx;
    const kinds: ["n" | "o" | "i", string, number[], (source: number) => number | undefined][] = [
        ["n", "NPC", written.droppedBy, (npc) => cmangos.npcLoot(npc)?.get(id)],
        ["o", "object", written.inObjects, (object) => cmangos.objectLoot(object)?.get(id)],
        ["i", "container", written.inItems, (container) => cmangos.containerLoot(container)?.get(id)],
    ];
    for (const [kind, what, sources, classic] of kinds) {
        for (const source of sources) {
            if (relations.measuredOnly.has(measuredPair(kind, source, id))) {
                const known = (classic(source) ?? 0) > 0;
                const which = known ? "EG Link adds (CMaNGOS's loot has them)" : "only EG Link has";
                count(ctx.measured.counts, `${what} pairs ${which}`);
            }
        }
    }
    const journal = new Set(ctx.journal.get(id) ?? []);
    for (const npc of written.droppedBy) {
        const rolled = ctx.measured.rolls.get(npc);
        if (rolled?.has(id)) {
            const chance = rolled.get(id)?.chance;
            count(ctx.measured.counts, `boss pairs rolled, ${chance === undefined ? "no chance" : "with a chance"}`);
        }
        if (journal.has(npc)) {
            count(ctx.measured.counts, "Dungeon Journal pairs");
            if (rolled?.has(id)) {
                count(ctx.measured.counts, "Dungeon Journal pairs EG Link's rolls confirm");
            }
            if (measuredDrop(ctx, npc, id) !== undefined) {
                count(ctx.measured.counts, "Dungeon Journal pairs with EG Link's chance");
            }
        }
    }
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
    // An item ItemSparse lacks takes CMaNGOS's Classic quality, when CMaNGOS names it as the
    // server or QuestieDB does (an ID Forever reused for another item keeps none; one it
    // renamed, Gypsy Buckler to Nomad Buckler, keeps its own).
    const normalize = (name: string) => name.trim().toLowerCase();
    const classicQuality = (id: number, names: string[]): string => {
        const row = ctx.cmangos.items.get(id);
        if (!row) {
            count(ctx.qualities, "not in CMaNGOS");
            return "";
        }
        if (!names.some((name) => normalize(row.name) === normalize(name))) {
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
        // ItemSparse's name, else the one the server sent for its row, else QuestieDB's.
        const questieName = ctx.dump.items[id]?.name;
        const serverName = row ? undefined : hotfixName(ctx, id);
        const name = row ? row.Display_lang : (serverName ?? questieName ?? "");
        const droppedBy = idList(kept.npcs, relation?.droppedBy, dropped, "npcs");
        const inObjects = idList(kept.objects, relation?.inObjects, dropped, "objects");
        const inItems = idList(kept.items, relation?.inItems, dropped, "items");
        // (after its ID, name and quality)
        const related = [
            !relation
                ? ""
                : relation.worldDrop
                  ? WORLD_DROP
                  : withChances(
                        ctx,
                        droppedBy,
                        (npc) => measuredDrop(ctx, npc, id),
                        (npc) => cmangos.npcLoot(npc)?.get(id),
                    ),
            withChances(
                ctx,
                inObjects,
                (object) => ctx.measured.objects.get(object)?.get(id)?.chance,
                (object) => cmangos.objectLoot(object)?.get(id),
            ),
            withChances(
                ctx,
                inItems,
                (container) => ctx.measured.containers.get(container)?.get(id)?.chance,
                (container) => cmangos.containerLoot(container)?.get(id),
            ),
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
        countMeasuredPairs(ctx, relations, id, { droppedBy: relation?.worldDrop ? [] : droppedBy, inObjects, inItems });
        if (!row) {
            count(
                ctx.itemNames,
                serverName === undefined
                    ? "from QuestieDB"
                    : questieName === undefined || questieName === serverName
                      ? "from EG Link"
                      : "from EG Link, not QuestieDB's",
            );
        }
        const quality = row
            ? String(integer(row, "OverallQualityID"))
            : classicQuality(id, [name, questieName ?? ""].filter((known) => known !== ""));
        lines.push(record([String(id), text(name), quality, ...related]));
    }
    return { lines, names, leftOut };
}

/** What an NPC is: its rank, creature type, family, health at its lowest and highest level, and display. */
type CreatureFields = {
    rank?: number;
    type?: number;
    family?: number;
    health?: [number, number];
    display?: number;
};

/**
 * What an NPC is, the server's word first: EG Link's creature_details (the server's answer
 * for the creature) for its type, family, classification and display, its combat logs for its
 * health; else CMaNGOS's creature_template (else QuestieDB's rank, Wowhead's display):
 *   - rank: EG Link's classification, whose 0 to 4 mean what QuestieDB's rank does (normal,
 *     elite, rare elite, boss, rare: creature_template's Rank), else QuestieDB's (trivial and
 *     minus have no rank of the format);
 *   - display: the likeliest of EG Link's (the first of the likeliest) that Forever's
 *     CreatureDisplayInfo has (the server shows Forever's own models where CMaNGOS names
 *     Classic's), else CMaNGOS's first, else Wowhead's (Forever's own NPCs), when the client has it;
 *   - health: EG Link's, when its combat logs saw the NPC at its lowest and highest level
 *     (QuestieDB's): the least health seen at the lowest, the most seen at the highest (Forever's
 *     is not Classic's: higher than CMaNGOS's for nearly every NPC both have); else CMaNGOS's,
 *     only when its levels are Forever's (they differ for some NPCs) and EG Link saw nothing
 *     else in that range: another health at an end (Young Goretusk: 307 at level 13, CMaNGOS's
 *     273), or one outside CMaNGOS's at a level between. A range half seen otherwise gives none:
 *     the format's two values are the health at each end of the level range.
 */
/** EG Link's creature_details flag (first word) marking a tameable beast. */
const TAMEABLE_FLAG = 0x1;

/**
 * What kind of creature an NPC is, the server's word first: EG Link's creature_details, else
 * CMaNGOS's creature_template. `tameable`: the flag of whichever knows it (CreatureTypeFlags'
 * first bit, the same in both), with where it came from; undefined when neither does.
 */
function creatureKind(
    ctx: Context,
    id: number,
): { type?: number; family?: number; tameable?: { value: boolean; from: string } } {
    const details = ctx.eglink.creatureDetails.get(id);
    if (details) {
        const value = ((details.flags[0] ?? 0) & TAMEABLE_FLAG) !== 0;
        return { type: details.type || undefined, family: details.family || undefined, tameable: { value, from: "EG Link" } };
    }
    const creature = ctx.cmangos.creatures.get(id);
    if (!creature) {
        return {};
    }
    const value = (Number(creature.CreatureTypeFlags) & TAMEABLE_FLAG) !== 0;
    return {
        type: Number(creature.CreatureType) || undefined,
        family: Number(creature.Family) || undefined,
        tameable: { value, from: "CMaNGOS" },
    };
}

function creatureFields(ctx: Context, id: number, npc: Npc, displays: Set<number>): CreatureFields {
    const details = ctx.eglink.creatureDetails.get(id);
    const creature = ctx.cmangos.creatures.get(id);
    const fields: CreatureFields = {};
    const source = (what: string, value: unknown, from: string) => {
        if (value !== undefined) {
            count(ctx.creatures, `${what} ${from}`);
        }
    };

    const classification = details && details.classification <= 4 ? details.classification : undefined;
    source("rank", classification, "from EG Link");
    fields.rank = npc.rank;
    if (classification !== undefined && classification !== (npc.rank ?? 0)) {
        fields.rank = classification;
        count(ctx.creatures, "rank from EG Link, not QuestieDB's");
    }

    const classicType = Number(creature?.CreatureType) || undefined;
    const classicFamily = Number(creature?.Family) || undefined;
    const kind = creatureKind(ctx, id);
    fields.type = kind.type;
    fields.family = kind.family;
    source("type", fields.type, details ? "from EG Link" : "from CMaNGOS");
    source("family", fields.family, details ? "from EG Link" : "from CMaNGOS");
    if (details && creature && fields.type !== classicType) {
        count(ctx.creatures, "type from EG Link, not CMaNGOS's");
    }
    if (details && creature && fields.family !== classicFamily) {
        count(ctx.creatures, "family from EG Link, not CMaNGOS's");
    }

    const seen = ctx.eglink.creatures.get(id)?.combatLog?.maxHealth;
    const lowest = npc.minLevel === undefined ? undefined : seen?.[npc.minLevel];
    const highest = npc.maxLevel === undefined ? undefined : seen?.[npc.maxLevel];
    const sameLevels =
        creature && Number(creature.MinLevel) === npc.minLevel && Number(creature.MaxLevel) === npc.maxLevel;
    const classicHealth: [number, number] | undefined =
        sameLevels && Number(creature.MinLevelHealth) > 0
            ? [Number(creature.MinLevelHealth), Number(creature.MaxLevelHealth)]
            : undefined;
    // Whether what EG Link saw in QuestieDB's level range isn't CMaNGOS's health: another at an
    // end it saw, or one outside it at a level between.
    const contradicts = ([low, high]: [number, number]) =>
        (lowest?.length ? Math.min(...lowest) !== low : false) ||
        (highest?.length ? Math.max(...highest) !== high : false) ||
        Object.entries(seen ?? {}).some(
            ([level, values]) =>
                Number(level) > npc.minLevel! &&
                Number(level) < npc.maxLevel! &&
                values.some((value) => value < low || value > high),
        );
    if (lowest?.length && highest?.length) {
        fields.health = [Math.min(...lowest), Math.max(...highest)];
        count(ctx.creatures, "health from EG Link");
        if (classicHealth && classicHealth.join() !== fields.health.join()) {
            count(ctx.creatures, "health from EG Link, not CMaNGOS's");
        }
    } else if (classicHealth && contradicts(classicHealth)) {
        count(ctx.creatures, "CMaNGOS's health EG Link contradicts (none)");
    } else if (classicHealth) {
        fields.health = classicHealth;
        count(ctx.creatures, "health from CMaNGOS");
    } else if (seen && Object.keys(seen).length > 0) {
        count(ctx.creatures, "health EG Link saw at other levels than QuestieDB's ends (none)");
    }

    const likeliest = (details?.displays ?? [])
        .filter((display) => displays.has(display.displayId))
        .reduce<{ displayId: number; probability: number } | undefined>(
            (best, display) => (best === undefined || display.probability > best.probability ? display : best),
            undefined,
        );
    const sources: [number | undefined, string][] = [
        [likeliest?.displayId, "from EG Link"],
        [ctx.cmangos.models(id)[0], "from CMaNGOS"],
        [ctx.wowheadDisplays.get(id), "from Wowhead"],
    ];
    const face = sources.find(([display]) => display !== undefined && displays.has(display));
    fields.display = face?.[0];
    count(ctx.faces, face?.[1] ?? "none");
    if (face && face[1] !== "from Wowhead" && ctx.wowheadDisplays.has(id)) {
        count(ctx.faces, `Wowhead's in the client, not used (${face[1]})`);
    }
    return fields;
}

function npcLines(ctx: Context, kept: Kept, relations: Relations, placed: Placed, spells: Spells): string[] {
    const displays = new Set(parseCsv(ctx.tables.creatureDisplayInfo).map((row) => integer(row, "ID")));
    const lines: string[] = [];
    for (const [id, npc] of entries(ctx.dump.npcs)) {
        if (!kept.npcs.has(id)) {
            continue;
        }
        const creature = creatureFields(ctx, id, npc, displays);
        const loot = ctx.cmangos.npcLoot(id);
        const place = placed.get(id);
        lines.push(
            record([
                String(id),
                text(npc.name),
                text(npc.subName),
                number(npc.minLevel),
                number(npc.maxLevel),
                number(creature.rank),
                number(place?.zone),
                place?.spawns ?? "",
                idList(kept.quests, npc.questStarts, ctx.dropped, "quests").join(","),
                idList(kept.quests, npc.questEnds, ctx.dropped, "quests").join(","),
                withChances(
                    ctx,
                    sorted(relations.dropsOfNpc.get(id)),
                    (item) => measuredDrop(ctx, id, item),
                    (item) => loot?.get(item),
                ),
                sorted(relations.salesOfNpc.get(id)).join(","),
                number(npc.npcFlags),
                npc.friendlyTo ?? "",
                number(entryDungeon(ctx.zones, npc.zone, npc.spawns)),
                positive(creature.type),
                positive(creature.family),
                positive(creature.health?.[0]),
                positive(creature.health?.[1]),
                number(creature.display),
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

/** The tag of each quest type QUEST_INFO_TAGS names, by the client's QuestInfo ID. */
function questInfoTags(tables: Tables): Map<number, string> {
    const tags = new Map<number, string>();
    for (const row of parseCsv(tables.questInfo)) {
        const tag = QUEST_INFO_TAGS.get(row.InfoName_lang);
        if (tag) {
            tags.set(integer(row, "ID"), tag);
        }
    }
    const missing = [...QUEST_INFO_TAGS].filter(([, tag]) => ![...tags.values()].includes(tag));
    if (missing.length > 0) {
        throw new Error(`QuestInfo has no ${missing.map(([name]) => name).join(", ")}`);
    }
    return tags;
}

/**
 * The quests EG Link says repeat: a daily or weekly flag, a scan's repeatable or frequency, an
 * NPC or object offering it as repeatable or with a frequency.
 */
function egLinkRepeatable(eglink: EgLink): Set<number> {
    const quests = new Set<number>([...eglink.questScan.repeatable.keys(), ...eglink.questScan.frequency.keys()]);
    for (const [id, quest] of eglink.quests) {
        if (quest.flags & (QUEST_FLAG_DAILY | QUEST_FLAG_WEEKLY)) {
            quests.add(id);
        }
    }
    for (const seen of [eglink.npcs.npcs, eglink.npcs.objects]) {
        for (const entry of seen.values()) {
            for (const [quest, offer] of Object.entries(entry.offers ?? {})) {
                if (offer.repeatable || (offer.frequency ?? 0) > 0) {
                    quests.add(Number(quest));
                }
            }
        }
    }
    return quests;
}

/**
 * The races a quest is for, as a requiredRaces mask (ChrRaces.PlayableRaceBit, as QuestieDB's):
 * EG Link's, unless it allows every race (EVERY_RACE_MASK) or none of Forever's, else QuestieDB's.
 */
function questRaces(quest: Quest, described: EgQuest | undefined): { mask: string | undefined; server: boolean } {
    const mask = described ? BigInt(`0x${described.raceMask}`) : EVERY_RACE_MASK;
    const forever = mask & (FOREVER_ALLIANCE_RACES | FOREVER_HORDE_RACES);
    return mask !== EVERY_RACE_MASK && forever !== 0n
        ? { mask: String(mask), server: true }
        : { mask: quest.requiredRaces, server: false };
}

/**
 * A quest's objectives text: the server's (EG Link's), its codes read ($B a new line, $1oa the
 * first objective's amount: Young Crocolisk Skins asks for 6, where QuestieDB's text says 4),
 * else QuestieDB's: when EG Link has none, a placeholder, one with a code left unread (naming
 * the player, $n, $g: the game writes them at run time), or the same text but for spacing.
 */
function objectivesText(ctx: Context, id: number, quest: Quest, counted?: Counts): string | string[] | undefined {
    const described = ctx.eglink.quests.get(id);
    const objectives = described?.objectives ?? [];
    const server = described?.objectivesText
        ?.replace(/\$(\d+)oa/gi, (code: string, index: string) => String(objectives[Number(index) - 1]?.amount ?? code))
        .replace(/\$b/gi, "\n")
        .replace(/\r\n?/g, "\n")
        .replace(/[ \t]+$/gm, "")
        .trim();
    if (!server || PLACEHOLDER_OBJECTIVES.some((pattern) => pattern.test(server))) {
        if (counted && server) {
            count(counted, "objectives EG Link gives a placeholder for (QuestieDB's kept)");
        }
        return quest.objectivesText;
    }
    if (server.includes("$")) {
        if (counted) {
            count(counted, "objectives with a code left unread in EG Link (QuestieDB's kept)");
        }
        return quest.objectivesText;
    }
    const spaced = (value: string) => value.replace(/\s+/g, " ").trim();
    if (spaced(server) === spaced(quest.objectivesText?.join("\n") ?? "")) {
        return quest.objectivesText;
    }
    if (counted) {
        count(counted, "objectives from EG Link, not QuestieDB's");
    }
    return server;
}

/** How many of each item EG Link's quest objectives ask for, by item. */
function egRequiredCounts(described: EgQuest | undefined): Map<number, number> {
    const counts = new Map<number, number>();
    for (const objective of described?.objectives ?? []) {
        if (objective.type === "item" && objective.objectId > 0 && objective.amount > 0) {
            counts.set(objective.objectId, (counts.get(objective.objectId) ?? 0) + objective.amount);
        }
    }
    return counts;
}

/**
 * The items a quest's objectives need: QuestieDB's, but for a quest whose objectives EG Link
 * saw the server ask for items, those it asks for: QuestieDB's it doesn't name left out
 * (Seasoned Wolf Kabobs no longer asks for Stormwind Seasoning Herbs), the others added (Three
 * Kings of Flame's Ash of Asharell), but the item the quest gives when taken (a letter to
 * deliver: QuestieDB lists it on 3 quests only, and no one looks for it), counted in `counted`.
 */
function objectiveItems(ctx: Context, id: number, quest: Quest, counted?: Counts): number[] | undefined {
    const described = ctx.eglink.quests.get(id);
    const server = egRequiredCounts(described);
    if (server.size === 0) {
        return quest.objectiveItems;
    }
    const items = (quest.objectiveItems ?? []).filter((item) => server.has(item));
    const left = (quest.objectiveItems?.length ?? 0) - items.length;
    if (counted && left > 0) {
        count(counted, "required items EG Link doesn't ask for (left out)", left);
    }
    const given = described?.startItemId;
    const added = [...server.keys()].filter((item) => !quest.objectiveItems?.includes(item) && item !== given);
    if (counted && given !== undefined && server.has(given) && !quest.objectiveItems?.includes(given)) {
        count(counted, "required items the quest gives when taken (left out)");
    }
    return [...items, ...added];
}

/**
 * Whether quest `earlier` comes before quest `id`: among its previous and previousAny, followed
 * back (Might Makes Right needs The Purple Ones, through its chain), or done by every character
 * EG Link saw take it (its prerequisites: A Second Home's Rediscovering the Light).
 */
function comesBefore(ctx: Context, earlier: number, id: number): boolean {
    if (ctx.eglink.questPrerequisites.get(id)?.before.includes(earlier)) {
        return true;
    }
    const seen = new Set<number>([id]);
    const queue = [id];
    for (let at = 0; at < queue.length; at++) {
        const quest = ctx.dump.quests[queue[at]];
        for (const ref of [...(quest?.preQuestGroup ?? []), ...(quest?.preQuestSingle ?? [])]) {
            if (ref === earlier) {
                return true;
            }
            if (ref > 0 && !seen.has(ref)) {
                seen.add(ref);
                queue.push(ref);
            }
        }
    }
    return false;
}

/**
 * A quest's next: QuestieDB's, else EG Link's (the quest the server offers after it), but one
 * that comes before the quest (comesBefore: the chain would run backward or loop), counting
 * where EG Link's confirms, fills or differs from QuestieDB's.
 */
function nextQuest(ctx: Context, id: number, quest: Quest, counted?: Counts): { next?: number; server: boolean } {
    const server = ctx.eglink.quests.get(id)?.nextQuestId;
    const known = server !== undefined && server > 0 && server !== id ? server : undefined;
    const questie = (quest.nextQuestInChain ?? 0) > 0 ? quest.nextQuestInChain : undefined;
    const backward = questie === undefined && known !== undefined && comesBefore(ctx, known, id);
    if (counted && known !== undefined) {
        const word = backward
            ? "next from EG Link that comes before the quest (left out)"
            : questie === undefined
              ? "next from EG Link"
              : questie === known
                ? "next EG Link confirms"
                : "next EG Link differs on (QuestieDB's kept)";
        count(counted, word);
    }
    if (questie !== undefined) {
        return { next: questie, server: false };
    }
    return backward ? { server: false } : { next: known, server: known !== undefined };
}

// The order tags are written in.
const TAG_ORDER = ["dungeon", "raid", "pvp", "elite", "repeatable"];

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
        for (const later of idList(kept.quests, nextQuest(ctx, id, quest).next)) {
            unlock(id, later);
        }
    }
    const repeating = egLinkRepeatable(ctx.eglink);
    for (const [id, quest] of entries(ctx.dump.quests)) {
        if (!kept.quests.has(id)) {
            continue;
        }
        const described = ctx.eglink.quests.get(id);
        const area = quest.zoneOrSort;
        const instance = area !== undefined && area > 0 ? zones.instance(area) : undefined;
        // Its type, without EG Link: CMaNGOS's (elite), Wowhead's (PvP).
        const classicTags = new Set<string>();
        // Where it is: a dungeon's or a raid's zone.
        const zoneTag = instance === INSTANCE_PARTY ? "dungeon" : instance === INSTANCE_RAID ? "raid" : undefined;
        // A battleground's, or one Wowhead types as PvP: those given outside a battleground
        // (its turn-ins in cities, world PvP) are filed under the zone they are given in.
        const battleground = instance === INSTANCE_PVP || area === SORT_BATTLEGROUNDS;
        if (!battleground && ctx.wowheadQuests.pvp.has(id)) {
            classicTags.add("pvp");
        }
        // CMaNGOS's quest type, when CMaNGOS names it the same, but for case and punctuation
        // ("Wanted:  \"Hogger\""), not one Forever's ID reused.
        const classic = ctx.cmangos.quests.get(id);
        const elite = classic !== undefined && Number(classic.Type) === QUEST_TYPE_ELITE;
        const sameQuest = classic !== undefined && bare(classic.Title) === bare(quest.name);
        if (elite && sameQuest) {
            classicTags.add("elite");
        } else if (elite) {
            count(counted, "elite in CMaNGOS, named otherwise");
        }
        // The server's type (EG Link's questInfoId) in place of CMaNGOS's and Wowhead's, for
        // a quest EG Link describes. A dungeon's zone with a Raid type (Gnomeregan's raid) is
        // a raid's, a raid's zone with a Dungeon type a dungeon's.
        const typeTags = described
            ? new Set([ctx.questInfoTags.get(described.questInfoId ?? 0)].filter((tag) => tag !== undefined))
            : classicTags;
        const tagSet = new Set(typeTags);
        if (zoneTag && !(typeTags.has("raid") || typeTags.has("dungeon"))) {
            tagSet.add(zoneTag);
        }
        if (battleground) {
            tagSet.add("pvp");
        }
        if (!described && classicTags.has("pvp")) {
            count(counted, "pvp by Wowhead's type alone");
        }
        if (described) {
            const without = new Set([...classicTags, ...(zoneTag ? [zoneTag] : []), ...(battleground ? ["pvp"] : [])]);
            for (const tag of TAG_ORDER) {
                if (tagSet.has(tag) !== without.has(tag)) {
                    count(counted, `${tag} ${tagSet.has(tag) ? "added" : "taken off"} by EG Link's type`);
                }
            }
        }
        // Repeatable: QuestieDB's flag, or EG Link's word (a daily, a frequency, offered as
        // repeatable). EG Link not saying so isn't taken for not repeatable: the quest's
        // flags have no repeatable bit, and its scans read the log of a few players.
        const repeatable = ((quest.specialFlags ?? 0) & SPECIAL_FLAG_REPEATABLE) !== 0;
        if (repeatable || repeating.has(id)) {
            tagSet.add("repeatable");
            if (!repeatable) {
                count(counted, "repeatable by EG Link alone");
            }
        }
        const tags = TAG_ORDER.filter((tag) => tagSet.has(tag));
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
        const raceMask = questRaces(quest, described);
        if (raceMask.server) {
            const changed =
                races(raceMask.mask) !== races(quest.requiredRaces) ||
                side(raceMask.mask) !== side(quest.requiredRaces);
            count(counted, changed ? "races from EG Link, not QuestieDB's" : "races EG Link confirms");
        }
        const requirements: [string, string][] = [
            ["races", races(raceMask.mask)],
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
        // How many of each item it needs: EG Link's objectives, else CMaNGOS's, where it knows
        // the same quest asking for it.
        const serverAmounts = egRequiredCounts(described);
        const amounts = sameQuest ? requiredCounts(classic) : undefined;
        const needed = objectiveItems(ctx, id, quest, counted);
        const requiredItems = idList(kept.items, needed, dropped, "items").map((item) => {
            const server = serverAmounts.get(item);
            const amount = server ?? amounts?.get(item);
            const counter = server ? "by EG Link" : amount ? "by CMaNGOS" : undefined;
            count(counted, counter ? `required items counted ${counter}` : "required items uncounted");
            if (server && amounts?.has(item) && amounts.get(item) !== server) {
                count(counted, "required item counts EG Link changes from CMaNGOS's");
            }
            if (!quest.objectiveItems?.includes(item)) {
                count(counted, "required items EG Link adds (QuestieDB lacks them)");
            }
            return amount ? `${item}:${amount}` : String(item);
        });
        // Its levels: EG Link's, else QuestieDB's. Not a level of 0 or less (scaled to the
        // player), nor a required level of 0 or 1, which doesn't tell none from level 1 (the
        // server gives 1 to Begin the Attack!, an Alterac Valley quest QuestieDB says needs 51),
        // or above the level cap.
        const level = described && described.level > 0 ? described.level : quest.level;
        const requiredLevel =
            described && described.minLevel > 1 && described.minLevel <= MAX_PLAYER_LEVEL
                ? described.minLevel
                : quest.requiredLevel;
        if (level !== quest.level) {
            count(counted, "level from EG Link, not QuestieDB's");
        }
        if (requiredLevel !== quest.requiredLevel) {
            count(counted, "required level from EG Link, not QuestieDB's");
        }
        const next = nextQuest(ctx, id, quest, counted);
        lines.push(
            record([
                String(id),
                text(quest.name),
                number(level),
                number(requiredLevel),
                side(raceMask.mask),
                [...letters("n", startNpcs), ...letters("o", startObjects), ...letters("i", startItems)].join(","),
                [...letters("n", endNpcs), ...letters("o", endObjects)].join(","),
                text(objectivesText(ctx, id, quest, counted)),
                requiredItems.join(","),
                // previous: every one of them; previousAny: any one of them.
                idList(kept.quests, quest.preQuestGroup, dropped, "quests").join(","),
                idList(kept.quests, quest.preQuestSingle, dropped, "quests").join(","),
                idList(kept.quests, next.next, next.server ? undefined : dropped, "quests").join(","),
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
        const row = ctx.objectRows.get(id);
        const classic = ctx.cmangos.gameobjects.get(id);
        const described = ctx.eglink.objectDetails.has(id);
        count(
            ctx.objectTypes,
            !row
                ? "none"
                : row === classic
                  ? described
                      ? "from CMaNGOS (EG Link's names no spell focus)"
                      : "from CMaNGOS"
                  : !classic
                    ? "from EG Link (CMaNGOS lacks the object)"
                    : classic.type === row.type
                      ? "from EG Link (CMaNGOS's)"
                      : "from EG Link, not CMaNGOS's",
        );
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
                withChances(
                    ctx,
                    sorted(relations.contentsOfObject.get(id)),
                    (item) => ctx.measured.objects.get(id)?.get(item)?.chance,
                    (item) => loot?.get(item),
                ),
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
            lines.push(
                nameLine(`q${id}`, [quest.name, objectivesText(ctx, id, quest)], [french.name, french.objectivesText]),
            );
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
    /** EG Link's loot read and left out, and the pairs it adds (ctx.measured.counts). */
    measured: Counts;
    qualities: Counts;
    fishing: Counts;
    faces: Counts;
    creatures: Counts;
    sales: Counts;
    objectTypes: Counts;
    itemNames: Counts;
    rewards: Counts;
    /** The Dungeon Journal's bosses read, and those left out. */
    journal: Counts;
    spells: Counts;
    /** The tameable beasts, by where that is known from, and the pet spells. */
    pets: Counts;
    /** The quests with each tag and requirement. */
    quests: Counts;
    /** The quests EG Link revived, and those QuestieDB lacks it saw given and ended (reviveQuests). */
    revived: { revived: number; unknown: number };
    unplaced: Map<number, Set<string>>;
};

function generate(
    dump: Dump,
    tables: Tables,
    cmangos: Cmangos,
    wowheadFishing: Map<number, WowheadRow[]>,
    wowheadDisplays: Map<number, number>,
    wowheadQuests: WowheadQuests,
    eglink: EgLink,
    journal: JournalBoss[],
    header: string,
): Output {
    const journalCounts: Counts = {};
    const sparse = new Map(parseCsv(tables.itemSparse).map((row) => [integer(row, "ID"), row]));
    const quality = (item: number) => {
        const row = sparse.get(item);
        return row ? integer(row, "OverallQualityID") : undefined;
    };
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
        creatures: {},
        sales: {},
        equipmentClasses: equipmentClasses(tables, sparse),
        objectRows: new Map(),
        objectTypes: {},
        itemNames: {},
        wowheadQuests,
        rewards: {},
        eglink,
        questInfoTags: questInfoTags(tables),
        journal: journalDroppers(dump, journal, journalCounts),
        measured: measuredLoot(eglink, quality),
    };
    ctx.objectRows = objectRows(ctx);
    keepClassicChances(ctx.measured, (npc) => cmangos.npcReferencedLoot(npc));
    const items = selectItems(ctx, sparse);
    const revived = reviveQuests(ctx, items);
    const quests = selectQuests(ctx, items);
    const relations = collectRelations(ctx, items, quests, sparse);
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
    const egRewards = new Map([...eglink.quests].map(([id, quest]) => [id, quest.rewards]));
    const spells = collectSpells(
        tables,
        cmangos.spellRows,
        kept,
        isPlaceholder,
        egRewards,
        eglink.trainers,
    );

    const itemsOut = itemLines(ctx, kept, relations, sparse, spells, fished);
    itemsOut.leftOut.forEach((id) => kept.items.delete(id));
    const npcsOut = npcLines(ctx, kept, relations, places.npcs, spells);
    const sortNames = questSorts(tables);
    const questsOut = questLines(ctx, kept, relations, places, sortNames, spells);
    const spellsOut = spellLines(spells);
    // Hunter pets (encyclopedia/pets.ts).
    const petCandidates: PetCandidate[] = [];
    for (const [id, npc] of entries(ctx.dump.npcs)) {
        if (kept.npcs.has(id)) {
            const { type, family, tameable } = creatureKind(ctx, id);
            petCandidates.push({ id, minLevel: npc.minLevel ?? 0, type: type ?? 0, family: family ?? 0, tameable });
        }
    }
    const petsOut = collectPets(tables, cmangos.petRows, petCandidates, spells.spells);
    const objectsOut = objectLines(ctx, kept, relations, places.objects);
    // The spell foci the objects are: their names and the professions needing them.
    const usedFoci = sorted(
        [...kept.objects]
            .map((id) => focusOf(ctx, ctx.objectRows.get(id)))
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
        [
            "pets.lua",
            renderFile(header, [
                ["PETS", petsOut.pets.map(record).join("\n")],
                ["PETSPELLS", petsOut.petSpells.map(record).join("\n")],
                ["FAMILIES", petsOut.families.map(record).join("\n")],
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
        "tameable beasts": petsOut.pets.length,
        "pet spells": petsOut.petSpells.length,
        "pet families": petsOut.families.length,
        "spell foci": fociLines.length,
        "quest categories": sortLines.length,
        "frFR names": names.length,
    };
    const { dropped, chances, qualities, fishing, faces, creatures, sales, objectTypes, itemNames, rewards } = ctx;
    return {
        files,
        counts,
        dropped,
        chances,
        measured: ctx.measured.counts,
        qualities,
        fishing,
        faces,
        creatures,
        sales,
        objectTypes,
        itemNames,
        rewards,
        journal: journalCounts,
        spells: spells.counts,
        pets: petsOut.counts,
        quests: questsOut.counted,
        revived,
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
        questInfo: await load("QuestInfo"),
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
        creatureFamily: await load("CreatureFamily"),
        classicCreatureSpellData: await table(cacheDir, "CreatureSpellData", CLASSIC_ERA_BUILD, refresh),
    };
    const lua = luaInterpreter(repoRoot);
    const dump = await dumpQuestieDB(repoRoot, lua, refresh);
    const cmangos = new Cmangos(await cmangosDump(repoRoot, refresh));
    const eglink = await loadEgLink(repoRoot, refresh);
    const questie = QUESTIEDB_COMMIT.slice(0, 7);
    const mangos = CMANGOS_COMMIT.slice(0, 7);
    const source =
        `build ${build}, Classic Era ${CLASSIC_ERA_BUILD}, QuestieDB ${questie}, CMaNGOS ${mangos}, ${EGLINK_SOURCE}`;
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
    // Its quest list (`bun run wowhead quests`): the items each quest rewards, its PvP quests.
    const wowheadQuests: WowheadQuests = { items: new Map(), pvp: new Set() };
    for (const [id, row] of wowheadData.quests) {
        wowheadQuests.items.set(id, rewardItems(row));
        if (row.type === WOWHEAD_TYPE_PVP) {
            wowheadQuests.pvp.add(id);
        }
    }
    const wowheadParts: [string, number][] = [
        ["fishing", wowheadFishing.size],
        ["faces", wowheadDisplays.size],
        ["quest list", wowheadQuests.items.size],
    ];
    // The dataset is committed: a part of it missing is a broken checkout, never a reason to
    // write the encyclopedia without it (CMaNGOS's and QuestieDB's Classic data in its place).
    const missing = wowheadParts.filter(([, size]) => size === 0).map(([part]) => part);
    if (missing.length > 0) {
        throw new Error(`tools/data/wowhead holds nothing for ${missing.join(", ")}: restore it (it is committed)`);
    }
    const [fishingItems, faceNpcs, listedQuests] = wowheadParts.map(([, size]) => size);
    const wowhead =
        `, Wowhead (fishing, ${fishingItems} items; faces, ${faceNpcs} NPCs;` +
        ` item rewards and PvP types, ${listedQuests} quests)`;
    const header =
        `-- Generated by tools/encyclopedia.ts from Forever's DB2 tables (build ${build},` +
        ` Classic Era's ${CLASSIC_ERA_BUILD}), ${EGLINK_SOURCE},` +
        ` QuestieDB (${questie})${wowhead}, the Dungeon Journal addon's boss loot (${DUNGEONJOURNAL_VERSION})` +
        ` and CMaNGOS (${mangos}). Do not edit.\n${EGLINK_NOTICE}`;
    const journal = await journalBosses(repoRoot, refresh);
    const output = generate(
        dump,
        tables,
        cmangos,
        wowheadFishing,
        wowheadDisplays,
        wowheadQuests,
        eglink,
        journal.bosses,
        header,
    );
    const { files, counts, dropped, chances, qualities, fishing, faces, creatures, sales, objectTypes } = output;
    const { itemNames, rewards, spells, pets, quests, revived, unplaced, journal: journalCounts, measured } = output;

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
    console.log(`EG Link's loot: ${JSON.stringify(measured)}`);
    console.log(`qualities outside ItemSparse: ${JSON.stringify(qualities)}`);
    console.log(`Dungeon Journal ${DUNGEONJOURNAL_VERSION}: ${JSON.stringify(journalCounts)}, shared loot of unknown bosses: ${journal.unknownShared}`);
    console.log(`spells: ${JSON.stringify(spells)}`);
    console.log(`hunter pets: ${JSON.stringify(pets)}`);
    console.log(`quests' tags and requirements: ${JSON.stringify(quests)}`);
    const { revived: revivedQuests, unknown } = revived;
    console.log(`EG Link's quests: revived ${revivedQuests}; QuestieDB lacks, given and ended ${unknown} (left out)`);
    console.log(`fished items' places: ${JSON.stringify(fishing)}`);
    console.log(`NPCs' faces: ${JSON.stringify(faces)}`);
    console.log(`NPCs' ranks, types, families and health: ${JSON.stringify(creatures)}`);
    console.log(`vendors' items: ${JSON.stringify(sales)}`);
    console.log(`objects' types: ${JSON.stringify(objectTypes)}`);
    console.log(`names of items outside ItemSparse: ${JSON.stringify(itemNames)}`);
    console.log(`quests' item rewards: ${JSON.stringify(rewards)}`);
    const unplacedAreas = [...unplaced]
        .map(([area, placed]): [number, number] => [area, placed.size])
        .sort((a, b) => b[1] - a[1] || a[0] - b[0])
        .map(([area, size]) => `${area}×${size}`);
    console.log(`areas on no map (AreaID×entries): ${unplacedAreas.join(", ") || "none"}`);
}

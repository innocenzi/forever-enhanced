// Generates modules/map/dungeons/data.lua: every dungeon and raid with its areas,
// its bosses in order, its maps (floors) and where each boss is on them.
//
// - Instances and their areas: the Forever client's Map and AreaTable (tools/instances.ts).
// - Bosses: the Forever client's DungeonEncounter (names, in order), matched by name to
//   the encyclopedia's NPCs of that dungeon (encyclopedia/npcs.lua: run
//   `bun run encyclopedia` first), then to any NPC alone in bearing that name; ENCOUNTERS
//   below names the NPCs of the encounters a name can't give (councils, misspellings).
//   The table holds a row per difficulty, Season of Discovery's raid versions included:
//   a boss is kept once, and an encounter no NPC answers to is left out (listed at the
//   end of the run; Forever's own dungeons mostly, whose NPCs QuestieDB lacks). A boss is
//   named as its encounter, in English and French (the table's own texts), and drawn as
//   its first NPC's face (the encyclopedia's display of it, when it has one).
// - Levels: the range the group finder suggests the instance for (the Forever client's
//   GroupFinderActivity), over its wings; an instance it doesn't list has none (the addon
//   then goes by its bosses' levels).
// - Quests: the encyclopedia's quests filed under the dungeon's areas (encyclopedia/quests.lua).
// - Maps: Forever's client has no dungeon maps. Cataclysm Classic's has one for every
//   original dungeon, with its old layout (CATACLYSM_BUILD: UiMap, UiMapAssignment and
//   the art tables): the floors are its, drawn in game from the tiles' file IDs. Forever's
//   client holds a file under each (measured in game: the Deadmines), but retail's, not
//   Cataclysm Classic's (the two builds' files, compared): the same picture for most, but
//   for details (a boss's skull, a room's colour), and another dungeon's where retail
//   rebuilt one. PICTURES below names the tiles holding the picture of those
//   (Scholomance). Blackrock Spire's are the lower spire's alone, titled so: the upper
//   spire's three rooms Cataclysm Classic draws are an outline there, and retail names
//   no other tiles for them. `--preview` writes a dungeon's floors as Forever's client
//   holds them, under their pins: the generator never sees a picture, so look at them.
//   A floor is named by the game's own string when Forever's GlobalStrings has it
//   (DUNGEON_FLOOR_<MAP><n>, numbered in the floors' order: check the names in game).
//   The dungeons it has no map of: Forever's own have Santiago Reyes' drawn maps
//   (tools/dungeons/drawn.ts: his pictures, reduced and written to the addon's
//   modules/map/dungeons/media as textures, one a level), and the others (Season of
//   Discovery's) the client's own minimap of the instance (tools/dungeons/minimap.ts: the
//   tiles its WDT names, drawn by file ID too), the part MINIMAPS below names, chosen by
//   eye on a preview. MINIMAPS keeps a crop for the dungeons with drawn maps too, should
//   those have to go. A dungeon whose minimap shows nothing of it (underground: Karazhan
//   Crypts) is left without a map.
// - Boss positions: computed, not Blizzard's. A boss's spawn in CMaNGOS's Classic
//   database, through the floor's rectangle in the world (UiMapAssignment). The client
//   picks a floor by the room the player stands in: where several floors hold the spawn,
//   the floor is the one Cataclysm Classic gives the spawn's room to (UiMapAssignment's
//   WMOGroupID, sometimes from a height up: the highest such height under the spawn
//   wins), the room found in that build's model of the dungeon (tools/dungeons/rooms.ts).
//   A spawn without a room, or in one no floor or several floors alike have, is on the
//   floor of the nearest creature on that map only one floor holds; without one, the
//   boss gets no pin. Check them in game; PINS below places and corrects, and
//   BOSS_FLOORS names the floor alone. CMaNGOS has no spawns of Forever's own
//   dungeons: on their drawn maps the bosses are where the Forever Dungeon Routes addon
//   puts them (tools/dungeons/spots.ts: another author's, approximate, to be released
//   only with its author's agreement).
// - Entrances: where the dungeon is entered from, in the world (a zone's map and a place
//   on it): QuestieDB's (tools/dungeons/entrances.ts), from the download the
//   encyclopedia's generator pins. A dungeon QuestieDB doesn't know has the ones
//   EXTRA_ENTRANCES gives it there (ours, from guides: approximate), else none.
// - Arrivals: where players arrive inside, on its maps (the entrance, as a map of the
//   dungeon shows it). Where CMaNGOS's instance portals lead (areatrigger_teleport), put
//   on a floor as a boss is, by its room too: computed, to check in game; ARRIVAL_FLOORS
//   below names the floor of one whose room doesn't tell. A teleport whose trigger the
//   client has inside the instance itself moves within it (Naxxramas's to the Frostwyrm
//   Lair) and is left out.
//   CMaNGOS knows nothing of the other dungeons: on a drawn map the arrival is where the
//   picture has its entrance, a golden swirl (DRAWN_ARRIVALS in tools/dungeons/drawn.ts:
//   ours, read by eye); in an instance that is a part of the world (OPEN_AIR below, its
//   map the minimap), where its entrance is in the world.
//
//   bun run dungeons                    latest Forever (wowf) build
//   bun run dungeons --build 1.60.1.71139
//   bun run dungeons --refresh          download again instead of using tools/.cache
//   bun run dungeons --preview 289      writes tools/.cache/dungeons/preview/289-<floor>.png,
//                                       that instance's floors as Forever's client draws
//                                       them, a square on each boss (their colours are
//                                       printed) and a smaller white one on each arrival,
//                                       and no data: what to check a picture and pins on
//   bun run dungeons --preview 3039     for an instance Cataclysm Classic has no map of:
//                                       writes tools/.cache/dungeons/preview/3039.png, its
//                                       whole minimap under a grid (a magenta line a cell,
//                                       a yellow one a tenth; the first cell is printed)
//                                       with its crop outlined, and 3039.crop.png, the
//                                       crop alone: what to choose MINIMAPS' numbers on

import { mkdir, readdir, readFile, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import { dump, sqlTables } from "./cmangos";
import { DRAWN, DRAWN_ARRIVALS, drawnFloor, drawnTexture } from "./dungeons/drawn";
import { collectEntrances, type Entrance, EXTRA_ENTRANCES, readEntrances } from "./dungeons/entrances";
import { bounds, type Crop, minimapCells, minimapFloor, preview } from "./dungeons/minimap";
import { COLOURS, floorPreview, type Mark } from "./dungeons/preview";
import { Rooms } from "./dungeons/rooms";
import { SPOTS, SPOTS_SOURCE } from "./dungeons/spots";
import { QUESTIEDB_CACHE, QUESTIEDB_COMMIT, questieDB, UNVERIFIED_ENTRANCES } from "./encyclopedia";
import { collectAreas } from "./instances";
import { World } from "./seamless/world";
import { buildArgument, float, gameFile, integer, latestBuild, parseCsv, type Row, table } from "./wago";

const OUTPUT = "modules/map/dungeons/data.lua";
// The drawn maps' textures (its other files are written by hand).
const MEDIA = "modules/map/dungeons/media";
const NPCS = "encyclopedia/npcs.lua";
const QUESTS = "encyclopedia/quests.lua";
const CACHE = "tools/.cache/dungeons";

/** The Cataclysm Classic build whose dungeon maps are used. Bump on purpose. */
export const CATACLYSM_BUILD = "4.4.2.60895";

// Map.InstanceType 2: a raid.
const RAID = 2;
// UiMap.Type: 4 a dungeon's floor, 6 an orphan map (Zul'Gurub's, Dire Maul's overview).
const FLOOR_TYPES = [4, 6];
// The difficulties whose rows give the order (Normal, and the dungeons' own).
const MAIN_DIFFICULTIES = [0, 1];

/** DungeonEncounter name -> the NPCs' names it stands for (lower case), or none to skip it. */
const ENCOUNTERS: Record<string, string[]> = {
    geilhast: ["gelihast"],
    "the lost dwarves": ["baelog", 'eric "the swift"', "olaf"],
    kirtonos: ["kirtonos the herald"],
    "ras frostwhisperer": ["ras frostwhisper"],
    "the seven": ["doom'rel"],
    "edge of madness": ["gri'lek", "hazza'rah", "renataki", "wushoolay"],
    "silithid royalty": ["princess yauj", "vem", "lord kri"],
    "twin emperors": ["emperor vek'lor", "emperor vek'nilash"],
    "the four horsemen": ["highlord mograine", "thane korth'azz", "lady blaumeux", "sir zeliek"],
    // Forever's own, whose NPCs bear another name than their encounter.
    "mana elemental": ["arcanic enigma"],
    "deathless guardians": ["deathless marrow"],
    "the butcher": ["the baron"],
    "ravasaur hunters": ["izha'rel", "tor'rel"],
    "handler ashka": ["war handler ashka"],
    "overseer mugg": ["overlord mugg"],
    infurnus: ["magmatus"],
    // Events without a boss of their own.
    "ring of law": [],
    "the vault": [],
    "the molten core": [],
};

/** NPC -> its place, where the computed one is wrong: [floor (from 1), x, y] (0 to 1). */
const PINS: Record<number, [floor: number, x: number, y: number]> = {};

/**
 * NPC -> the floor (from 1) it is on, where the computed one is wrong or unknown and the
 * floor holds its spawn: its place on it is computed.
 */
const BOSS_FLOORS: Record<number, number> = {
    // Blackwing Lair's drakes, in halls Cataclysm Classic gives no floor: the floor whose
    // picture has a room, and a skull, where they stand (Firemaw a storey under the others).
    11983: 3,
    14601: 4,
    11981: 4,
    // Upper Blackrock Spire's, in rooms no floor has (Cataclysm Classic draws three of the
    // upper spire's rooms, not theirs; Forever's client none): on the floor Cataclysm Classic
    // shows the upper spire's first room on (Emberseer's), over the building's outline.
    10430: 6,
    10363: 6,
};

/**
 * CMaNGOS areatrigger_teleport ID -> the floor (from 1) players arrive on, where several
 * floors hold the place and its room doesn't tell which: to choose by the floors' names
 * and check in game. None today: the rooms tell the four that were named here by hand
 * (Shadowfang Keep's, Blackrock Spire's, Blackwing Lair's, Naxxramas's), and the same floors.
 */
const ARRIVAL_FLOORS: Record<number, number> = {};

/**
 * The instances that are the land around their entrance, walled off, at the continent's own
 * coordinates (Season of Discovery's: a canyon of Ashenvale, a scar of the Blasted Lands, a
 * vale of Silithus; their minimaps show the zone around them). Players arrive where the
 * entrance is in the world: an entrance's place, put on the instance's minimap, is the
 * arrival. Seen on the minimaps (the path into the canyon, the scar's mouth, the camp of the
 * vale), not checked in game.
 */
const OPEN_AIR = new Set([2784, 2789, 2804]);
// The continents' maps (Eastern Kingdoms, Kalimdor): a zone's rectangle on one places its points.
const CONTINENTS = [0, 1];

/**
 * Cataclysm Classic's map (a floor) -> the first tile, its top left one, of that floor's
 * picture in Forever's client, where the tiles Cataclysm Classic names hold another picture
 * there. The others follow it in the order Cataclysm Classic's follow their first.
 *
 * Scholomance: under Cataclysm Classic's tiles Forever's client holds the dungeon as Mists
 * of Pandaria rebuilt it (other rooms, five bosses). Retail draws the old one, its "Legacy
 * of Scholomance", on the same four maps from tiles of its own (its UiMapArtTile, read on
 * wago.tools at build 12.1.7.71319), which Forever's client holds too: Cataclysm Classic's
 * pictures, every boss in the room bearing its skull (seen on a preview; to check in game).
 */
const PICTURES: Record<number, number> = {
    306: 5332424,
    307: 5332436,
    308: 5332448,
    309: 5332460,
};

/**
 * Instance map -> the part of its minimap that is its map, in minimap cells (left, top,
 * right, bottom; `--preview` shows them): the instances Cataclysm Classic has no map of.
 */
const MINIMAPS: Record<number, Crop> = {
    // Demon Fall Canyon
    2784: [37.1, 28.3, 38.8, 29.3],
    // The Tainted Scar
    2789: [35.9, 53.4, 37.5, 55.6],
    // The Crystal Vale
    2804: [28, 43.2, 31, 46],
    // City of Dalaran
    2959: [30.5, 30.8, 32.4, 33.2],
    // The Drowned City
    2970: [25.4, 56.1, 28.25, 57.95],
    // Blackmaw Hold
    2974: [24.05, 24.4, 27.55, 26.55],
    // Alcaz Prison
    2994: [26.3, 48.3, 26.8, 48.8],
    // Excavation Site: Wetlands
    2998: [34.6, 38.5, 36.8, 40],
    // Ruins of Lordaeron
    2999: [31, 28.4, 32.1, 29.6],
    // The Shaper's Terrace
    3001: [32.9, 42, 35.5, 43.5],
    // Krol'dok Stronghold
    3039: [38.6, 44.3, 41.3, 46.75],
    // The Hall of Thanes
    3065: [31.5, 30.8, 32.55, 32.25],
};

// placed: the encyclopedia knows where it is (its zone, or its dungeon); display: its
// face (a CreatureDisplayInfo ID), when the encyclopedia has one.
type NPC = { id: number; name: string; dungeon: number; placed: boolean; display?: number };
export type Floor = {
    // Cataclysm Classic's map of it; none for a drawn floor or one made of the minimap.
    uiMapID?: number;
    // The global string naming it (DUNGEON_FLOOR_BLACKROCKDEPTHS1: "Detention Block"), if any.
    name?: string;
    // A drawn floor without one: the area naming it, else a string of ours.
    area?: number;
    label?: string;
    width: number;
    height: number;
    tile: number;
    // Row by row: file IDs, 0 where a minimap has no tile; a drawn floor's are the
    // addon's own textures, by name.
    tiles: (number | string)[];
    // A minimap's floor: how far into its first tile it starts, in pixels.
    left?: number;
    top?: number;
    // The floor's rectangle in the world: x and y run up and to the left of the map.
    // None for a drawn floor, which isn't to scale.
    minX?: number;
    minY?: number;
    maxX?: number;
    maxY?: number;
    // The rooms it shows (Cataclysm Classic's floors): a room's ID in the dungeon's model,
    // and the heights it is this floor's between.
    rooms?: { id: number; minZ: number; maxZ: number }[];
};
type Placed = Floor & { minX: number; minY: number; maxX: number; maxY: number };
export type Boss = { npcs: number[]; encounter: number; display?: number; floor?: number; x?: number; y?: number };
/** Where players arrive inside: a floor (from 1) and a place on it, 0 to 1 from its top left. */
export type Arrival = [floor: number, x: number, y: number];
/**
 * A way in, of CMaNGOS: its areatrigger_teleport ID and where it leads on the instance's
 * map; room: the room that place is in, when it was looked for and found.
 */
export type Teleport = Spawn & { id: number; room?: number };
export type Instance = {
    id: number;
    name: string;
    english: string;
    raid: boolean;
    // The levels the group finder suggests it for, when it lists it.
    levels?: [min: number, max: number];
    area: number;
    areas: number[];
    entrances: Entrance[];
    arrivals: Arrival[];
    floors: Floor[];
    bosses: Boss[];
    quests: number[];
};

/**
 * The levels the group finder suggests each instance for (GroupFinderActivity: MinLevel to
 * MaxLevelSuggestion), by instance map: from the lowest to the highest of its activities (a
 * dungeon's wings, a raid's sizes).
 */
export function collectLevels(activities: Row[]): Map<number, [number, number]> {
    const levels = new Map<number, [number, number]>();
    for (const row of activities) {
        const mapID = integer(row, "MapID");
        const min = integer(row, "MinLevel");
        const max = Math.max(min, integer(row, "MaxLevelSuggestion"));
        if (mapID > 0 && min > 0) {
            const known = levels.get(mapID);
            levels.set(mapID, known ? [Math.min(known[0], min), Math.max(known[1], max)] : [min, max]);
        }
    }
    return levels;
}
type Spawn = { x: number; y: number; z: number };

/** The encyclopedia's NPCS records (encyclopedia/npcs.lua), as far as bosses need them. */
export function parseNPCs(lua: string): NPC[] {
    const npcs: NPC[] = [];
    for (const line of lua.split("\n")) {
        const fields = line.split("\t");
        if (fields.length > 1 && /^\d+$/.test(fields[0])) {
            const dungeon = Number(fields[14] ?? "") || 0;
            const placed = dungeon > 0 || Number(fields[6] ?? "") > 0;
            const display = Number(fields[19] ?? "") || undefined;
            npcs.push({ id: Number(fields[0]), name: fields[1].toLowerCase(), dungeon, placed, display });
        }
    }
    return npcs;
}

/** The encyclopedia's quests of each dungeon area (encyclopedia/quests.lua), by level. */
export function parseQuests(lua: string): Map<number, number[]> {
    const quests: { id: number; level: number; dungeon: number }[] = [];
    for (const line of lua.split("\n")) {
        const fields = line.split("\t");
        if (/^\d+$/.test(fields[0]) && Number(fields[15] ?? "") > 0) {
            quests.push({ id: Number(fields[0]), level: Number(fields[2]) || 0, dungeon: Number(fields[15]) });
        }
    }
    quests.sort((a, b) => a.level - b.level || a.id - b.id);
    const byDungeon = new Map<number, number[]>();
    for (const quest of quests) {
        byDungeon.set(quest.dungeon, [...(byDungeon.get(quest.dungeon) ?? []), quest.id]);
    }
    return byDungeon;
}

/**
 * Each encounter's NPCs and its DungeonEncounter ID (the first of its rows: its name), in
 * the bosses' order; `leftOut` gets the names no NPC answers to.
 */
export function matchBosses(
    encounters: Row[],
    pool: NPC[],
    everyNPC: Map<string, NPC[]>,
    leftOut: string[],
): { npcs: number[]; encounter: number }[] {
    const inDungeon = new Map<string, number[]>();
    for (const npc of pool) {
        inDungeon.set(npc.name, [...(inDungeon.get(npc.name) ?? []), npc.id]);
    }
    const find = (name: string): number[] => {
        const here = inDungeon.get(name);
        if (here) {
            return [Math.min(...here)];
        }
        // Elsewhere: the one NPC of that name, or the lowest of several the encyclopedia
        // places nowhere (a Forever boss known under several IDs, none of them spawned).
        const anywhere = everyNPC.get(name) ?? [];
        if (anywhere.length > 1 && anywhere.every((npc) => !npc.placed)) {
            return [Math.min(...anywhere.map((npc) => npc.id))];
        }
        return anywhere.length === 1 ? [anywhere[0].id] : [];
    };
    const main = (row: Row) => MAIN_DIFFICULTIES.includes(integer(row, "DifficultyID"));
    const rows = [...encounters].sort(
        (a, b) => Number(main(b)) - Number(main(a)) || integer(a, "OrderIndex") - integer(b, "OrderIndex"),
    );
    const bosses: { npcs: number[]; encounter: number }[] = [];
    const seen = new Set<number>();
    for (const row of rows) {
        const name = row.Name_lang.toLowerCase();
        const names = ENCOUNTERS[name] ?? [name];
        const npcs = names.flatMap(find).filter((id) => !seen.has(id));
        if (npcs.length > 0) {
            npcs.forEach((id) => seen.add(id));
            bosses.push({ npcs, encounter: integer(row, "ID") });
        } else if (names.length > 0 && names.flatMap(find).length === 0 && !leftOut.includes(row.Name_lang)) {
            leftOut.push(row.Name_lang);
        }
    }
    return bosses;
}

/** A dungeon's floors, from Cataclysm Classic's maps of that instance, by UiMapID. */
export function collectFloors(mapID: number, uiMaps: Row[], assignments: Row[], world: World, floorNames: Set<string>): Floor[] {
    const types = new Map(uiMaps.map((row) => [integer(row, "ID"), integer(row, "Type")]));
    const mapNames = new Map(uiMaps.map((row) => [integer(row, "ID"), row.Name_lang]));
    const floors: Floor[] = [];
    const rows = assignments
        .filter((row) => integer(row, "MapID") === mapID && FLOOR_TYPES.includes(types.get(integer(row, "UiMapID")) ?? -1))
        .sort((a, b) => integer(a, "UiMapID") - integer(b, "UiMapID") || integer(a, "OrderIndex") - integer(b, "OrderIndex"));
    for (const row of rows) {
        const uiMapID = integer(row, "UiMapID");
        const art = world.art(uiMapID);
        // (a floor's first assignment covers its whole art; the others are its other parts)
        if (!art || floors.some((floor) => floor.uiMapID === uiMapID)) {
            continue;
        }
        if (float(row, "UiMin_0") !== 0 || float(row, "UiMin_1") !== 0 || float(row, "UiMax_0") !== 1 || float(row, "UiMax_1") !== 1) {
            continue;
        }
        if (art.tileWidth !== art.tileHeight) {
            throw new Error(`map ${uiMapID}: tiles aren't square`);
        }
        // The game's own floor names, from before maps had names of their own: the map's
        // name in capitals (ScholomanceOLD's: Scholomance's) and the floor's number.
        const tag = `DUNGEON_FLOOR_${mapNames.get(uiMapID)!.replace(/OLD$/, "").replace(/[^A-Za-z0-9]/g, "").toUpperCase()}${floors.length + 1}`;
        const first = PICTURES[uiMapID];
        floors.push({
            uiMapID,
            name: floorNames.has(tag) ? tag : undefined,
            width: art.width,
            height: art.height,
            tile: art.tileWidth,
            tiles: first === undefined ? art.tiles : art.tiles.map((tile) => tile - art.tiles[0] + first),
            minX: float(row, "Region_0"),
            minY: float(row, "Region_1"),
            maxX: float(row, "Region_3"),
            maxY: float(row, "Region_4"),
            rooms: [],
        });
    }
    // (every assignment of a floor names one of its rooms)
    for (const row of rows) {
        const room = integer(row, "WMOGroupID");
        if (room > 0) {
            const floor = floors.find((floor) => floor.uiMapID === integer(row, "UiMapID"));
            floor?.rooms!.push({ id: room, minZ: float(row, "Region_2"), maxZ: float(row, "Region_5") });
        }
    }
    return floors;
}

function holds(floor: Floor, spawn: Spawn): floor is Placed {
    return (
        floor.minX !== undefined &&
        spawn.x >= floor.minX &&
        spawn.x <= floor.maxX! &&
        spawn.y >= floor.minY! &&
        spawn.y <= floor.maxY!
    );
}

/**
 * The floor (from 1) a spawn is on, or undefined when none holds it: the only floor
 * holding it; else the one showing `room` (the room the spawn is in, when known) at the
 * spawn's height, from the highest height up; else, or among several doing so alike, that
 * of the nearest of `others` only one floor holds. `unknown` is set when several floors
 * hold it and neither tells which: no pin then.
 */
export function floorOf(floors: Floor[], spawn: Spawn, others: Spawn[], unknown: { value: boolean }, room?: number): number | undefined {
    let candidates = floors.map((floor, index) => (holds(floor, spawn) ? index : -1)).filter((index) => index >= 0);
    if (candidates.length > 1 && room !== undefined) {
        // From what height each floor shows the room, when it does at the spawn's.
        const from = (index: number) =>
            Math.max(
                -Infinity,
                ...(floors[index].rooms ?? [])
                    .filter(({ id, minZ, maxZ }) => id === room && spawn.z >= minZ && spawn.z <= maxZ)
                    .map(({ minZ }) => minZ),
            );
        const highest = Math.max(...candidates.map(from));
        if (highest > -Infinity) {
            candidates = candidates.filter((index) => from(index) === highest);
        }
    }
    if (candidates.length <= 1) {
        return candidates.length === 1 ? candidates[0] + 1 : undefined;
    }
    let best: number | undefined;
    let bestDistance = Infinity;
    for (const other of others) {
        const on = candidates.filter((index) => holds(floors[index], other));
        if (on.length !== 1 || floors.filter((floor) => holds(floor, other)).length !== 1) {
            continue;
        }
        // (height counts more: floors are stacked)
        const distance = (other.x - spawn.x) ** 2 + (other.y - spawn.y) ** 2 + 9 * (other.z - spawn.z) ** 2;
        if (distance < bestDistance) {
            bestDistance = distance;
            best = on[0];
        }
    }
    if (best === undefined) {
        unknown.value = true;
        return undefined;
    }
    return best + 1;
}

/** A spawn's place on a floor's map, 0 to 1 from its top left. */
export function placeOn(floor: Floor, spawn: Spawn): [x: number, y: number] {
    if (!holds(floor, spawn)) {
        throw new Error("a spawn off the floor it was placed on");
    }
    return [(floor.maxY - spawn.y) / (floor.maxY - floor.minY), (floor.maxX - spawn.x) / (floor.maxX - floor.minX)];
}

const round = (value: number) => Math.round(value * 1000) / 1000;

/**
 * Where the ways into an instance (`teleports`) arrive on its floors, each place once, in
 * the teleports' order: on the only floor holding it, else on the one `fixed` names
 * (teleport ID -> floor), else on the one `floorOf` finds (by the teleport's room, when
 * it has one); `unknown` gets the IDs of those no floor could be told for.
 */
export function collectArrivals(
    teleports: Teleport[],
    floors: Floor[],
    others: Spawn[],
    fixed: Record<number, number>,
    unknown: number[],
): Arrival[] {
    const arrivals = new Map<string, Arrival>();
    for (const teleport of teleports) {
        const several = { value: false };
        const named = fixed[teleport.id];
        const floor =
            named && floors[named - 1] && holds(floors[named - 1], teleport) ? named : floorOf(floors, teleport, others, several, teleport.room);
        if (floor === undefined) {
            if (several.value) {
                unknown.push(teleport.id);
            }
            continue;
        }
        const [x, y] = placeOn(floors[floor - 1], teleport);
        const arrival: Arrival = [floor, round(x), round(y)];
        arrivals.set(arrival.join(","), arrival);
    }
    return [...arrivals.values()];
}

/**
 * Where an entrance (a zone's map and a place on it) is in the world, by the map's
 * rectangle on its continent (`assignments`: the client's UiMapAssignment rows); undefined
 * for a map without one.
 */
export function entranceInWorld([map, x, y]: Entrance, assignments: Row[]): Spawn | undefined {
    const row = assignments.find(
        (row) => integer(row, "UiMapID") === map && integer(row, "OrderIndex") === 0 && CONTINENTS.includes(integer(row, "MapID")),
    );
    if (!row) {
        return undefined;
    }
    // (x and y run up and to the left of a map, as a floor's)
    const [minX, minY, maxX, maxY] = [float(row, "Region_0"), float(row, "Region_1"), float(row, "Region_3"), float(row, "Region_4")];
    return { x: maxX - (y / 100) * (maxX - minX), y: maxY - (x / 100) * (maxY - minY), z: 0 };
}

/**
 * Where `entrances` are on the one floor of an instance that is the land around them
 * (OPEN_AIR): each place once. An entrance off the floor is a mistake, of the crop or of
 * the entrance.
 */
export function openAirArrivals(entrances: Entrance[], floor: Floor, assignments: Row[]): Arrival[] {
    const arrivals = new Map<string, Arrival>();
    for (const entrance of entrances) {
        const place = entranceInWorld(entrance, assignments);
        if (!place || !holds(floor, place)) {
            throw new Error(`the entrance ${entrance.join(", ")} is off the instance's map`);
        }
        const [x, y] = placeOn(floor, place);
        const arrival: Arrival = [1, round(x), round(y)];
        arrivals.set(arrival.join(","), arrival);
    }
    return [...arrivals.values()];
}

const quote = (text: string) => JSON.stringify(text);

/** `names`: DungeonEncounter ID -> its name in English and in French. */
export function renderLua(instances: Instance[], names: Map<number, [string, string]>, build: string, cmangos: string): string {
    const sources = [
        `Forever's DB2 tables (build ${build})`,
        `Cataclysm Classic's maps (${CATACLYSM_BUILD})`,
        "the encyclopedia's NPCs",
        `CMaNGOS (${cmangos})`,
        `QuestieDB (${QUESTIEDB_COMMIT.slice(0, 7)})`,
        "Santiago Reyes' drawn maps",
        ...(Object.keys(SPOTS).length > 0 ? [SPOTS_SOURCE] : []),
    ];
    const lines = [
        `-- Generated by tools/dungeons.ts from ${sources.slice(0, -1).join(", ")} and ${sources.at(-1)}. Do not edit.`,
        "-- Instance map ID (GetInstanceInfo) -> raid, english (its names in English, for searches",
        "-- in other languages), minLevel and maxLevel (the levels the group finder suggests it",
        "-- for, when it lists it), area (the one naming it), areas (every",
        "-- area of it: what the encyclopedia's records call their dungeon), entrances (where it",
        "-- is entered from, when known: map, a zone's UiMapID, x and y, 0 to 100), floors (each a map:",
        "-- name, the global string naming it, when the game has one, else area, the area naming",
        "-- it, or label, a string of ours, map.dungeons.levels.<label>; its size in pixels, its",
        "-- tiles' side and their file IDs, row by row, 0 for none, or the names of the addon's",
        "-- own textures, media/<name>.blp; left and top, for a floor cut out of the minimap: how",
        "-- far into its first tile it starts, in pixels), bosses in order (their NPCs; the",
        "-- encounter's name, and in French when it differs; display, the first NPC's face, a",
        "-- creature display ID, when known; floor, x and y, 0 to 1 from the floor's top left,",
        "-- when known), arrivals (where players arrive inside, when known: floor, x and y, as a",
        "-- boss's) and quests (by level).",
        "",
        "local _, ns = ...",
        "",
        'local Dungeons = ns:GetFeature("map", "dungeons")',
        "",
        "Dungeons.Data = {",
    ];
    for (const instance of instances) {
        lines.push(`    -- ${instance.name}`, `    [${instance.id}] = {`);
        if (instance.raid) {
            lines.push("        raid = true,");
        }
        if (instance.levels) {
            lines.push(`        minLevel = ${instance.levels[0]},`, `        maxLevel = ${instance.levels[1]},`);
        }
        lines.push(`        english = ${quote(instance.english)},`, `        area = ${instance.area},`, `        areas = { ${instance.areas.join(", ")} },`);
        if (instance.entrances.length > 0) {
            const entrances = instance.entrances.map(([map, x, y]) => `{ map = ${map}, x = ${x}, y = ${y} }`);
            lines.push(`        entrances = { ${entrances.join(", ")} },`);
        }
        lines.push("        floors = {");
        for (const floor of instance.floors) {
            const fields = [
                floor.name && `name = "${floor.name}"`,
                floor.area && `area = ${floor.area}`,
                floor.label && `label = "${floor.label}"`,
                `width = ${floor.width}`,
                `height = ${floor.height}`,
                `tile = ${floor.tile}`,
                floor.left !== undefined && `left = ${floor.left}`,
                floor.top !== undefined && `top = ${floor.top}`,
                `tiles = { ${floor.tiles.map((tile) => (typeof tile === "string" ? `"${tile}"` : tile)).join(", ")} }`,
            ];
            lines.push(`            { ${fields.filter(Boolean).join(", ")} },`);
        }
        lines.push("        },", "        bosses = {");
        for (const boss of instance.bosses) {
            const place = boss.floor === undefined ? "" : `, floor = ${boss.floor}, x = ${round(boss.x!)}, y = ${round(boss.y!)}`;
            const [name, french] = names.get(boss.encounter)!;
            const text = `, name = ${quote(name)}${french !== name ? `, frFR = ${quote(french)}` : ""}`;
            const display = boss.display === undefined ? "" : `, display = ${boss.display}`;
            lines.push(`            { npcs = { ${boss.npcs.join(", ")} }${text}${display}${place} },`);
        }
        lines.push("        },");
        if (instance.arrivals.length > 0) {
            const arrivals = instance.arrivals.map(([floor, x, y]) => `{ floor = ${floor}, x = ${x}, y = ${y} }`);
            lines.push(`        arrivals = { ${arrivals.join(", ")} },`);
        }
        lines.push(`        quests = { ${instance.quests.join(", ")} },`, "    },");
    }
    lines.push("}", "");
    return lines.join("\n");
}

if (import.meta.main) {
    const args = Bun.argv.slice(2);
    const build = buildArgument(args) ?? (await latestBuild());
    const refresh = args.includes("--refresh");
    const repoRoot = path.resolve(import.meta.dir, "..");
    const cache = path.join(repoRoot, CACHE);
    const forever = (name: string) => table(cache, name, build, refresh);
    const cataclysm = (name: string) => table(cache, name, CATACLYSM_BUILD, refresh);

    const mapCsv = await forever("Map");
    const areas = collectAreas(mapCsv, await forever("AreaTable"));
    const maps = new Map(parseCsv(mapCsv).map((row) => [integer(row, "ID"), row]));
    const minimapOf = async (mapID: number) => {
        const wdt = integer(maps.get(mapID)!, "WdtFileDataID");
        return minimapCells(await gameFile(cache, wdt, `wdt/${wdt}.wdt`, build, refresh));
    };

    const previewed = args.includes("--preview") ? Number(args[args.indexOf("--preview") + 1]) : undefined;
    if (previewed !== undefined && !maps.has(previewed)) {
        throw new Error("--preview needs an instance map's ID, e.g. --preview 3039");
    }
    // A picture's tile, as Forever's client holds it.
    const tile = (fileID: number) => gameFile(cache, fileID, `blp/${fileID}.blp`, build, refresh);
    const folder = path.join(cache, "preview");
    const areaNames = new Map(parseCsv(await forever("AreaTable")).map((row) => [integer(row, "ID"), row.AreaName_lang]));
    const levels = collectLevels(parseCsv(await forever("GroupFinderActivity")));
    const encounters = parseCsv(await forever("DungeonEncounter"));
    const french = new Map(
        parseCsv(await table(cache, "DungeonEncounter", build, refresh, "frFR")).map((row) => [integer(row, "ID"), row.Name_lang]),
    );
    const names = new Map(
        encounters.map((row): [number, [string, string]] => [
            integer(row, "ID"),
            [row.Name_lang, french.get(integer(row, "ID")) || row.Name_lang],
        ]),
    );
    const floorNames = new Set(
        parseCsv(await forever("GlobalStrings"))
            .map((row) => row.BaseTag)
            .filter((tag) => tag.startsWith("DUNGEON_FLOOR_")),
    );
    const questsOf = parseQuests(await readFile(path.join(repoRoot, QUESTS), "utf8"));

    const npcs = parseNPCs(await readFile(path.join(repoRoot, NPCS), "utf8"));
    const displays = new Map(npcs.map((npc) => [npc.id, npc.display]));
    const everyNPC = new Map<string, NPC[]>();
    for (const npc of npcs) {
        everyNPC.set(npc.name, [...(everyNPC.get(npc.name) ?? []), npc]);
    }

    // Cataclysm Classic's own files of a dungeon, where a place's room is read (a map's WDT
    // is the same file in both clients: Forever's Map names it).
    const cataclysmFile = (fileID: number) => gameFile(cache, fileID, `${CATACLYSM_BUILD}/files/${fileID}`, CATACLYSM_BUILD, refresh);

    const uiMaps = parseCsv(await cataclysm("UiMap"));
    const assignments = parseCsv(await cataclysm("UiMapAssignment"));
    const world = new World({
        UiMap: await cataclysm("UiMap"),
        UiMapAssignment: await cataclysm("UiMapAssignment"),
        UiMapXMapArt: await cataclysm("UiMapXMapArt"),
        UiMapArt: await cataclysm("UiMapArt"),
        UiMapArtStyleLayer: await cataclysm("UiMapArtStyleLayer"),
        UiMapArtTile: await cataclysm("UiMapArtTile"),
        WorldMapOverlay: await cataclysm("WorldMapOverlay"),
        WorldMapOverlayTile: await cataclysm("WorldMapOverlayTile"),
    });

    // The preview of an instance Cataclysm Classic has no map of: its minimap.
    if (previewed !== undefined && collectFloors(previewed, uiMaps, assignments, world, floorNames).length === 0) {
        const cells = await minimapOf(previewed);
        const whole = bounds(cells);
        const crop = MINIMAPS[previewed];
        await mkdir(folder, { recursive: true });
        await writeFile(path.join(folder, `${previewed}.png`), await preview(cells, whole, tile, true, crop));
        if (crop) {
            await writeFile(path.join(folder, `${previewed}.crop.png`), await preview(cells, crop, tile, false));
        }
        console.log(
            `${maps.get(previewed)!.MapName_lang}: ${cells.size} tiles, cells ${whole[0]}, ${whole[1]} to ${whole[2]}, ${whole[3]}` +
                ` (${path.relative(repoRoot, folder)}/${previewed}.png${crop ? ` and ${previewed}.crop.png` : ""})`,
        );
        process.exit(0);
    }

    const questie = await readEntrances(await questieDB(path.join(repoRoot, QUESTIEDB_CACHE), refresh));

    const sql = await dump(repoRoot, refresh);
    const spawns = new Map<number, Map<number, Spawn>>();
    const cmangos = sqlTables(sql, ["creature", "areatrigger_teleport"] as const);
    // The zones' rectangles in the world, for the instances that are a part of it (OPEN_AIR).
    const zoneRows = parseCsv(await forever("UiMapAssignment"));
    // The ways into each instance map, but those the client has inside it (they move within it).
    const inside = new Map(parseCsv(await forever("AreaTrigger")).map((row) => [integer(row, "ID"), integer(row, "ContinentID")]));
    const teleports = new Map<number, Teleport[]>();
    for (const row of cmangos.areatrigger_teleport) {
        const target = Number(row.target_map);
        if (inside.get(Number(row.id)) !== target) {
            const into = teleports.get(target) ?? [];
            into.push({
                id: Number(row.id),
                x: Number(row.target_position_x),
                y: Number(row.target_position_y),
                z: Number(row.target_position_z),
            });
            teleports.set(target, into);
        }
    }
    for (const row of cmangos.creature) {
        const onMap = spawns.get(Number(row.map)) ?? new Map<number, Spawn>();
        if (!onMap.has(Number(row.id))) {
            onMap.set(Number(row.id), { x: Number(row.position_x), y: Number(row.position_y), z: Number(row.position_z) });
        }
        spawns.set(Number(row.map), onMap);
    }

    const instances: Instance[] = [];
    const media = new Map<string, Uint8Array>();
    const leftOut: string[] = [];
    const unknownFloors: string[] = [];
    const unknownArrivals: string[] = [];
    let pins = 0;
    let bossCount = 0;
    for (const [mapID, areaIDs] of [...areas].sort((a, b) => a[0] - b[0])) {
        const map = maps.get(mapID)!;
        const pool = npcs.filter((npc) => areaIDs.includes(npc.dungeon));
        const missing: string[] = [];
        const matched = matchBosses(
            encounters.filter((row) => integer(row, "MapID") === mapID),
            pool,
            everyNPC,
            missing,
        );
        if (missing.length > 0) {
            leftOut.push(`${map.MapName_lang}: ${missing.join(", ")}`);
        }
        if (matched.length === 0) {
            continue;
        }
        // The area naming it: the one most of its NPCs are filed under, else its first.
        const counts = new Map<number, number>();
        pool.forEach((npc) => counts.set(npc.dungeon, (counts.get(npc.dungeon) ?? 0) + 1));
        const area = [...counts].sort((a, b) => b[1] - a[1] || a[0] - b[0])[0]?.[0] ?? areaIDs[0];

        const floors = collectFloors(mapID, uiMaps, assignments, world, floorNames);
        // (the spots are places on the drawn maps, and on no other)
        const drawn = floors.length === 0 && DRAWN[mapID] !== undefined;
        if (drawn) {
            for (const level of DRAWN[mapID]) {
                floors.push(drawnFloor(level));
                media.set(`${level.file}.blp`, await drawnTexture(cache, level, refresh));
            }
        } else if (floors.length === 0 && MINIMAPS[mapID]) {
            floors.push(minimapFloor(await minimapOf(mapID), MINIMAPS[mapID]));
        }
        const onMap = spawns.get(mapID) ?? new Map<number, Spawn>();
        const others = [...onMap.values()];
        // The room of a place several floors hold: what tells them apart.
        let rooms: Rooms | undefined;
        const roomAt = async (place: Spawn) => {
            const wdt = integer(map, "WdtFileDataID");
            if (!wdt || floors.filter((floor) => floor.rooms?.length && holds(floor, place)).length < 2) {
                return undefined;
            }
            rooms ??= new Rooms(await cataclysmFile(wdt), cataclysmFile);
            return rooms.at(place);
        };
        const bosses: Boss[] = [];
        for (const { npcs: ids, encounter } of matched) {
            const boss: Boss = { npcs: ids, encounter, display: displays.get(ids[0]) };
            const spot = drawn ? SPOTS[encounter] : undefined;
            if (spot && !floors[spot[0] - 1]) {
                throw new Error(`encounter ${encounter}: ${map.MapName_lang} has no level ${spot[0]}`);
            }
            const fixed = PINS[ids[0]] ?? spot;
            const spawn = ids.map((id) => onMap.get(id)).find((found) => found);
            const named = BOSS_FLOORS[ids[0]];
            if (named && !(spawn && floors[named - 1] && holds(floors[named - 1], spawn))) {
                throw new Error(`BOSS_FLOORS: floor ${named} of ${map.MapName_lang} doesn't hold NPC ${ids[0]}`);
            }
            if (fixed) {
                [boss.floor, boss.x, boss.y] = fixed;
            } else if (spawn && floors.length > 0) {
                const unknown = { value: false };
                const floor = named ?? floorOf(floors, spawn, others, unknown, await roomAt(spawn));
                if (floor !== undefined) {
                    boss.floor = floor;
                    [boss.x, boss.y] = placeOn(floors[floor - 1], spawn);
                } else if (unknown.value) {
                    unknownFloors.push(`${map.MapName_lang}: NPC ${ids[0]}`);
                }
            }
            pins += boss.floor === undefined ? 0 : 1;
            bosses.push(boss);
        }
        bossCount += bosses.length;
        const lost: number[] = [];
        const found = collectEntrances(areaIDs, questie.dungeons, questie.areaMaps, UNVERIFIED_ENTRANCES);
        const entrances = found.length > 0 ? found : (EXTRA_ENTRANCES[mapID] ?? []);
        const ways = drawn ? [] : (teleports.get(mapID) ?? []);
        for (const teleport of ways) {
            teleport.room = await roomAt(teleport);
        }
        // (on a drawn map, where the picture has its entrance, as the spots are its bosses)
        const arrivals = drawn
            ? (DRAWN_ARRIVALS[mapID] ?? [])
            : OPEN_AIR.has(mapID) && floors.length === 1
              ? openAirArrivals(entrances, floors[0], zoneRows)
              : collectArrivals(ways, floors, others, ARRIVAL_FLOORS, lost);
        for (const [level] of drawn ? arrivals : []) {
            if (!floors[level - 1]) {
                throw new Error(`DRAWN_ARRIVALS: ${map.MapName_lang} has no level ${level}`);
            }
        }
        lost.forEach((id) => unknownArrivals.push(`${map.MapName_lang}: teleport ${id}`));
        instances.push({
            id: mapID,
            name: map.MapName_lang,
            // Its names in English, found by in every language: its area's and its map's.
            english: [...new Set([areaNames.get(area), map.MapName_lang].filter((name) => name))].join(" "),
            raid: integer(map, "InstanceType") === RAID,
            levels: levels.get(mapID),
            area,
            areas: areaIDs,
            entrances,
            arrivals,
            floors,
            bosses,
            quests: areaIDs.flatMap((id) => questsOf.get(id) ?? []),
        });
    }

    // The preview of an instance with Cataclysm Classic's map: its floors under their pins.
    if (previewed !== undefined) {
        const instance = instances.find(({ id }) => id === previewed);
        if (!instance) {
            throw new Error(`--preview: ${maps.get(previewed)!.MapName_lang} has no boss, so no entry`);
        }
        await mkdir(folder, { recursive: true });
        const bossName = (boss: Boss) => names.get(boss.encounter)![0];
        for (const [index, floor] of instance.floors.entries()) {
            const marks: (Mark & { name: string })[] = [
                ...instance.bosses.flatMap((boss, order) =>
                    boss.floor === index + 1 ? [{ x: boss.x!, y: boss.y!, colour: order, name: bossName(boss) }] : [],
                ),
                ...instance.arrivals.filter(([level]) => level === index + 1).map(([, x, y]) => ({ x, y, name: "an arrival" })),
            ];
            const file = path.join(folder, `${previewed}-${index + 1}.png`);
            await writeFile(file, await floorPreview(floor, marks, tile));
            console.log(`${path.relative(repoRoot, file)}${floor.name ? ` (${floor.name})` : ""}`);
            for (const { x, y, colour, name } of marks) {
                const shown = colour === undefined ? "white" : COLOURS[colour % COLOURS.length][0];
                console.log(`  ${shown}: ${name}, at ${Math.round(x * floor.width)}, ${Math.round(y * floor.height)}`);
            }
        }
        console.log(`without a pin: ${instance.bosses.filter((boss) => boss.floor === undefined).map(bossName).join(", ") || "none"}`);
        process.exit(0);
    }

    // The drawn maps' textures, and none a level no longer has.
    const mediaFolder = path.join(repoRoot, MEDIA);
    await mkdir(mediaFolder, { recursive: true });
    for (const file of await readdir(mediaFolder)) {
        if (file.endsWith(".blp") && !media.has(file)) {
            await rm(path.join(mediaFolder, file));
        }
    }
    for (const [file, texture] of media) {
        await writeFile(path.join(mediaFolder, file), texture);
    }

    const output = path.join(repoRoot, OUTPUT);
    await writeFile(output, renderLua(instances, names, build, (await import("./cmangos")).CMANGOS_COMMIT.slice(0, 7)));
    // StyLua's layout, so `bun run lint` passes on the generated file.
    const stylua = Bun.spawnSync(["stylua", output], { stdout: "inherit", stderr: "inherit" });
    if (stylua.exitCode !== 0) {
        throw new Error("stylua failed on the generated file");
    }
    const withMaps = instances.filter((instance) => instance.floors.length > 0).length;
    console.log(`${OUTPUT}: ${instances.length} instances (${withMaps} with maps), ${bossCount} bosses, ${pins} placed (build ${build})`);
    console.log(`${MEDIA}: ${media.size} drawn maps, ${([...media.values()].reduce((sum, texture) => sum + texture.length, 0) / 1e6).toFixed(1)} MB`);
    console.log(`without a map: ${instances.filter((instance) => instance.floors.length === 0).map((instance) => instance.name).join(", ")}`);
    console.log(`without an entrance: ${instances.filter((instance) => instance.entrances.length === 0).map((instance) => instance.name).join(", ") || "none"}`);
    const arrived = instances.filter((instance) => instance.arrivals.length > 0).length;
    console.log(`arrivals: ${instances.reduce((sum, instance) => sum + instance.arrivals.length, 0)} in ${arrived} instances`);
    const unmarked = instances.filter((instance) => instance.floors.length > 0 && instance.arrivals.length === 0);
    console.log(`with a map and no arrival: ${unmarked.map((instance) => instance.name).join(", ") || "none"}`);
    console.log(`arrivals not placed, their floor unknown (ARRIVAL_FLOORS can name it):\n  ${unknownArrivals.join("\n  ") || "none"}`);
    console.log(`not placed, their floor unknown (several hold the boss; BOSS_FLOORS can name it):\n  ${unknownFloors.join("\n  ") || "none"}`);
    console.log(`encounters left out (no NPC of that name):\n  ${leftOut.join("\n  ") || "none"}`);
}

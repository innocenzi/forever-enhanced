// Where each dungeon is entered from, in the world: QuestieDB's Forever data, the
// download the encyclopedia's generator pins (tools/encyclopedia.ts: QUESTIEDB_COMMIT).
// Two of its files are read as text, never run:
// - support/Forever/Zones/dungeons.lua: a dungeon's area, the other areas it goes by and
//   its entrances, each a zone's area and a place on its map (0 to 100). Its table alone
//   is read: what the file changes under it for later expansions isn't Forever's (the
//   encyclopedia's export runs it as Classic Era too).
// - support/Forever/Zones/areaIdToUiMapId.lua: the map of each zone's area.
// The entrances QuestieDB's own audit doesn't vouch for are left out, as the encyclopedia
// leaves them out (UNVERIFIED_ENTRANCES). A dungeon its list lacks gets the entrances
// EXTRA_ENTRANCES gives it, written by hand.

import { readFile } from "node:fs/promises";
import path from "node:path";

/** A way into a dungeon: a zone's map (a UiMapID) and a place on it, 0 to 100. */
export type Entrance = [map: number, x: number, y: number];
/** QuestieDB's dungeon: every area it goes by, its own first, and its entrances by zone area. */
type Dungeon = { areas: number[]; entrances: [area: number, x: number, y: number][] };

/**
 * Instance map -> its entrances, for the instances QuestieDB's list lacks. Ours, from
 * guides: approximate, not checked in game.
 */
export const EXTRA_ENTRANCES: Record<number, Entrance[]> = {
    // The Crystal Vale (Season of Discovery's raid of Prince Thunderaan): a tent of the
    // Ravaged Twilight Camp, in the north west of Silithus. Warcraft Tavern's guide circles
    // the camp on the zone's map and shows the tent; GameWave's gives "around 22, 12". On the
    // client's minimap the camp is at 21 to 23, 8 to 10, where Highlord Demitrian stands
    // (21.7, 8.6).
    2804: [[1451, 22, 10]],
};

const DUNGEONS = "support/Forever/Zones/dungeons.lua";
const AREA_MAPS = "support/Forever/Zones/areaIdToUiMapId.lua";

const round = (value: number) => Math.round(value * 10) / 10;

/** The table of dungeons.lua: `[area] = {"name", {other areas} or nil, parent, {{area, x, y}, ...}},`. */
export function parseDungeons(lua: string): Dungeon[] {
    const start = lua.indexOf("local dungeons = {");
    const end = lua.indexOf("\n}", start);
    if (start < 0 || end < 0) {
        throw new Error(`${DUNGEONS}: no dungeons table`);
    }
    const dungeons: Dungeon[] = [];
    for (const line of lua.slice(start, end).split("\n").slice(1)) {
        if (!/^\s*\[/.test(line)) {
            continue;
        }
        const entry = line.match(/^\s*\[(\d+)\] = \{"[^"]*",\s*(nil|\{[\d,\s]*\}),\s*\d+,\s*\{(.*)\}\},/);
        if (!entry) {
            throw new Error(`${DUNGEONS}: a dungeon written another way: ${line.trim()}`);
        }
        const others = [...entry[2].matchAll(/\d+/g)].map((id) => Number(id[0]));
        const entrances = [...entry[3].matchAll(/\{\s*(\d+),\s*([\d.]+),\s*([\d.]+)\s*\}/g)];
        dungeons.push({
            areas: [Number(entry[1]), ...others],
            entrances: entrances.map((entrance) => [Number(entrance[1]), Number(entrance[2]), Number(entrance[3])]),
        });
    }
    return dungeons;
}

/** The areas' maps of areaIdToUiMapId.lua (its own table, not its overrides: those are for display). */
export function parseAreaMaps(lua: string): Map<number, number> {
    const start = lua.indexOf("ZoneDB.private.areaIdToUiMapId = [[");
    const end = lua.indexOf("]]", start);
    if (start < 0 || end < 0) {
        throw new Error(`${AREA_MAPS}: no areaIdToUiMapId table`);
    }
    const maps = new Map<number, number>();
    for (const pair of lua.slice(start, end).matchAll(/\[(\d+)\]\s*=\s*(\d+)/g)) {
        maps.set(Number(pair[1]), Number(pair[2]));
    }
    return maps;
}

/**
 * The entrances of the dungeon whose areas are `areaIDs`, each once, in QuestieDB's order;
 * none for a dungeon it doesn't know, or whose entrances are `unverified` (its dungeon area),
 * and none in a zone without a map.
 */
export function collectEntrances(
    areaIDs: number[],
    dungeons: Dungeon[],
    areaMaps: Map<number, number>,
    unverified: Set<number>,
): Entrance[] {
    const entrances = new Map<string, Entrance>();
    for (const dungeon of dungeons) {
        if (unverified.has(dungeon.areas[0]) || !dungeon.areas.some((area) => areaIDs.includes(area))) {
            continue;
        }
        for (const [area, x, y] of dungeon.entrances) {
            // (a zone Forever has no map of: a later expansion's dungeon, whose area ID
            // Forever uses for another place)
            const map = areaMaps.get(area);
            if (map) {
                const entrance: Entrance = [map, round(x), round(y)];
                entrances.set(entrance.join(","), entrance);
            }
        }
    }
    return [...entrances.values()];
}

/** QuestieDB's dungeons and areas' maps, from its download at `root`. */
export async function readEntrances(root: string): Promise<{ dungeons: Dungeon[]; areaMaps: Map<number, number> }> {
    return {
        dungeons: parseDungeons(await readFile(path.join(root, DUNGEONS), "utf8")),
        areaMaps: parseAreaMaps(await readFile(path.join(root, AREA_MAPS), "utf8")),
    };
}

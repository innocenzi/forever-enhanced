// A floor of a dungeon as Forever's client draws it, under its pins: to look at. The
// generator computes a pin's place and names a picture's tiles without seeing either:
// only the picture tells that it is the dungeon's (Forever's client holds another under
// some of Cataclysm Classic's tiles: PICTURES in tools/dungeons.ts) and that a pin stands
// in the room it should.

import type { Floor } from "../dungeons";
import { blank, decodeBlp, encodePng } from "../seamless/images";

/** The pins' colours, in the bosses' order: past the last, they come round again. */
export const COLOURS: [name: string, red: number, green: number, blue: number][] = [
    ["red", 255, 0, 0],
    ["green", 0, 255, 0],
    ["blue", 0, 128, 255],
    ["yellow", 255, 255, 0],
    ["magenta", 255, 0, 255],
    ["cyan", 0, 255, 255],
    ["orange", 255, 128, 0],
    ["purple", 128, 0, 255],
    ["dark green", 0, 128, 0],
    ["pink", 255, 160, 200],
];

/** A pin: its place on the floor (0 to 1, from its top left); colour: a boss's, of COLOURS (none: an arrival). */
export type Mark = { x: number; y: number; colour?: number };

// Half a pin's side, in pixels: a boss's, an arrival's.
const BOSS = 9;
const ARRIVAL = 5;

/** A PNG of a floor made of the game's files (`tile` gives one), a square on each mark. */
export async function floorPreview(floor: Floor, marks: Mark[], tile: (fileID: number) => Promise<Uint8Array>): Promise<Uint8Array> {
    const image = blank(floor.width, floor.height);
    const [left, top] = [floor.left ?? 0, floor.top ?? 0];
    const columns = Math.ceil((left + floor.width) / floor.tile);
    for (const [index, fileID] of floor.tiles.entries()) {
        if (typeof fileID !== "number" || fileID === 0) {
            continue;
        }
        const art = decodeBlp(await tile(fileID));
        const scale = art.width / floor.tile;
        const [x0, y0] = [(index % columns) * floor.tile - left, Math.floor(index / columns) * floor.tile - top];
        for (let y = Math.max(0, y0); y < Math.min(floor.height, y0 + floor.tile); y++) {
            for (let x = Math.max(0, x0); x < Math.min(floor.width, x0 + floor.tile); x++) {
                const from = (Math.floor((y - y0) * scale) * art.width + Math.floor((x - x0) * scale)) * 4;
                image.rgba.set(art.rgba.subarray(from, from + 3), (y * floor.width + x) * 4);
                image.rgba[(y * floor.width + x) * 4 + 3] = 255;
            }
        }
    }
    for (const mark of marks) {
        const [centerX, centerY] = [Math.round(mark.x * floor.width), Math.round(mark.y * floor.height)];
        const half = mark.colour === undefined ? ARRIVAL : BOSS;
        const [, red, green, blue] = mark.colour === undefined ? ["", 255, 255, 255] : COLOURS[mark.colour % COLOURS.length];
        for (let y = Math.max(0, centerY - half); y <= Math.min(floor.height - 1, centerY + half); y++) {
            for (let x = Math.max(0, centerX - half); x <= Math.min(floor.width - 1, centerX + half); x++) {
                // (a black edge, to stand out on any ground)
                const edge = Math.abs(x - centerX) >= half - 1 || Math.abs(y - centerY) >= half - 1;
                image.rgba.set(edge ? [0, 0, 0, 255] : [red, green, blue, 255], (y * floor.width + x) * 4);
            }
        }
    }
    return encodePng(image);
}

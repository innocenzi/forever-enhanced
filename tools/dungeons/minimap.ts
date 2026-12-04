// A dungeon's map from the client's own minimap: its map's WDT lists a minimap tile's
// file ID for every cell of its 64 by 64 grid (the MAID chunk), which the game draws
// in a texture like any other file. A floor made of them is the part of the grid a
// crop names, in cells (fractions too): the tiles it touches, and how far into the
// first one it starts.
//
// Cells run east (x) and south (y); a cell is 1600/3 yards wide, and cell 32,32's top
// left is the world's origin, world x running north and y west.

import type { Floor } from "../dungeons";
import { blank, decodeBlp, encodePng, type Image } from "../seamless/images";

/** A cell's side on a floor, in the floor's pixels: the tiles' own size. */
export const CELL = 512;
const GRID = 64;
const CELL_YARDS = 1600 / 3;
// A MAID entry: eight file IDs, the minimap tile's last.
const MAID_ENTRY = 32;
const MAID_MINIMAP = 28;

/** A map's minimap tiles: file ID by cell (`y * 64 + x`). */
export type Cells = Map<number, number>;
/** The part of the grid shown, in cells: left, top, right, bottom. */
export type Crop = [left: number, top: number, right: number, bottom: number];

/** The minimap tiles a WDT names. */
export function minimapCells(wdt: Uint8Array): Cells {
    const view = new DataView(wdt.buffer, wdt.byteOffset, wdt.byteLength);
    const cells: Cells = new Map();
    for (let offset = 0; offset + 8 <= wdt.length; ) {
        // (chunk tags are stored backwards)
        const tag = String.fromCharCode(wdt[offset + 3], wdt[offset + 2], wdt[offset + 1], wdt[offset]);
        const size = view.getUint32(offset + 4, true);
        if (tag === "MAID") {
            for (let cell = 0; cell < GRID * GRID; cell++) {
                const fileID = view.getUint32(offset + 8 + cell * MAID_ENTRY + MAID_MINIMAP, true);
                if (fileID > 0) {
                    cells.set(cell, fileID);
                }
            }
        }
        offset += 8 + size;
    }
    return cells;
}

/** The cells holding a tile: their bounds, as a crop of whole cells. */
export function bounds(cells: Cells): Crop {
    const xs = [...cells.keys()].map((cell) => cell % GRID);
    const ys = [...cells.keys()].map((cell) => Math.floor(cell / GRID));
    return [Math.min(...xs), Math.min(...ys), Math.max(...xs) + 1, Math.max(...ys) + 1];
}

/** The floor showing `crop` of the map's minimap. */
export function minimapFloor(cells: Cells, [left, top, right, bottom]: Crop): Floor {
    if (!(right > left && bottom > top)) {
        throw new Error(`empty crop ${left}, ${top}, ${right}, ${bottom}`);
    }
    const tiles: number[] = [];
    for (let y = Math.floor(top); y < Math.ceil(bottom); y++) {
        for (let x = Math.floor(left); x < Math.ceil(right); x++) {
            tiles.push(cells.get(y * GRID + x) ?? 0);
        }
    }
    if (tiles.every((fileID) => fileID === 0)) {
        throw new Error(`no minimap tile in ${left}, ${top}, ${right}, ${bottom}`);
    }
    return {
        width: Math.round((right - left) * CELL),
        height: Math.round((bottom - top) * CELL),
        tile: CELL,
        tiles,
        left: Math.round((left - Math.floor(left)) * CELL),
        top: Math.round((top - Math.floor(top)) * CELL),
        minX: (GRID / 2 - bottom) * CELL_YARDS,
        maxX: (GRID / 2 - top) * CELL_YARDS,
        minY: (GRID / 2 - right) * CELL_YARDS,
        maxY: (GRID / 2 - left) * CELL_YARDS,
    };
}

// Previews, for choosing a crop: the largest side they are drawn at, and their lines.
const PREVIEW_SIDE = 2048;
const CELL_LINE: [number, number, number] = [255, 0, 255];
const TENTH_LINE: [number, number, number] = [255, 255, 0];
const CROP_LINE: [number, number, number] = [0, 255, 255];

function line(image: Image, x0: number, y0: number, x1: number, y1: number, [r, g, b]: [number, number, number], alpha: number) {
    for (let y = Math.max(0, y0); y <= Math.min(image.height - 1, y1); y++) {
        for (let x = Math.max(0, x0); x <= Math.min(image.width - 1, x1); x++) {
            const at = (y * image.width + x) * 4;
            image.rgba[at] = Math.round(image.rgba[at] * (1 - alpha) + r * alpha);
            image.rgba[at + 1] = Math.round(image.rgba[at + 1] * (1 - alpha) + g * alpha);
            image.rgba[at + 2] = Math.round(image.rgba[at + 2] * (1 - alpha) + b * alpha);
            image.rgba[at + 3] = 255;
        }
    }
}

/**
 * A PNG of `shown` (a crop) of the map's minimap, at most PREVIEW_SIDE pixels a side.
 * With `grid`, lines mark the cells (magenta) and their tenths (yellow), and `outlined`,
 * if given, is drawn over it (cyan): what to read a crop from.
 */
export async function preview(
    cells: Cells,
    shown: Crop,
    tile: (fileID: number) => Promise<Uint8Array>,
    grid: boolean,
    outlined?: Crop,
): Promise<Uint8Array> {
    const [left, top, right, bottom] = shown;
    const step = Math.max(1, Math.ceil((Math.max(right - left, bottom - top) * CELL) / PREVIEW_SIDE));
    const side = CELL / step;
    const image = blank(Math.round((right - left) * side), Math.round((bottom - top) * side));
    for (let y = Math.floor(top); y < Math.ceil(bottom); y++) {
        for (let x = Math.floor(left); x < Math.ceil(right); x++) {
            const fileID = cells.get(y * GRID + x);
            if (!fileID) {
                continue;
            }
            const art = decodeBlp(await tile(fileID));
            const scale = art.width / side;
            for (let py = 0; py < side; py++) {
                for (let px = 0; px < side; px++) {
                    const tx = Math.round((x - left) * side) + px;
                    const ty = Math.round((y - top) * side) + py;
                    if (tx < 0 || ty < 0 || tx >= image.width || ty >= image.height) {
                        continue;
                    }
                    const from = (Math.floor(py * scale) * art.width + Math.floor(px * scale)) * 4;
                    image.rgba.set(art.rgba.subarray(from, from + 3), (ty * image.width + tx) * 4);
                    image.rgba[(ty * image.width + tx) * 4 + 3] = 255;
                }
            }
        }
    }
    if (grid) {
        for (let tenth = 0; tenth <= (right - left) * 10; tenth++) {
            const x = Math.round((tenth / 10) * side);
            const whole = tenth % 10 === 0;
            line(image, x - (whole ? 1 : 0), 0, x + (whole ? 1 : 0), image.height - 1, whole ? CELL_LINE : TENTH_LINE, whole ? 1 : 0.35);
        }
        for (let tenth = 0; tenth <= (bottom - top) * 10; tenth++) {
            const y = Math.round((tenth / 10) * side);
            const whole = tenth % 10 === 0;
            line(image, 0, y - (whole ? 1 : 0), image.width - 1, y + (whole ? 1 : 0), whole ? CELL_LINE : TENTH_LINE, whole ? 1 : 0.35);
        }
        if (outlined) {
            const [x0, y0, x1, y1] = [
                Math.round((outlined[0] - left) * side),
                Math.round((outlined[1] - top) * side),
                Math.round((outlined[2] - left) * side),
                Math.round((outlined[3] - top) * side),
            ];
            line(image, x0, y0 - 1, x1, y0 + 1, CROP_LINE, 1);
            line(image, x0, y1 - 1, x1, y1 + 1, CROP_LINE, 1);
            line(image, x0 - 1, y0, x0 + 1, y1, CROP_LINE, 1);
            line(image, x1 - 1, y0, x1 + 1, y1, CROP_LINE, 1);
        }
    }
    return encodePng(image);
}

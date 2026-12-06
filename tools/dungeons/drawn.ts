// A dungeon's map drawn by hand: Santiago Reyes' maps of Forever's own dungeons ("Atlas de
// Azeroth: Forever", https://sreyesmaps.com), which no game file holds. He lets addons
// use them, with credit and his watermark left as it is (his terms, on his site's
// project page): the addon ships them reduced, never cropped or retouched, so each still
// bears his name, and they stay his (modules/map/dungeons/media/CREDITS.txt).
//
// Each level is one picture of 3000 by 2000 pixels on his site, addressed by its
// content's hash: downloaded once into tools/.cache, reduced to WIDTH pixels wide and
// written as one texture, a BLP compressed as DXT1 (what the game's own maps are; a PNG
// of a painting is four times the size), in a square of SIDE pixels, a texture's sides
// being powers of two: the picture at its top, the rest black, clipped away in game.

import { Resvg } from "@resvg/resvg-js";
import type { Arrival, Floor } from "../dungeons";
import { blank, type Image } from "../seamless/images";
import { cached } from "../wago";

const SOURCE = "https://cdn.sanity.io/images/uomo7a9a/production";
const SOURCE_SIZE = "3000x2000";
/** A level's size in the addon, and its texture's side. */
const WIDTH = 1024;
const HEIGHT = 683;
const SIDE = 1024;

/**
 * A level of a dungeon: its picture (the hash in its address), the texture it is
 * written to (media/<file>.blp), and what names it when the dungeon has several, in the
 * client's language where the game has a name for it: `name`, a global string, or
 * `area`, an area; else `label`, a string of ours (map.dungeons.levels.<label>).
 */
export type Level = { image: string; file: string; name?: string; area?: number; label?: string };

/** Instance map -> its levels, in the order of the artist's own list. */
export const DRAWN: Record<number, Level[]> = {
    // City of Dalaran
    2959: [
        { image: "9ba8b6ebf8a446f8b4faeaf2aeee2c367e297eb2", file: "dalaran", area: 16544 },
        { image: "59306714ec76d9bdd2c0a47661782ba05fe357ab", file: "dalaran-underbelly", name: "DUNGEON_FLOOR_DALARAN2" },
    ],
    // The Drowned City
    2970: [
        { image: "54dae4b3bd673a65eb8af548503f630f5ed1da12", file: "drownedcity", area: 16550 },
        { image: "3ce86151f7ab78c323fc1e2c8471c9c3fc1e6f3d", file: "drownedcity-atalbyzal", area: 17046 },
    ],
    // Blackmaw Hold
    2974: [
        { image: "fb4ddf717d234cf500d6a2bc1809d6e58a5e0e4a", file: "blackmawhold", area: 16554 },
        { image: "67f609b77b77a11a8976d8fe8dac0bea9aa26f9e", file: "blackmawhold-grotto", area: 17310 },
        { image: "2ba0a3150041284c0c4d71a3915d2b0a0f5a9351", file: "blackmawhold-fallengrove", label: "fallenGrove" },
        { image: "0a603b09c528fad4b4578693a60ed688130a71dc", file: "blackmawhold-elders", label: "elders" },
        { image: "b5ff9320e043494f734e8603edf6f853a47adc31", file: "blackmawhold-burrow", label: "burrow" },
        { image: "98ac334759bdf1cdac418aa070cb9e2f244cd529", file: "blackmawhold-forbiddenmagic", label: "forbiddenMagic" },
    ],
    // Alcaz Prison
    2994: [
        { image: "7a9fa5d64f38cda71216ec3fab454e03726e9860", file: "alcazprison", label: "mainUnit" },
        { image: "faddb79c0a9aeb39a738d1068ce8697d31a221fd", file: "alcazprison-maximumsecurity", label: "maximumSecurity" },
    ],
    // Excavation Site: Wetlands
    2998: [{ image: "3f554cf2a1aada5052f241b9660c826777c95bf5", file: "excavationsite" }],
    // Ruins of Lordaeron
    2999: [{ image: "2905022d7097a9494239d686e79b919dbc942ada", file: "ruinsoflordaeron" }],
    // The Shaper's Terrace
    3001: [
        { image: "c43841722371699b3b8a20d35399695b7fe827b3", file: "shapersterrace", area: 16667 },
        { image: "2a0a3ca0152df6123072a21a992033313dcdbaab", file: "shapersterrace-prismatictalus", label: "prismaticTalus" },
    ],
    // Krol'dok Stronghold
    3039: [{ image: "8c76db457e5bef41effc364b3cd45fa3c86fb8ec", file: "kroldok" }],
    // The Hall of Thanes
    3065: [{ image: "2f84b5f1122715547a7f9290e7da27436a4da8dd", file: "hallofthanes" }],
};

/**
 * Instance map -> where players arrive inside, on its drawn map: [level (from 1, DRAWN's
 * order), x, y], x and y from 0 to 1 across the picture, from its top left.
 *
 * Ours, read by eye on the pictures: the middle of the golden swirl the artist marks an
 * entrance with, so that the addon's own mark of an entrance sits over it, as on the other
 * dungeons' maps. A picture redrawn may move its swirl: look again when a level's hash
 * changes. None was checked in game.
 */
export const DRAWN_ARRIVALS: Record<number, Arrival[]> = {
    // City of Dalaran: the end of the sewer, in the Underbelly (the city's level has no swirl)
    2959: [[2, 0.187, 0.842]],
    // The Drowned City: Sunken Hollow
    2970: [[1, 0.845, 0.523]],
    // Blackmaw Hold: Blackmaw Grove
    2974: [[1, 0.181, 0.738]],
    // Alcaz Prison: the Main Unit
    2994: [[1, 0.354, 0.162]],
    // Excavation Site: Wetlands
    2998: [[1, 0.888, 0.26]],
    // Ruins of Lordaeron
    2999: [[1, 0.612, 0.214]],
    // The Shaper's Terrace, entered from two places: the Highlands Causeway, Terrace Overlook
    3001: [
        [1, 0.024, 0.4],
        [1, 0.239, 0.694],
    ],
    // Krol'dok Stronghold
    3039: [[1, 0.203, 0.807]],
    // The Hall of Thanes: Anvilmar's Rest
    3065: [[1, 0.511, 0.948]],
};

/** The floor a level makes: its one texture, named as the level is. */
export function drawnFloor(level: Level): Floor {
    return {
        name: level.name,
        area: level.area,
        label: level.label,
        width: WIDTH,
        height: HEIGHT,
        tile: SIDE,
        tiles: [level.file],
    };
}

/** A level's texture, from its picture (kept in `cacheDir`/drawn). */
export async function drawnTexture(cacheDir: string, level: Level, refresh: boolean): Promise<Uint8Array> {
    const url = `${SOURCE}/${level.image}-${SOURCE_SIZE}.jpg`;
    const picture = decodeJpeg(await cached(`${cacheDir}/drawn/${level.image}.jpg`, url, refresh));
    const reduced = reduce(picture, WIDTH, HEIGHT);
    const square = blank(SIDE, SIDE);
    square.rgba.set(reduced.rgba);
    for (let at = 3; at < square.rgba.length; at += 4) {
        square.rgba[at] = 255;
    }
    return encodeBlp(square);
}

/** A JPEG's pixels (through resvg, which draws pictures at their own size as they are). */
function decodeJpeg(data: Uint8Array): Image {
    const [width, height] = SOURCE_SIZE.split("x").map(Number);
    const href = `data:image/jpeg;base64,${Buffer.from(data).toString("base64")}`;
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="${width}" height="${height}"><image width="${width}" height="${height}" xlink:href="${href}"/></svg>`;
    const rendered = new Resvg(svg).render();
    if (rendered.width !== width || rendered.height !== height) {
        throw new Error(`a picture of ${rendered.width}x${rendered.height}, not ${SOURCE_SIZE}`);
    }
    return { width, height, rgba: new Uint8Array(rendered.pixels) };
}

/**
 * `image` at `width` by `height`: every pixel the average of the pixels it covers, each
 * by the share of it covered (no pixel of the picture is skipped, as picking one in three
 * would: its thin lines and small letters stay).
 */
function reduce(image: Image, width: number, height: number): Image {
    // Along one axis: for each pixel of the result, the pixels it covers and their shares.
    const spans = (from: number, to: number) => {
        const scale = from / to;
        return Array.from({ length: to }, (_, index) => {
            const start = index * scale;
            const end = Math.min(from, (index + 1) * scale);
            const span: [at: number, share: number][] = [];
            for (let at = Math.floor(start); at < end; at++) {
                span.push([at, (Math.min(end, at + 1) - Math.max(start, at)) / scale]);
            }
            return span;
        });
    };
    const columns = spans(image.width, width);
    const rows = spans(image.height, height);
    // Columns first, into rows of the picture's own height.
    const narrow = new Float32Array(width * image.height * 3);
    for (let y = 0; y < image.height; y++) {
        for (let x = 0; x < width; x++) {
            let [r, g, b] = [0, 0, 0];
            for (const [at, share] of columns[x]) {
                const from = (y * image.width + at) * 4;
                r += image.rgba[from] * share;
                g += image.rgba[from + 1] * share;
                b += image.rgba[from + 2] * share;
            }
            narrow.set([r, g, b], (y * width + x) * 3);
        }
    }
    const reduced = blank(width, height);
    for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
            let [r, g, b] = [0, 0, 0];
            for (const [at, share] of rows[y]) {
                const from = (at * width + x) * 3;
                r += narrow[from] * share;
                g += narrow[from + 1] * share;
                b += narrow[from + 2] * share;
            }
            reduced.rgba.set([Math.round(r), Math.round(g), Math.round(b), 255], (y * width + x) * 4);
        }
    }
    return reduced;
}

// A BLP2 file: its header (the first mip's place and size, an unused palette), then
// the pixels. No mips: the game draws these near their own size.
const BLP_HEADER = 148 + 1024;

/** An opaque image as a BLP2 texture compressed as DXT1; its sides are multiples of 4. */
function encodeBlp(image: Image): Uint8Array {
    const body = encodeDxt1(image);
    const file = new Uint8Array(BLP_HEADER + body.length);
    const view = new DataView(file.buffer);
    file.set(new TextEncoder().encode("BLP2"), 0);
    view.setUint32(4, 1, true);
    // Compressed (2), no alpha (0 bits, DXT1), no mips.
    file.set([2, 0, 0, 0], 8);
    view.setUint32(12, image.width, true);
    view.setUint32(16, image.height, true);
    view.setUint32(20, BLP_HEADER, true);
    view.setUint32(84, body.length, true);
    file.set(body, BLP_HEADER);
    return file;
}

type Color = [r: number, g: number, b: number];

const to565 = ([r, g, b]: Color) => (Math.round((r * 31) / 255) << 11) | (Math.round((g * 63) / 255) << 5) | Math.round((b * 31) / 255);
const from565 = (value: number): Color => [
    (((value >> 11) & 31) * 255) / 31,
    (((value >> 5) & 63) * 255) / 63,
    ((value & 31) * 255) / 31,
];
const clamp = (value: number) => Math.max(0, Math.min(255, value));

/**
 * DXT1: each block of 4 by 4 pixels as two colors of 16 bits and, for each pixel, which
 * of the four colors on the line between them it is. The two colors are the ends of the
 * block's pixels along the direction they vary most in, then moved to where the pixels
 * given to each of the four are closest to it, while that gets closer.
 */
function encodeDxt1({ width, height, rgba }: Image): Uint8Array {
    if (width % 4 !== 0 || height % 4 !== 0) {
        throw new Error(`a texture of ${width}x${height}: its sides must be multiples of 4`);
    }
    const out = new Uint8Array((width / 4) * (height / 4) * 8);
    const pixels: Color[] = Array.from({ length: 16 }, () => [0, 0, 0]);
    let at = 0;
    for (let by = 0; by < height; by += 4) {
        for (let bx = 0; bx < width; bx += 4) {
            for (let index = 0; index < 16; index++) {
                const from = ((by + (index >> 2)) * width + bx + (index & 3)) * 4;
                pixels[index] = [rgba[from], rgba[from + 1], rgba[from + 2]];
            }
            const [first, second, indices] = encodeBlock(pixels);
            out[at] = first & 255;
            out[at + 1] = first >> 8;
            out[at + 2] = second & 255;
            out[at + 3] = second >> 8;
            for (let row = 0; row < 4; row++) {
                out[at + 4 + row] =
                    indices[row * 4] | (indices[row * 4 + 1] << 2) | (indices[row * 4 + 2] << 4) | (indices[row * 4 + 3] << 6);
            }
            at += 8;
        }
    }
    return out;
}

// How far along the line from the first color to the second each index's color is.
const WEIGHTS = [0, 1, 1 / 3, 2 / 3];

/** The pixels' nearest colors among the four of `first` and `second`, and how far off they are. */
function assign(pixels: Color[], first: number, second: number): [indices: number[], error: number] {
    const [a, b] = [from565(first), from565(second)];
    const palette = WEIGHTS.map((weight): Color => [a[0] + (b[0] - a[0]) * weight, a[1] + (b[1] - a[1]) * weight, a[2] + (b[2] - a[2]) * weight]);
    const indices: number[] = [];
    let error = 0;
    for (const [r, g, b] of pixels) {
        let [best, nearest] = [0, Infinity];
        for (let index = 0; index < 4; index++) {
            const distance = (r - palette[index][0]) ** 2 + (g - palette[index][1]) ** 2 + (b - palette[index][2]) ** 2;
            if (distance < nearest) {
                [best, nearest] = [index, distance];
            }
        }
        indices.push(best);
        error += nearest;
    }
    return [indices, error];
}

function encodeBlock(pixels: Color[]): [first: number, second: number, indices: number[]] {
    const mean: Color = [0, 0, 0];
    for (const pixel of pixels) {
        for (let channel = 0; channel < 3; channel++) {
            mean[channel] += pixel[channel] / 16;
        }
    }
    // The direction the pixels vary most in: their covariance's main axis.
    const covariance = [0, 0, 0, 0, 0, 0];
    for (const pixel of pixels) {
        const [r, g, b] = [pixel[0] - mean[0], pixel[1] - mean[1], pixel[2] - mean[2]];
        covariance[0] += r * r;
        covariance[1] += r * g;
        covariance[2] += r * b;
        covariance[3] += g * g;
        covariance[4] += g * b;
        covariance[5] += b * b;
    }
    let axis: Color = [1, 1, 1];
    for (let step = 0; step < 8; step++) {
        const next: Color = [
            covariance[0] * axis[0] + covariance[1] * axis[1] + covariance[2] * axis[2],
            covariance[1] * axis[0] + covariance[3] * axis[1] + covariance[4] * axis[2],
            covariance[2] * axis[0] + covariance[4] * axis[1] + covariance[5] * axis[2],
        ];
        const length = Math.hypot(...next);
        if (length < 1e-6) {
            break;
        }
        axis = [next[0] / length, next[1] / length, next[2] / length];
    }
    let [low, high] = [Infinity, -Infinity];
    for (const pixel of pixels) {
        const along = (pixel[0] - mean[0]) * axis[0] + (pixel[1] - mean[1]) * axis[1] + (pixel[2] - mean[2]) * axis[2];
        low = Math.min(low, along);
        high = Math.max(high, along);
    }
    const end = (along: number): Color => [clamp(mean[0] + axis[0] * along), clamp(mean[1] + axis[1] * along), clamp(mean[2] + axis[2] * along)];
    let first = to565(end(high));
    let second = to565(end(low));
    let [indices, error] = assign(pixels, first, second);
    for (let step = 0; step < 3 && first !== second; step++) {
        // The two colors closest to the pixels as they are now given: least squares.
        let [aa, ab, bb] = [0, 0, 0];
        const [sumA, sumB]: [Color, Color] = [
            [0, 0, 0],
            [0, 0, 0],
        ];
        for (let index = 0; index < 16; index++) {
            const b = WEIGHTS[indices[index]];
            const a = 1 - b;
            aa += a * a;
            ab += a * b;
            bb += b * b;
            for (let channel = 0; channel < 3; channel++) {
                sumA[channel] += a * pixels[index][channel];
                sumB[channel] += b * pixels[index][channel];
            }
        }
        const determinant = aa * bb - ab * ab;
        if (Math.abs(determinant) < 1e-6) {
            break;
        }
        const better = (which: 0 | 1) =>
            to565(
                [0, 1, 2].map((channel) =>
                    clamp(
                        which === 0
                            ? (sumA[channel] * bb - sumB[channel] * ab) / determinant
                            : (sumB[channel] * aa - sumA[channel] * ab) / determinant,
                    ),
                ) as Color,
            );
        const [nextFirst, nextSecond] = [better(0), better(1)];
        const [nextIndices, nextError] = assign(pixels, nextFirst, nextSecond);
        if (nextError >= error) {
            break;
        }
        [first, second, indices, error] = [nextFirst, nextSecond, nextIndices, nextError];
    }
    if (first === second) {
        // (one color: every pixel the first, which reads the same in either order)
        return [first, second, new Array(16).fill(0)];
    }
    if (first < second) {
        // The first must be the greater, or the block is read as three colors and a
        // transparent one: swapped, each pixel's color is the one facing it.
        return [second, first, indices.map((index) => [1, 0, 3, 2][index])];
    }
    return [first, second, indices];
}

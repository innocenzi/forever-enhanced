// The room of a dungeon a place is in, which tells its floor.
//
// A dungeon is a building: a model (WMO) made of groups, its rooms, each bearing an ID
// (MOGP's uniqueID, the WMOGroupID of WMOAreaTable). Cataclysm Classic's UiMapAssignment
// gives every floor its rooms by that ID, and the client shows the floor of the room the
// player stands in. A place's room is the one whose ground is under it: the group holding
// the nearest triangle below the place, among the groups whose box holds it.
//
// Everything is read in the files of the build the assignments are of: the IDs are that
// build's. Forever's own models renumber them (Blackrock Spire's rooms are 13045 and up in
// Cataclysm Classic's, 84077 and up in Forever's, in the same order), while the dungeons
// stand where they stood: a Classic spawn is on the ground of Cataclysm Classic's model,
// to a fifth of a yard (Shadowfang Keep's and Blackrock Spire's bosses).
//
// - The map's WDT: the building the whole map is (MODF: a map without terrain), else the
//   object file of each of its cells (MAID: the cell's _obj0.adt), whose MODF places the
//   buildings standing on that cell.
// - A building's root file: its rooms' boxes (MOGI) and their files (GFID).
// - A room's file: its ID, its vertices and its triangles (MOGP: uniqueID, MOVT, MOVI).
//
// A building is placed in the map files' frame (x: 17066.67 - the world's y; y: the height;
// z: 17066.67 - the world's x), turned by degrees. One turned around the vertical only is
// read (every dungeon's is); a tilted one is skipped, and a place on it has no room.

/** A place in the world, in yards: x north, y west, z up. */
export type Place = { x: number; y: number; z: number };
/** A game file by its ID, of the build the rooms' IDs are of. */
export type Loader = (fileID: number) => Promise<Uint8Array>;

type Box = [minX: number, minY: number, minZ: number, maxX: number, maxY: number, maxZ: number];
// origin: where the building's own origin is, in the frame a place is brought to (below).
type Placement = { model: number; origin: [x: number, y: number, z: number]; yaw: number; box?: Box };
type Model = { boxes: Box[]; files: number[] };
type Group = { id: number; vertices: Float32Array; triangles: Uint16Array };

const GRID = 64;
const CELL_YARDS = 1600 / 3;
// The middle of the grid: the world's origin, in the map files' frame.
const MIDDLE = (GRID / 2) * CELL_YARDS;
// A MAID entry: eight file IDs, the cell's object file second.
const MAID_ENTRY = 32;
const MAID_OBJECTS = 4;
// A placement (MODF): the model's file ID, a unique ID, position, rotation, box, flags.
const MODF_ENTRY = 64;
// A group's header (MOGP), before its own chunks, and where its ID is in it.
const MOGP_HEADER = 68;
const MOGP_ID = 56;
// How far above a place its ground is looked for, in yards: a spawn can be a little under it.
const REACH = 2;

function* chunks(file: Uint8Array, from = 0, to = file.length) {
    const view = new DataView(file.buffer, file.byteOffset, file.byteLength);
    for (let offset = from; offset + 8 <= to; ) {
        // (chunk tags are stored backwards)
        const tag = String.fromCharCode(file[offset + 3], file[offset + 2], file[offset + 1], file[offset]);
        const size = view.getUint32(offset + 4, true);
        yield { tag, size, offset: offset + 8, view };
        offset += 8 + size;
    }
}

function box(view: DataView, offset: number): Box {
    return [0, 4, 8, 12, 16, 20].map((at) => view.getFloat32(offset + at, true)) as Box;
}

/** The buildings a MODF chunk places; `whole`: the one a map without terrain is. */
function placements(view: DataView, offset: number, size: number, whole: boolean): Placement[] {
    const placed: Placement[] = [];
    for (let entry = offset; entry + MODF_ENTRY <= offset + size; entry += MODF_ENTRY) {
        const [x, y, z, tilt, turn, roll] = [8, 12, 16, 20, 24, 28].map((at) => view.getFloat32(entry + at, true));
        if (tilt !== 0 || roll !== 0) {
            continue;
        }
        // (a whole map's building is placed from the world's origin, not from the grid's corner)
        const shift = whole ? MIDDLE : 0;
        placed.push({
            model: view.getUint32(entry, true),
            origin: [z + shift, x + shift, y],
            yaw: (turn * Math.PI) / 180,
            box: whole ? undefined : box(view, entry + 32),
        });
    }
    return placed;
}

/** The rooms of a map: `wdt` is the map's WDT, `load` gives the files it names. */
export class Rooms {
    private whole: Placement[] = [];
    private cells = new Map<number, number>();
    private placed = new Map<number, Promise<Placement[]>>();
    private models = new Map<number, Promise<Model>>();
    private groups = new Map<number, Promise<Group>>();

    constructor(
        wdt: Uint8Array,
        private load: Loader,
    ) {
        for (const { tag, size, offset, view } of chunks(wdt)) {
            if (tag === "MODF") {
                this.whole = placements(view, offset, size, true);
            } else if (tag === "MAID") {
                for (let cell = 0; cell < GRID * GRID; cell++) {
                    const fileID = view.getUint32(offset + cell * MAID_ENTRY + MAID_OBJECTS, true);
                    if (fileID > 0) {
                        this.cells.set(cell, fileID);
                    }
                }
            }
        }
    }

    /** The ID of the room a place is in, or undefined when no building has ground under it. */
    async at(place: Place): Promise<number | undefined> {
        let room: number | undefined;
        let nearest = Infinity;
        for (const placement of await this.around(place)) {
            // The place, from the building's origin and along its axes.
            const [east, south] = [MIDDLE - place.x - placement.origin[0], MIDDLE - place.y - placement.origin[1]];
            const [cos, sin] = [Math.cos(placement.yaw), Math.sin(placement.yaw)];
            const [x, y, z] = [cos * east + sin * south, cos * south - sin * east, place.z - placement.origin[2]];
            const model = await this.model(placement.model);
            for (const [index, [minX, minY, minZ, maxX, maxY, maxZ]] of model.boxes.entries()) {
                if (x < minX || x > maxX || y < minY || y > maxY || z < minZ - REACH || z > maxZ + REACH) {
                    continue;
                }
                const group = await this.group(model.files[index]);
                const drop = fall(group, x, y, z + REACH);
                if (drop < nearest) {
                    nearest = drop;
                    room = group.id;
                }
            }
        }
        return room;
    }

    /** The buildings that may hold a place: the whole map's, else those of its cell whose box holds it. */
    private async around(place: Place): Promise<Placement[]> {
        if (this.whole.length > 0) {
            return this.whole;
        }
        const cell = Math.floor(GRID / 2 - place.x / CELL_YARDS) * GRID + Math.floor(GRID / 2 - place.y / CELL_YARDS);
        const fileID = this.cells.get(cell);
        if (fileID === undefined) {
            return [];
        }
        if (!this.placed.has(cell)) {
            this.placed.set(
                cell,
                this.load(fileID).then((file) =>
                    [...chunks(file)].flatMap(({ tag, size, offset, view }) => (tag === "MODF" ? placements(view, offset, size, false) : [])),
                ),
            );
        }
        const [x, y, z] = [MIDDLE - place.y, place.z, MIDDLE - place.x];
        return (await this.placed.get(cell)!).filter(
            ({ box }) => box && x >= box[0] && x <= box[3] && y >= box[1] - REACH && y <= box[4] + REACH && z >= box[2] && z <= box[5],
        );
    }

    private model(fileID: number): Promise<Model> {
        if (!this.models.has(fileID)) {
            this.models.set(
                fileID,
                this.load(fileID).then((file) => {
                    const model: Model = { boxes: [], files: [] };
                    for (const { tag, size, offset, view } of chunks(file)) {
                        if (tag === "MOGI") {
                            // (an entry: flags, the group's box, its name)
                            for (let entry = offset; entry + 32 <= offset + size; entry += 32) {
                                model.boxes.push(box(view, entry + 4));
                            }
                        } else if (tag === "GFID") {
                            for (let entry = offset; entry + 4 <= offset + size; entry += 4) {
                                model.files.push(view.getUint32(entry, true));
                            }
                        }
                    }
                    // (GFID then lists the groups' less detailed versions, which aren't read)
                    if (model.files.length < model.boxes.length) {
                        throw new Error(`model ${fileID}: ${model.boxes.length} groups, ${model.files.length} files`);
                    }
                    return model;
                }),
            );
        }
        return this.models.get(fileID)!;
    }

    private group(fileID: number): Promise<Group> {
        if (!this.groups.has(fileID)) {
            this.groups.set(
                fileID,
                this.load(fileID).then((file) => {
                    const group: Group = { id: 0, vertices: new Float32Array(0), triangles: new Uint16Array(0) };
                    for (const { tag, size, offset, view } of chunks(file)) {
                        if (tag !== "MOGP") {
                            continue;
                        }
                        group.id = view.getUint32(offset + MOGP_ID, true);
                        for (const part of chunks(file, offset + MOGP_HEADER, offset + size)) {
                            if (part.tag === "MOVT") {
                                group.vertices = Float32Array.from({ length: part.size / 4 }, (_, index) => view.getFloat32(part.offset + index * 4, true));
                            } else if (part.tag === "MOVI") {
                                group.triangles = Uint16Array.from({ length: part.size / 2 }, (_, index) => view.getUint16(part.offset + index * 2, true));
                            }
                        }
                    }
                    return group;
                }),
            );
        }
        return this.groups.get(fileID)!;
    }
}

/** How far under a point (the group's own frame) the group's nearest triangle is: Infinity without one. */
function fall({ vertices, triangles }: Group, x: number, y: number, z: number): number {
    let nearest = Infinity;
    for (let index = 0; index + 2 < triangles.length; index += 3) {
        const [a, b, c] = [triangles[index] * 3, triangles[index + 1] * 3, triangles[index + 2] * 3];
        const [ax, ay, bx, by, cx, cy] = [vertices[a], vertices[a + 1], vertices[b], vertices[b + 1], vertices[c], vertices[c + 1]];
        // The point's weights on the triangle seen from above; a wall has no area there.
        const area = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy);
        if (Math.abs(area) < 1e-9) {
            continue;
        }
        const u = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / area;
        const v = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / area;
        if (u < 0 || v < 0 || u + v > 1) {
            continue;
        }
        const drop = z - (u * vertices[a + 2] + v * vertices[b + 2] + (1 - u - v) * vertices[c + 2]);
        if (drop >= 0 && drop < nearest) {
            nearest = drop;
        }
    }
    return nearest;
}

// CMaNGOS's Classic database (GPL-3.0, github.com/cmangos/classic-db), for what
// the client's data doesn't hold because the server keeps it: creature stats.
// Its values are the emulator's (from the original game where it could tell),
// not Blizzard's: check what is built on them in game.
// The full dump at CMANGOS_COMMIT is downloaded once into tools/.cache/cmangos/,
// shared by every generator reading it.

import path from "node:path";
import type { Row } from "./wago";
import { cached } from "./wago";

export const CMANGOS_COMMIT = "28ef6259c782928b08a8dc9cacf6bc02e64f2b29";
const DUMP = "Full_DB/ClassicDB_1_12_1_z2815.sql.gz";
const CACHE = "tools/.cache/cmangos";

/** The SQL dump at CMANGOS_COMMIT, kept in `<repoRoot>/tools/.cache/cmangos/`. */
export async function dump(repoRoot: string, refresh: boolean): Promise<string> {
    const url = `https://raw.githubusercontent.com/cmangos/classic-db/${CMANGOS_COMMIT}/${DUMP}`;
    const gzipped = await cached(path.join(repoRoot, CACHE, `${CMANGOS_COMMIT}.sql.gz`), url, refresh);
    return new TextDecoder().decode(Bun.gunzipSync(new Uint8Array(gzipped)));
}

// One row's values from a `(...)` tuple of an INSERT, from `start` (just past
// its opening parenthesis); returns them and the index past its closing one.
function tuple(body: string, start: number): [string[], number] {
    const values: string[] = [];
    let value = "";
    let quoted = false;
    for (let i = start; i < body.length; i++) {
        const c = body[i];
        if (quoted) {
            if (c === "\\") {
                value += body[++i];
            } else if (c === "'") {
                quoted = false;
            } else {
                value += c;
            }
        } else if (c === "'") {
            quoted = true;
        } else if (c === ",") {
            values.push(value);
            value = "";
        } else if (c === ")") {
            values.push(value);
            return [values, i + 1];
        } else {
            value += c;
        }
    }
    throw new Error("unterminated row");
}

/** A table's column names, from its CREATE TABLE. */
function columns(sql: string, name: string): string[] {
    const create = sql.indexOf(`CREATE TABLE \`${name}\` (`);
    if (create < 0) {
        throw new Error(`no table ${name} in the dump`);
    }
    const result: string[] = [];
    for (const line of sql.slice(create, sql.indexOf(") ENGINE", create)).split("\n").slice(1)) {
        const column = line.match(/^ {2}`(\w+)`/);
        if (column) {
            result.push(column[1]);
        }
    }
    return result;
}

const INSERT = "INSERT INTO `";
const VALUES = "` VALUES ";

/** Tables' rows, by column name (the dump's mysqldump layout), reading the dump once. */
export function sqlTables<Name extends string>(sql: string, names: readonly Name[]): Record<Name, Row[]> {
    const tableColumns = new Map<string, string[]>(names.map((name) => [name, columns(sql, name)]));
    const rows = Object.fromEntries(names.map((name) => [name, [] as Row[]])) as Record<string, Row[]>;
    for (let start = 0; start < sql.length; ) {
        const newline = sql.indexOf("\n", start);
        const end = newline < 0 ? sql.length : newline;
        if (sql.startsWith(INSERT, start)) {
            const close = sql.indexOf("`", start + INSERT.length);
            const name = sql.slice(start + INSERT.length, close);
            const names = tableColumns.get(name);
            if (names && sql.startsWith(VALUES, close)) {
                const line = sql.slice(start, end);
                for (let i = close + VALUES.length - start; i < line.length; ) {
                    if (line[i] !== "(") {
                        i++;
                        continue;
                    }
                    const [values, next] = tuple(line, i + 1);
                    if (values.length !== names.length) {
                        throw new Error(`${name}: ${values.length} values for ${names.length} columns`);
                    }
                    rows[name].push(Object.fromEntries(names.map((column, index) => [column, values[index]])));
                    i = next;
                }
            }
        }
        start = end + 1;
    }
    return rows as Record<Name, Row[]>;
}

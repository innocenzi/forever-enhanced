// Small helpers the encyclopedia's generator files share (tools/encyclopedia.ts and its
// encyclopedia/ modules).

/** The list `lists` holds for `key`, created empty the first time. */
export function listOf<K, V>(lists: Map<K, V[]>, key: K): V[] {
    let list = lists.get(key);
    if (!list) {
        list = [];
        lists.set(key, list);
    }
    return list;
}

/** The IDs of `list` once each, ascending. */
export const sorted = (list: number[] | undefined) => [...new Set(list ?? [])].sort((a, b) => a - b);

export type Counts = Record<string, number>;

/** Adds `by` to the tally of `what`. */
export function count(counts: Counts, what: string, by = 1): void {
    counts[what] = (counts[what] ?? 0) + by;
}

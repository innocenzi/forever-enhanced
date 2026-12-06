# Seamless map (`bun run seamless`)

`tools/seamless.ts` writes `modules/map/seamless/data.lua` and `modules/map/seamless/media/`. Its header lists every output. The rules are in `tools/seamless/`: `ownership.ts` (which zone's map shows where: the shares), `landmarks.ts` (`LANDMARKS`, `FILLS`: what the shares get wrong, listed by hand), `paper.ts` (blank paper), `world.ts` (the game's map tables, `OPENMAP_COMMIT`). Read the header of the one you change.

## When to rerun

- After a content patch.
- After changing the shares, a landmark or a fill.
- After bumping `OPENMAP_COMMIT` in `tools/seamless/world.ts` (OpenMap's zone masks).

To change only the shares, regenerate on the shipped build: `bun run seamless --build <build>`, the build on line 1 of `modules/map/seamless/data.lua`.

## Preview

The media are binary PNGs: check them out of the game, on the zones whose `data.lua` entries changed and on every place you touched.

```bash
bun tools/seamless/preview.ts [--unexplored] [--no-cities] <left> <top> <right> <bottom> [px per world unit] [out.png]
```

- The box is on Azeroth's map, normalized: `0.70 0.60 0.84 0.74` is Duskwood and around. Default output: `tools/.cache/seamless/preview.png`. Run `bun run seamless` first.
- Read the image: no holes, no doubled art at zone borders.
- Check again with `--unexplored` (no explored-area pieces): the game hides unexplored pieces by default, and a zone's base art under them can differ a lot (blank parchment where the pieces draw mountains).
- `--no-cities` shows the map as it is zoomed out, before the cities are drawn.
- Preview before and after a change, with the same box.

## Fixing a seam: landmarks

A seam that cuts what the maps draw (a town, wall or range at a map's edge, a zone's blank margin over its neighbour, sea taken for land) is fixed in `tools/seamless/landmarks.ts`, not in the share rules.

1. Find which zone draws the problem: the masks' alpha at that point.
2. Measure the place on that zone's art (`composeArt` in `tools/seamless/paper.ts`: base and pieces).
3. Add to `LANDMARKS` a disc or a polygon on that zone's map: drawn whole, or given up with `hide` (on a continent: its land paper).
4. Where two zones' landmarks overlap, the later one owns the overlap: keep their order.
5. Regenerate on the shipped build (`--build`), so only the shares change. Preview before and after.

## Filling a gap: fills

Where two maps don't meet (blank paper between their torn edges, with mountains on both sides), or where no map draws a place (blank parchment ringed by mountains, south of Mount Hyjal), a fill (`FILLS` in `landmarks.ts`) draws a copy of a zone's art moved there.

- A fill is drawn under every zone, each over the ones before (a coast copied from elsewhere on the map over the mountains it ends).
- Its polygon is where the copy lies, in its zone's map coordinates before the move.
- A fill leaves its zone's blank parchment out, so blocks copied side by side add up to their drawings.
- Copy blocks of base art (unexplored) without labels, roads or icons in their pieces (explored), and overlap them.
- Inside other maps, those maps `hide` the place first, or their parchment covers the fill: every map whose torn edge reaches it (list the zones over a point by their rects).

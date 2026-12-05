-- The stitched art: every zone's map on one canvas. Each region is placed once,
-- in world units, on `root`, at the corner of the seamless view's canvas
-- (view.lua), which the view scales and moves: nothing under it moves on its own.
--
-- Layers, bottom to top, and the zoom where each fades in. The zoom is by how much
-- of the world is in view (View's DetailScale): 1, the whole world's area.
--   world        blank sea (media/sea.png: a zone map's open sea), then Azeroth's art, always
--   continents   their art, edges faded (CONTINENTS_IN), and blank land paper
--                (media/land.png: a zone map's undiscovered parchment) on their land
--                (media/land/: inland, off the zones' seas)
--                As the zones come in (MUTE), the world's and continents' art fades out
--                (at that zoom it's blurry, its names huge) and the land paper in: past
--                every zone's map there's blank paper, sea and land, as on a map
--                that doesn't draw a place.
--   zones        each zone once, one frame per zone, biggest first: its base art and
--                its explored-area pieces (explored ones from the client, the rest
--                from Seamless.Pieces, shown with "unexplored" on), all through its
--                share of the world (media/zone, tools/seamless/ownership.ts: every
--                place inside some zone's map is one zone's, fading into the next),
--                tinted toward the palette every zone shares (Seamless.Tints) (DETAIL),
--                and over its base art's blank parchment (media/blank), under its
--                pieces, the blank land paper: unexplored land looks the same in every
--                zone, and as past them, not like each zone's own parchment (tinted its
--                way, its edges showing where zones meet)
--   cities       their base art, round-faded, as they come to fill the view (CITY_IN)
--   whole        the zone or city the view is on (SetView, PickWhole: the one whose land is
--                in the view's middle, zoomed in on far enough, WHOLE_IN; a zone's map
--                reaches well past its border, over its neighbours' land drawn its own way,
--                so not the one whose map covers the most of the view; out of combat the
--                view mostly hands Blizzard's map back on a zone before that), whole: its art
--                unmasked, on its own parchment (no land paper), so the map reads as it
--                does on its own, its edge lying over the stitched art around it. Built
--                the first time it's picked; fading in or out over WHOLE_FADE seconds as
--                the view comes to it or leaves it. The zone the view hands Blizzard's map
--                back to is drawn whole as the view glides to it (SetHandOff), so the art
--                fades out onto Blizzard's own.
--   fills      under the zones (on their layer), each over the ones before: where two maps
--                don't meet, or one draws blank parchment, a copy of one zone's art
--                (Seamless.Fills), moved, drawn as the zone is but through its fill's mask
--                (media/fill), which leaves its blank parchment out, so its mountains and coast
--                run on over the gap
-- A zone without its share takes its whole map less a thin border (media/feather-thin).
--
-- Only what's near the view is drawn (Cull): a zone's textures get their file
-- the first time they come near it, a few each frame (the loader), fading in.
-- A hidden texture lets go of its anchor: the game lays out again everything
-- anchored to a frame that moves, hidden or not, on each frame of a pan or zoom.

local _, ns = ...

local Seamless = ns:GetFeature("map", "seamless")
local Geometry = Seamless.Geometry

local Art = {}
Seamless.Art = Art

local WORLD = Geometry.WORLD
local MEDIA = Seamless.MEDIA
local FEATHER_THIN = MEDIA .. "feather-thin.png"
local FEATHER_WIDE = MEDIA .. "feather-wide.png"
local FEATHER_ROUND = MEDIA .. "feather-round.png"

-- Zooms each layer fades in across: { from, to }.
local CONTINENTS_IN = { 1.3, 1.7 }
-- The zones' detail: a hint of it from DETAIL_HINT (at HINT strength), all of it by DETAIL.
local DETAIL_HINT = { 1.8, 3 }
local HINT = 0.3
local DETAIL = { 3, 4.5 }
-- A city: shares of the zoom where it fills the view.
local CITY_IN = { 0.2, 0.4 }
-- The map drawn whole: how far the view is zoomed in on it (its size over the view's, 1
-- where it just fits, as the map opens) for it to be drawn whole (`enter`), and to stay so
-- (`leave`), apart so a zoom between them never flicks it (a zone only well zoomed in:
-- until then, its neighbours' own art is worth seeing); the share of the land in view it
-- keeps its place with once the view's middle is another zone's (PickWhole), counted at
-- OWNED_GRID points each way; seconds it fades in or out over (never resting half faded
-- over the stitched art).
local WHOLE_IN = { city = { enter = 0.7, leave = 0.55 }, zone = { enter = 1.5, leave = 1.2 } }
local WHOLE_KEEP, OWNED_GRID = 0.5, 5
local WHOLE_FADE = 0.2
-- The world and continent art giving way to blank paper. The sea paper reaches
-- SEA_REACH world sizes past the world on every side; a paper tile spans as much of the
-- world as on the map it comes from (Seamless.Papers), drawn twice: at its size, and at
-- PAPER_OVER times it at PAPER_OVER_ALPHA, offset, so its tiling never shows.
local MUTE = { 3.5, 5 }
local SEA_REACH = 1
local PAPER_OVER, PAPER_OVER_ALPHA, PAPER_OVER_SHIFT = 2.618, 0.5, 0.37

-- Files set per frame: at least LOAD_LEAST, a queue's share over LOAD_FRAMES, at most LOAD_MOST.
local LOAD_LEAST, LOAD_FRAMES, LOAD_MOST = 40, 6, 60
local LOAD_FADE = 0.3

-- The box round the view whose art is drawn: MARGIN of the view's size past
-- it on every side; redone once the view comes KEEP of its size near the box's
-- edge, or zoomed in ZOOM_IN times since (the box would be much too big).
local MARGIN, KEEP, ZOOM_IN = 0.35, 0.1, 1.6

local root
local layers = {}
local worldWidth, worldHeight
local muted
local detailShown = false
local unexploredShown = false
local cullBox

-- region -> { x, y, width, height } in world units
local places = {}
-- texture -> its file, until the loader sets it
local files = {}
-- texture -> whether ShowZone shows it
local shown = {}
-- mapID -> { kind = "zone" | "city", entries = { { texture, u0, v0, u1, v1, piece } }, near, visible }
local zones = {}
-- { frame, mapID, fill = the zoom where it fills the view, alpha }
local cities = {}
-- mapID -> { left, right, top, bottom }: its rect, and its fills' (normalized on the world)
local reaches = {}
-- mapID -> the map whole: { kind = "whole", frame, entries, near, visible, weight, alpha },
-- weight going to 1 while it's the map drawn whole, to 0 after
local wholes = {}
-- the view on the world ({ u, v, u0, v0, u1, v1 }: its middle and corners), the maps under
-- its middle (Geometry:ChainAt), and the map drawn whole
local view
local middle
local wholeMapID
-- the zone the view is handing Blizzard's map back to: drawn whole whatever the zoom
local handOffMapID
-- mapID -> piece key -> { unexplored }: one per piece, shared by its copies
local pieces = {}
-- the world's and continents' art textures, muted as the zones come in
local backdrop = {}
-- the continents' blank land paper, faded in as their art fades out
local papers = {}

local function Anchor(region)
    local place = places[region]
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", root, "TOPLEFT", place[1], -place[2])
    region:SetSize(place[3], place[4])
end

local function Put(region, x, y, width, height)
    places[region] = { x, y, width, height }
    Anchor(region)
end

-- 0 to 1 as `zoom` goes across `range` ({ from, to }), eased.
local function Smooth(zoom, range)
    local t = math.max(0, math.min(1, (zoom - range[1]) / (range[2] - range[1])))
    return t * t * (3 - 2 * t)
end

-- Below this alpha, a layer is gone: hidden (drawn at alpha 0 it still costs its size in fill).
local GONE = 0.003

local function Fade(region, alpha)
    region:SetAlpha(alpha)
    region:SetShown(alpha > GONE)
end

-- The file loader ------------------------------------------------------------------------

-- The textures waiting for their file: queue[queueStart] to queue[queueEnd]. (Its ends are
-- counted: once its front is taken, the table has holes, and # can't measure it.)
local queue, queueStart, queueEnd = {}, 1, 0
local queued = {}
local fading = {}
local loader = CreateFrame("Frame")
loader:Hide()

-- texture -> true: it shows as soon as it has its file (its frame fades in itself)
local instant = {}

local function Load(texture, instantly)
    if files[texture] and not queued[texture] then
        instant[texture] = instantly or nil
        queued[texture] = true
        queueEnd = queueEnd + 1
        queue[queueEnd] = texture
        loader:Show()
    end
end

loader:SetScript("OnUpdate", function(self)
    local now = GetTime()
    local waiting = queueEnd - queueStart + 1
    local most = math.min(LOAD_MOST, math.max(LOAD_LEAST, math.ceil(waiting / LOAD_FRAMES)))
    for _ = 1, math.min(most, waiting) do
        local texture = queue[queueStart]
        queue[queueStart] = nil
        queueStart = queueStart + 1
        queued[texture] = nil
        texture:SetTexture(files[texture], nil, nil, "TRILINEAR")
        files[texture] = nil
        if instant[texture] then
            instant[texture] = nil
        else
            texture:SetAlpha(0)
            fading[texture] = now
        end
    end
    if queueStart > queueEnd then
        queue, queueStart, queueEnd = {}, 1, 0
    end
    for texture, start in pairs(fading) do
        local t = (now - start) / LOAD_FADE
        if t >= 1 then
            texture:SetAlpha(1)
            fading[texture] = nil
        else
            texture:SetAlpha(t * t * (3 - 2 * t))
        end
    end
    if queueStart > queueEnd and next(fading) == nil then
        self:Hide()
    end
end)

-- Placing art ----------------------------------------------------------------------------

local function Pow2(n)
    local p = 16
    while p < n do
        p = p * 2
    end
    return p
end

-- A map's art rectangle in world units: left, top, world units per art pixel (sx, sy), its art layer.
local function Placement(mapID)
    local artWidth, artHeight, layer = Geometry:ArtSize(mapID)
    local left, right, top, bottom = Geometry:Rect(mapID)
    if not artWidth or not left then
        return nil
    end
    return {
        left = left * worldWidth,
        top = top * worldHeight,
        sx = (right - left) * worldWidth / artWidth,
        sy = (bottom - top) * worldHeight / artHeight,
        layer = layer,
    }
end

-- A mask over a map's whole art, on `parent` (it masks textures of that frame).
local function Mask(parent, placement, file)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    local layer = placement.layer
    Put(mask, placement.left, placement.top, layer.layerWidth * placement.sx, layer.layerHeight * placement.sy)
    return mask
end

-- An image `width` x `height` at (x, y) in a map's art, cut in the art's tiles (file IDs,
-- row-major). A base art's tiles are whole files cropped at the art's edge; an overlay's
-- last row and column are files of the next power of two. With `options.entries`, the
-- tiles are a zone's: their files wait for ShowZone, and they're listed there. With
-- `options.within` ({ left, top, right, bottom } in world units), only the tiles reaching it.
local function Tiles(parent, placement, list, x, y, width, height, options)
    local layer = placement.layer
    local tileWidth, tileHeight = layer.tileWidth, layer.tileHeight
    local cols, rows = math.ceil(width / tileWidth), math.ceil(height / tileHeight)
    for row = 1, rows do
        local pixelHeight = row < rows and tileHeight or height - (rows - 1) * tileHeight
        local fileHeight = (row < rows or not options.overlay) and tileHeight or Pow2(pixelHeight)
        for col = 1, cols do
            local file = list[(row - 1) * cols + col]
            local pixelWidth = col < cols and tileWidth or width - (cols - 1) * tileWidth
            local fileWidth = (col < cols or not options.overlay) and tileWidth or Pow2(pixelWidth)
            local tx = placement.left + (x + (col - 1) * tileWidth) * placement.sx
            local ty = placement.top + (y + (row - 1) * tileHeight) * placement.sy
            local tw, th = pixelWidth * placement.sx, pixelHeight * placement.sy
            local within = options.within
            local inside = not within
                or tx + tw > within[1] and tx < within[3] and ty + th > within[2] and ty < within[4]
            if file and pixelWidth > 0 and pixelHeight > 0 and inside then
                local texture = parent:CreateTexture(nil, "ARTWORK", nil, options.sublevel or 0)
                texture:SetTexCoord(0, pixelWidth / fileWidth, 0, pixelHeight / fileHeight)
                for _, mask in ipairs(options.masks) do
                    texture:AddMaskTexture(mask)
                end
                if options.tint then
                    texture:SetVertexColor(options.tint[1], options.tint[2], options.tint[3])
                end
                places[texture] = { tx, ty, tw, th }
                if options.entries then
                    files[texture] = tonumber(file) or file
                    texture:Hide()
                    table.insert(options.entries, {
                        texture,
                        tx / worldWidth,
                        ty / worldHeight,
                        (tx + tw) / worldWidth,
                        (ty + th) / worldHeight,
                        options.piece,
                    })
                else
                    texture:SetTexture(tonumber(file) or file, nil, nil, "TRILINEAR")
                    Anchor(texture)
                    table.insert(backdrop, texture)
                end
            end
        end
    end
end

-- A map's whole base art (at `placement`, its own by default; within `within`, see Tiles).
local function BaseArt(parent, mapID, masks, entries, tint, placement, within)
    placement = placement or Placement(mapID)
    local list = placement and C_Map.GetMapArtLayerTextures(mapID, 1)
    if not list or #list == 0 then
        return
    end
    local layer = placement.layer
    local options = { masks = masks(placement), entries = entries, tint = tint, within = within }
    Tiles(parent, placement, list, 0, 0, layer.layerWidth, layer.layerHeight, options)
end

local function PieceKey(width, height, x, y)
    return width .. ":" .. height .. ":" .. x .. ":" .. y
end

-- Every explored-area piece of a zone: fn(files, x, y, width, height, piece). The client
-- lists the explored ones; the rest come from the game's tables (Seamless.Pieces).
local function EachPiece(mapID, fn)
    pieces[mapID] = pieces[mapID] or {}
    local seen = {}
    local function Piece(key, unexplored)
        local piece = pieces[mapID][key] or {}
        piece.unexplored = unexplored
        pieces[mapID][key] = piece
        return piece
    end
    for _, info in ipairs(C_MapExplorationInfo.GetExploredMapTextures(mapID) or {}) do
        local key = PieceKey(info.textureWidth, info.textureHeight, info.offsetX, info.offsetY)
        seen[key] = true
        if not info.isShownByMouseOver then
            local piece = Piece(key, false)
            fn(info.fileDataIDs, info.offsetX, info.offsetY, info.textureWidth, info.textureHeight, piece)
        end
    end
    for _, data in ipairs(Seamless.Pieces[C_Map.GetMapArtID(mapID)] or {}) do
        local key = PieceKey(data[1], data[2], data[3], data[4])
        if not seen[key] then
            fn({ select(5, unpack(data)) }, data[3], data[4], data[1], data[2], Piece(key, true))
        end
    end
end

-- Whether the zone has explored-area pieces (else it's a city).
local function HasPieces(mapID)
    return #(Seamless.Pieces[C_Map.GetMapArtID(mapID)] or {}) > 0
        or #(C_MapExplorationInfo.GetExploredMapTextures(mapID) or {}) > 0
end

-- Copy `copy` (1 or 2, see Paper) of blank paper ("land" or "sea", media/<kind>.png) over a
-- rectangle in world units, not anchored yet. Its tiling follows the world, not the
-- rectangle, so papers that overlap or meet match.
local function PaperTexture(parent, drawLayer, sublevel, kind, copy, x, y, width, height)
    local tile = Seamless.Papers[kind] * (copy == 1 and 1 or PAPER_OVER)
    local shift = copy == 1 and 0 or PAPER_OVER_SHIFT
    local texture = parent:CreateTexture(nil, drawLayer, nil, sublevel + copy - 1)
    texture:SetTexture(MEDIA .. kind .. ".png", "REPEAT", "REPEAT")
    local s, t = x / tile + shift, y / tile + shift * 1.7
    texture:SetTexCoord(s, s + width / tile, t, t + height / tile)
    texture:SetVertexColor(1, 1, 1, copy == 1 and 1 or PAPER_OVER_ALPHA)
    places[texture] = { x, y, width, height }
    return texture
end

-- Blank paper tiled over a rectangle in world units, twice (PAPER_OVER): the two textures,
-- the second over the first (its strength in its vertex colour).
local function Paper(parent, drawLayer, sublevel, kind, x, y, width, height)
    local list = {}
    for copy = 1, 2 do
        local texture = PaperTexture(parent, drawLayer, sublevel, kind, copy, x, y, width, height)
        Anchor(texture)
        table.insert(list, texture)
    end
    return list
end

-- A zone, on its own frame: its base art, the land paper over its blank parchment, then its
-- pieces, all through its share of the world; when `whole`, unmasked and without the paper:
-- the paper can't reach right up to the ink, and around names the zone's own, darker,
-- parchment would show through as a box. Sublevels: base art 0, the paper 1 and 2,
-- unexplored pieces 3, explored ones 4. With `fill` (one of Seamless.Fills), its copy
-- instead: moved, through the fill's mask (without its blank parchment: no paper), only the
-- tiles reaching where it shows.
local function ZoneArt(frame, mapID, entries, whole, fill, index)
    local placement = Placement(mapID)
    if not placement then
        return
    end
    local layer = placement.layer
    local width, height = layer.layerWidth * placement.sx, layer.layerHeight * placement.sy
    local within
    if fill then
        placement.left = placement.left + fill[2]
        placement.top = placement.top + fill[3]
        within = {
            placement.left + fill[4] * width,
            placement.top + fill[5] * height,
            placement.left + fill[6] * width,
            placement.top + fill[7] * height,
        }
    end
    local masks = {}
    if fill then
        masks[1] = Mask(frame, placement, MEDIA .. "fill\\" .. index .. ".png")
    elseif not whole then
        local share = Seamless.Zones[mapID] and MEDIA .. "zone\\" .. mapID .. ".png" or FEATHER_THIN
        masks[1] = Mask(frame, placement, share)
    end
    local tint = Seamless.Tints[mapID]
    if fill and fill[8] then
        local r, g, b = 1, 1, 1
        if tint then
            r, g, b = tint[1], tint[2], tint[3]
        end
        tint = { r * fill[8], g * fill[9], b * fill[10] }
    end
    BaseArt(frame, mapID, function()
        return masks
    end, entries, tint, placement, within)
    if Seamless.Zones[mapID] and not whole and not fill then
        local blankMask = Mask(frame, placement, MEDIA .. "blank\\" .. mapID .. ".png")
        for copy = 1, 2 do
            local texture =
                PaperTexture(frame, "ARTWORK", 1, "land", copy, placement.left, placement.top, width, height)
            texture:AddMaskTexture(masks[1])
            texture:AddMaskTexture(blankMask)
            texture:Hide()
            local right, bottom = placement.left + width, placement.top + height
            table.insert(entries, {
                texture,
                placement.left / worldWidth,
                placement.top / worldHeight,
                right / worldWidth,
                bottom / worldHeight,
            })
        end
    end
    EachPiece(mapID, function(list, x, y, pieceWidth, pieceHeight, piece)
        -- (explored pieces over the rest, where they overlap)
        local options = {
            overlay = true,
            sublevel = piece.unexplored and 3 or 4,
            masks = masks,
            entries = entries,
            piece = piece,
            tint = tint,
            within = within,
        }
        Tiles(frame, placement, list, x, y, pieceWidth, pieceHeight, options)
    end)
end

-- Showing what's near the view ------------------------------------------------------------

local function IsNear(entry)
    local box = cullBox
    return entry[4] > box[1] and entry[2] < box[3] and entry[5] > box[2] and entry[3] < box[4]
end

-- Shows a zone's (or a whole map's) textures near the view, as far as its layer shows, and
-- loads their files.
local function ShowArt(zone)
    local drawn = zone.near and (zone.kind == "zone" and detailShown or zone.kind ~= "zone" and zone.visible)
    for _, entry in ipairs(zone.entries) do
        local texture, piece = entry[1], entry[6]
        local show = drawn and IsNear(entry) and not (piece and piece.unexplored and not unexploredShown) or false
        if shown[texture] ~= show then
            shown[texture] = show
            if show then
                Anchor(texture)
                texture:Show()
                -- (a whole map fades in itself, as the middle moves to it)
                Load(texture, zone.kind == "whole")
            else
                texture:Hide()
                texture:ClearAllPoints()
            end
        end
    end
end

local function ShowZone(mapID)
    ShowArt(zones[mapID])
    if wholes[mapID] then
        ShowArt(wholes[mapID])
    end
end

local function ShowZones()
    if not cullBox then
        return
    end
    for mapID in pairs(zones) do
        ShowZone(mapID)
    end
end

-- Building -------------------------------------------------------------------------------

-- A frame for art at frame level `level`, under `parent` (root by default) for its alpha.
local function Layer(level, parent)
    local frame = CreateFrame("Frame", nil, parent or root)
    frame:SetAllPoints(root)
    frame:SetFrameLevel(level)
    return frame
end

-- Builds the art on `canvas` (the seamless view's, in world units: its corner is the
-- world's), between frame levels `level` and `level + range`.
local function Build(canvas, level, range)
    worldWidth, worldHeight = Geometry:Size()
    root = CreateFrame("Frame", nil, canvas)
    root:SetSize(1, 1)
    root:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, 0)
    root:SetFrameLevel(level)
    root:Hide()
    layers.world = Layer(level)
    layers.continents = Layer(level + 1)
    layers.zones = Layer(level + 2)
    layers.cities = Layer(level + range - 2)
    layers.wholes = Layer(level + range - 1)

    local reachX, reachY = SEA_REACH * worldWidth, SEA_REACH * worldHeight
    Paper(layers.world, "BACKGROUND", -8, "sea", -reachX, -reachY, worldWidth + 2 * reachX, worldHeight + 2 * reachY)
    BaseArt(layers.world, WORLD, function()
        return {}
    end)
    for _, mapID in ipairs(Geometry:Continents()) do
        BaseArt(layers.continents, mapID, function(placement)
            return { Mask(layers.continents, placement, FEATHER_WIDE) }
        end)
        local placement = Placement(mapID)
        if Seamless.Lands[mapID] and placement then
            local layer = placement.layer
            local width, height = layer.layerWidth * placement.sx, layer.layerHeight * placement.sy
            local land = Mask(layers.continents, placement, MEDIA .. "land\\" .. mapID .. ".png")
            local list = Paper(layers.continents, "ARTWORK", 1, "land", placement.left, placement.top, width, height)
            for _, paper in ipairs(list) do
                paper:AddMaskTexture(land)
                table.insert(papers, paper)
            end
        end
    end

    -- Zones biggest first, so small zones land on top. A zone without explored-area
    -- pieces is a city.
    local list = {}
    local area = {}
    for _, info in ipairs(C_Map.GetMapChildrenInfo(WORLD, Enum.UIMapType.Zone, true) or {}) do
        local left, right, top, bottom = Geometry:Rect(info.mapID)
        if left and Geometry:ArtSize(info.mapID) then
            area[info.mapID] = (right - left) * (bottom - top)
            table.insert(list, info.mapID)
        end
    end
    table.sort(list, function(a, b)
        return area[a] > area[b] or area[a] == area[b] and a < b
    end)
    -- (the fills under them, each over the ones before)
    local zoneLevel = level + 2 + #Seamless.Fills
    for _, mapID in ipairs(list) do
        local entries = {}
        if HasPieces(mapID) then
            zoneLevel = math.min(zoneLevel + 1, level + range - 3)
            ZoneArt(Layer(zoneLevel, layers.zones), mapID, entries)
            zones[mapID] = { kind = "zone", entries = entries }
        else
            local frame = Layer(level + range - 2, layers.cities)
            BaseArt(frame, mapID, function(placement)
                return { Mask(frame, placement, FEATHER_ROUND) }
            end, entries)
            local left, right = Geometry:Rect(mapID)
            zones[mapID] = { kind = "city", entries = entries }
            table.insert(cities, { frame = frame, mapID = mapID, fill = 1 / (right - left) })
        end
        reaches[mapID] = { Geometry:Rect(mapID) }
    end
    -- The fills, under every zone, each over the ones before; their textures are their zone's,
    -- shown with it.
    for index, fill in ipairs(Seamless.Fills) do
        local mapID = fill[1]
        if zones[mapID] and zones[mapID].kind == "zone" then
            ZoneArt(Layer(level + 2 + index, layers.zones), mapID, zones[mapID].entries, false, fill, index)
            local reach = reaches[mapID]
            local x, y = fill[2] / worldWidth, fill[3] / worldHeight
            reach[1] = math.min(reach[1], reach[1] + x)
            reach[2] = math.max(reach[2], reach[2] + x)
            reach[3] = math.min(reach[3], reach[3] + y)
            reach[4] = math.max(reach[4], reach[4] + y)
        end
    end
end

-- The map whole (see the top of the file), on its own frame.
local function BuildWhole(mapID)
    local frame = Layer(layers.wholes:GetFrameLevel(), layers.wholes)
    local entries = {}
    if zones[mapID].kind == "zone" then
        ZoneArt(frame, mapID, entries, true)
    else
        BaseArt(frame, mapID, function()
            return {}
        end, entries)
    end
    Fade(frame, 0)
    -- (near the view as its zone is: its tiles show once it fades in, FadeWhole)
    wholes[mapID] = { kind = "whole", frame = frame, entries = entries, weight = 0, near = zones[mapID].near }
end

-- Whether the view is zoomed in on the zone or city far enough to draw it whole (less far
-- to keep it so): its size over the view's, on the side that fits it.
local function IsZoomedIn(mapID)
    local left, right, top, bottom = Geometry:Rect(mapID)
    local zoomedIn = math.min((right - left) / (view.u1 - view.u0), (bottom - top) / (view.v1 - view.v0))
    local range = WHOLE_IN[zones[mapID].kind]
    return zoomedIn >= (mapID == wholeMapID and range.leave or range.enter)
end

-- A whole map's alpha: how far it's faded in as the map drawn whole.
local function FadeWhole(mapID)
    local whole = wholes[mapID]
    local alpha = whole.weight
    if whole.alpha ~= alpha then
        whole.alpha = alpha
        Fade(whole.frame, alpha)
        if whole.visible ~= (alpha > GONE) then
            whole.visible = alpha > GONE
            if cullBox then
                ShowArt(whole)
            end
        end
    end
end

-- The whole maps' weights, toward the map drawn whole.
local crossfade = CreateFrame("Frame")
crossfade:Hide()
crossfade:SetScript("OnUpdate", function(self, elapsed)
    local moving = false
    for mapID, whole in pairs(wholes) do
        local target = mapID == wholeMapID and 1 or 0
        if whole.weight ~= target then
            local step = elapsed / WHOLE_FADE
            if target > whole.weight then
                whole.weight = math.min(target, whole.weight + step)
            else
                whole.weight = math.max(target, whole.weight - step)
            end
            FadeWhole(mapID)
            moving = moving or whole.weight ~= target
        end
    end
    if not moving then
        self:Hide()
    end
end)

-- Whether the map's rectangle reaches the view's middle.
local function Reaches(mapID)
    local left, right, top, bottom = Geometry:Rect(mapID)
    return view.u >= left and view.u <= right and view.v >= top and view.v <= bottom
end

-- The share of the view whose land is the map's (the game's zones, at OWNED_GRID points each way).
local function OwnedShare(mapID)
    local owned = 0
    for row = 1, OWNED_GRID do
        local v = view.v0 + (row - 0.5) / OWNED_GRID * (view.v1 - view.v0)
        for col = 1, OWNED_GRID do
            local u = view.u0 + (col - 0.5) / OWNED_GRID * (view.u1 - view.u0)
            for _, chained in ipairs(Geometry:ChainAt(u, v)) do
                if chained == mapID then
                    owned = owned + 1
                    break
                end
            end
        end
    end
    return owned / (OWNED_GRID * OWNED_GRID)
end

-- The map drawn whole (see the top of the file): the deepest zone or city under the view's
-- middle zoomed in on far enough. The one drawn whole stays so while it's still zoomed in on,
-- reaches the middle and holds WHOLE_KEEP of the land in view (unless the middle comes to a
-- city's), so a pan just over a border doesn't swap it.
local function PickWhole()
    if not view then
        return
    end
    local pick
    for _, mapID in ipairs(middle) do
        if zones[mapID] and IsZoomedIn(mapID) then
            pick = mapID
        end
    end
    local current = wholeMapID
    if handOffMapID and zones[handOffMapID] then
        pick = handOffMapID
    elseif
        current
        and current ~= pick
        and not (pick and zones[pick].kind == "city")
        and IsZoomedIn(current)
        and Reaches(current)
        and OwnedShare(current) >= WHOLE_KEEP
    then
        pick = current
    end
    if pick ~= wholeMapID then
        wholeMapID = pick
        if pick and not wholes[pick] then
            BuildWhole(pick)
        end
        crossfade:Show()
    end
end

-- Shows the art on `canvas` (the seamless view's, in world units: its corner is the world's),
-- between frame levels `level` and `level + range`, built the first time. What's near the
-- view is worked out again in full on the next SetView.
function Art:Show(canvas, level, range)
    if not root then
        Build(canvas, level, range)
    end
    root:Show()
    cullBox = nil
end

function Art:Hide()
    if root then
        root:Hide()
    end
end

-- The layers' fades for `zoom` (by how much of the world is in view: see the top of the file).
function Art:SetZoom(zoom)
    if not root then
        return
    end
    Fade(layers.continents, Smooth(zoom, CONTINENTS_IN))
    -- (in steps: every world and continent texture is redrawn on a change)
    local mute = math.floor(Smooth(zoom, MUTE) * 20 + 0.5) / 20
    if mute ~= muted then
        muted = mute
        for _, texture in ipairs(backdrop) do
            Fade(texture, 1 - mute)
        end
        for _, paper in ipairs(papers) do
            Fade(paper, mute)
        end
    end
    local detail = HINT * Smooth(zoom, DETAIL_HINT) + (1 - HINT) * Smooth(zoom, DETAIL)
    Fade(layers.zones, detail)
    local detailNow = detail > 0.001
    local changed = detailNow ~= detailShown
    detailShown = detailNow
    for _, city in ipairs(cities) do
        -- (by the zoom where it fills the view)
        local alpha = Smooth(zoom / city.fill, CITY_IN)
        if city.alpha ~= alpha then
            city.alpha = alpha
            Fade(city.frame, alpha)
            local zone = zones[city.mapID]
            if zone.visible ~= (alpha > GONE) then
                zone.visible = alpha > GONE
                if cullBox and not changed then
                    ShowArt(zone)
                end
            end
        end
    end
    if changed then
        ShowZones()
    end
end

-- Draws only the art near the view: (u0, v0) to (u1, v1) on the world.
local function Cull(u0, v0, u1, v1)
    local width, height = u1 - u0, v1 - v0
    local box = cullBox
    if
        box
        and width * ZOOM_IN > box.width
        and u0 - width * KEEP > box[1]
        and u1 + width * KEEP < box[3]
        and v0 - height * KEEP > box[2]
        and v1 + height * KEEP < box[4]
    then
        return
    end
    local mu, mv = width * MARGIN, height * MARGIN
    cullBox = { u0 - mu, v0 - mv, u1 + mu, v1 + mv, width = width }
    for mapID, zone in pairs(zones) do
        local left, right, top, bottom = unpack(reaches[mapID])
        local near = right > cullBox[1] and left < cullBox[3] and bottom > cullBox[2] and top < cullBox[4]
        -- (a zone in view: its tiles near the new box)
        if near or zone.near ~= near then
            zone.near = near
            ShowArt(zone)
        end
        local whole = wholes[mapID]
        if whole and (near or whole.near ~= near) then
            whole.near = near
            ShowArt(whole)
        end
    end
end

-- The view on the world: its middle (u, v), half its width and height. The map drawn whole
-- follows it, and only the art near it is drawn.
function Art:SetView(u, v, halfU, halfV)
    if not root then
        return
    end
    view = { u = u, v = v, u0 = u - halfU, v0 = v - halfV, u1 = u + halfU, v1 = v + halfV }
    middle = Geometry:ChainAt(u, v)
    PickWhole()
    Cull(view.u0, view.v0, view.u1, view.v1)
end

-- The zone (or city) the view is handing Blizzard's map back to, drawn whole as the view
-- glides to it; nil once handed back or called off.
function Art:SetHandOff(mapID)
    if handOffMapID ~= mapID then
        handOffMapID = mapID
        PickWhole()
    end
end

-- Pieces the player has just explored: no longer hidden with the unexplored ones.
function Art:RefreshExplored()
    for mapID, list in pairs(pieces) do
        local changed = false
        for _, info in ipairs(C_MapExplorationInfo.GetExploredMapTextures(mapID) or {}) do
            local piece = list[PieceKey(info.textureWidth, info.textureHeight, info.offsetX, info.offsetY)]
            if piece and piece.unexplored then
                piece.unexplored = false
                changed = true
            end
        end
        if changed and zones[mapID] and cullBox then
            ShowZone(mapID)
        end
    end
end

function Art:SetUnexploredShown(shownNow)
    unexploredShown = shownNow
    ShowZones()
end

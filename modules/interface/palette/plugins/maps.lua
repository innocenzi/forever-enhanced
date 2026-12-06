-- The World map plugin ("*" by default): every map the world map shows
-- (Azeroth, its continents, their zones and cities), each with the map it is
-- on (its continent) as its grey line. After its prefix alone, all of them by
-- name; in every search, those matching.
--
-- A map is found by its name in the client's language, and just below by its
-- English name (data.lua, generated: the client names maps in its own language
-- only). Found by its English name alone, that name is its grey line instead,
-- saying why it's listed.
--
-- Enter opens the world map on it: C_Map.OpenWorldMap from the key press (or
-- the click), which leaves Blizzard's map untainted (AGENTS.md, World map).
-- The palette never opens in combat, where the game refuses it.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Maps = {}
Palette.Maps = Maps

-- Azeroth: the world map's root.
local WORLD = 947
local ICON = "Interface\\Icons\\INV_Misc_Map_01"

-- The maps the world map shows, by name: { mapID, name, folded, parent (its
-- name), english (as written, when it isn't the client's), foldedEnglish }.
-- Built once: they don't change in a session.
local maps

-- The world, a continent, a zone or a city (a zone too): not a map inside a
-- zone, nor a dungeon's.
local function IsListed(info)
    local mapType = info.mapType
    return info.name ~= ""
        and (mapType == Enum.UIMapType.World or mapType == Enum.UIMapType.Continent or mapType == Enum.UIMapType.Zone)
end

local function GetMaps()
    if maps then
        return maps
    end
    maps = {}
    local infos = C_Map.GetMapChildrenInfo(WORLD, nil, true)
    table.insert(infos, C_Map.GetMapInfo(WORLD))
    for _, info in ipairs(infos) do
        if IsListed(info) then
            local parent = info.parentMapID and info.parentMapID ~= 0 and C_Map.GetMapInfo(info.parentMapID)
            local folded = ns:FoldSearchText(info.name)
            local english = Palette.MapNames[info.mapID]
            local foldedEnglish = english and ns:FoldSearchText(english)
            if foldedEnglish == folded then
                english, foldedEnglish = nil, nil
            end
            table.insert(maps, {
                mapID = info.mapID,
                name = info.name,
                folded = folded,
                parent = parent and parent.name or nil,
                english = english,
                foldedEnglish = foldedEnglish,
            })
        end
    end
    table.sort(maps, function(a, b)
        if a.folded ~= b.folded then
            return a.folded < b.folded
        end
        return a.mapID < b.mapID
    end)
    return maps
end

local function Result(map, subtitle, score)
    local mapID = map.mapID
    return {
        id = mapID,
        title = map.name,
        subtitle = subtitle,
        icon = ICON,
        score = score,
        actions = {
            {
                id = "open",
                title = ns.L["interface.palette.actions.map"],
                run = function()
                    C_Map.OpenWorldMap(mapID)
                end,
            },
        },
    }
end

-- The maps matching folded `query` (every one for ""), by name.
function Maps:Search(query)
    local found = {}
    local prepared = query ~= "" and ns:PrepareSearch(query)
    for _, map in ipairs(GetMaps()) do
        local score, subtitle = 0, map.parent
        if prepared then
            score = ns:ScoreSearchWithAliases(prepared, map.folded, map.foldedEnglish, true)
            -- Found by its English name alone: that name says why.
            if score > 0 and map.english and ns:ScoreSearch(prepared, map.folded, true) == 0 then
                subtitle = map.english
            end
        end
        if not prepared or score > 0 then
            table.insert(found, Result(map, subtitle, score))
        end
    end
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "maps",
    order = 35,
    prefix = "*",
    Search = function(query)
        return Maps:Search(query)
    end,
})

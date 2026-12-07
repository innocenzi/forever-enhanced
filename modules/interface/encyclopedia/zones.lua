-- Zones, for the tabs listing what a zone holds (Quests, Pets): the zone the player is
-- in, a map's name, and the zones of a scope dropdown's menu.
--
-- The current zone is the player's map walked up to its zone (a dungeon's or a starting
-- area's map to the zone around it); the last one known while the client names none (a
-- loading screen, an instance without a map).
--
-- A scope menu (Blizzard's WowStyle1DropdownTemplate's) lists its scopes as radios, each
-- with how many entries it lists in parentheses, greyed with none so the menu keeps its
-- shape as filters change; its zones, in a submenu per continent (after them, zones on
-- no continent, under the map above them, else Other). Strings shared by the tabs:
-- interface.encyclopedia.scope.zone (Current zone) and .everywhere.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Zones = {}
Encyclopedia.Zones = Zones

local lastZone
-- [mapID] = its continent's map ID, or false for none.
local continents = {}

-- The current zone: the player's map walked up to a zone, else the last one.
function Zones:GetCurrentZone()
    local mapID = C_Map.GetBestMapForUnit("player")
    local info = mapID and C_Map.GetMapInfo(mapID)
    while info and info.mapType > Enum.UIMapType.Zone and info.parentMapID and info.parentMapID > 0 do
        info = C_Map.GetMapInfo(info.parentMapID)
    end
    if info and info.mapType == Enum.UIMapType.Zone then
        lastZone = info.mapID
    end
    return lastZone
end

-- The name of a map, in the client's language.
function Zones:GetMapName(mapID)
    local info = C_Map.GetMapInfo(mapID)
    return info and info.name or tostring(mapID)
end

-- "Elwynn Forest (16)"; the name alone without a count.
function Zones:WithCount(name, count)
    if count then
        return name .. " " .. PARENS_TEMPLATE:format(count)
    end
    return name
end

-- A radio of a scope menu: the scope `kind` (and `id`), with its count, greyed with
-- none unless `always`. context = { state = { scope, id }, Select(kind, id) }.
function Zones:AddScope(description, context, kind, id, name, count, always)
    local radio = description:CreateRadio(self:WithCount(name, count), function()
        local state = context.state
        return state.scope == kind and (id == nil or state.id == id)
    end, function()
        context.Select(kind, id)
    end)
    if count == 0 and not always then
        radio:SetEnabled(false)
    end
end

-- The continent the map is on (its map ID), or nil.
local function GetContinent(mapID)
    local continent = continents[mapID]
    if continent == nil then
        local info = C_Map.GetMapInfo(mapID)
        while info and info.mapType > Enum.UIMapType.Continent and info.parentMapID and info.parentMapID > 0 do
            info = C_Map.GetMapInfo(info.parentMapID)
        end
        continent = info and info.mapType == Enum.UIMapType.Continent and info.mapID or false
        continents[mapID] = continent
    end
    return continent or nil
end

-- The submenu a zone is listed in (its id, name and rank among the submenus): its
-- continent's, else, for a map on no continent (one of Forever's own, an orphan), its
-- top-most ancestor's (after the continents), else Other (last).
local function MenuGroup(mapID)
    local continent = GetContinent(mapID)
    if continent then
        return continent, Zones:GetMapName(continent), 1
    end
    local info = C_Map.GetMapInfo(mapID)
    local top
    while info and info.parentMapID and info.parentMapID > 0 do
        info = C_Map.GetMapInfo(info.parentMapID)
        top = info or top
    end
    if top then
        return top.mapID, top.name, 2
    end
    return "other", OTHER, 3
end

local function ByRank(a, b)
    if a.rank ~= b.rank then
        return a.rank < b.rank
    end
    return a.name < b.name
end

local function ByName(a, b)
    if a.name ~= b.name then
        return a.name < b.name
    end
    return a.id < b.id
end

-- A submenu per continent, listing those of `zones` ({ [mapID] = anything }) it holds
-- by name, each the scope "map" of its map; `counts` ({ [mapID] = count }), or nil for
-- none shown.
function Zones:AddContinents(rootDescription, context, zones, counts)
    local byContinent, list = {}, {}
    for mapID in pairs(zones) do
        local group, name, rank = MenuGroup(mapID)
        local listed = byContinent[group]
        if not listed then
            listed = {}
            byContinent[group] = listed
            list[#list + 1] = { id = group, name = name, rank = rank }
        end
        listed[#listed + 1] = { id = mapID, name = self:GetMapName(mapID) }
    end
    table.sort(list, ByRank)
    for _, continent in ipairs(list) do
        local submenu = rootDescription:CreateButton(continent.name)
        local listed = byContinent[continent.id]
        table.sort(listed, ByName)
        for _, zone in ipairs(listed) do
            self:AddScope(submenu, context, "map", zone.id, zone.name, counts and (counts[zone.id] or 0))
        end
    end
end

-- The fake client's maps and positions: the map tree, instances, C_Map, super tracking.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The player has a position (world.position) and the map pin (world.waypoint).

local world, client = ...
local RunSecurely = client.RunSecurely

C_SuperTrack = {
    GetSuperTrackedQuestID = function()
        return world.superTracked
    end,
    -- Blizzard's super tracking (Blizzard_QuestSuperTracking.lua) passes the event on to its EventRegistry callbacks.
    SetSuperTrackedQuestID = function(questID)
        world.superTracked = questID
        world:Fire("SUPER_TRACKING_CHANGED")
        EventRegistry:TriggerEvent("Supertracking.OnChanged")
    end,
    -- (the client fires SUPER_TRACKING_CHANGED on a change)
    SetSuperTrackedUserWaypoint = function(superTracked)
        local changed = (world.superTrackingWaypoint == true) ~= superTracked
        world.superTrackingWaypoint = superTracked
        if changed then
            world:Fire("SUPER_TRACKING_CHANGED")
        end
    end,
    IsSuperTrackingUserWaypoint = function()
        return world.superTrackingWaypoint == true
    end,
}

-- Maps are MAP_SIZE yards squares whose top left corner is the world origin of
-- their continent: map 1 is on continent 0, map 2 on continent 1.
local MAP_SIZE = 1000
local MAP_CONTINENTS = { [1] = 0, [2] = 1 }

-- The map tree under Azeroth (947): a zone on each continent, a dungeon, which
-- can't hold a pin, and Northshire, a starting area inside Elwynn Forest with its
-- own map. The player is on map 1 or 2 by continent, on 4 inside NORTHSHIRE (yards
-- on continent 0) and on 3 in an instance. Westfall (5) and Stormwind City (6, a
-- city: a zone that's its continent's child) are only on the world map.
-- `rect`: where Azeroth's map places each map ({ left, right, top, bottom },
-- normalized: C_Map.GetMapRectOnMap); every map's art is MAP_ART, so a map's rect
-- has the art's shape (700 / 1000 as tall as wide, in Azeroth's own art).
local MAPS = {
    [1] = {
        name = "Elwynn Forest",
        mapType = Enum.UIMapType.Zone,
        parentMapID = 10,
        rect = { 0.70, 0.80, 0.55, 0.65 },
    },
    [2] = { name = "Durotar", mapType = Enum.UIMapType.Zone, parentMapID = 11, rect = { 0.30, 0.40, 0.40, 0.50 } },
    [3] = { name = "The Deadmines", mapType = Enum.UIMapType.Dungeon, parentMapID = 1 },
    [4] = { name = "Northshire", mapType = Enum.UIMapType.Micro, parentMapID = 1, rect = { 0.78, 0.80, 0.55, 0.57 } },
    [5] = { name = "Westfall", mapType = Enum.UIMapType.Zone, parentMapID = 10, rect = { 0.60, 0.70, 0.55, 0.65 } },
    [6] = {
        name = "Stormwind City",
        mapType = Enum.UIMapType.Zone,
        parentMapID = 10,
        rect = { 0.74, 0.76, 0.57, 0.59 },
    },
    [947] = { name = "Azeroth", mapType = Enum.UIMapType.World, parentMapID = 0, rect = { 0, 1, 0, 1 } },
    [10] = {
        name = "Eastern Kingdoms",
        mapType = Enum.UIMapType.Continent,
        parentMapID = 947,
        rect = { 0.55, 0.95, 0.3, 0.7 },
    },
    [11] = { name = "Kalimdor", mapType = Enum.UIMapType.Continent, parentMapID = 947, rect = { 0.05, 0.45, 0.3, 0.7 } },
}
local MAP_ART = { width = 1000, height = 700, tile = 256 }

local NORTHSHIRE = { left = 800, top = 0, size = 200 }

local function InNorthshire(position)
    return not position.instanceID
        and position.continentID == 0
        and position.x >= NORTHSHIRE.left
        and position.x < NORTHSHIRE.left + NORTHSHIRE.size
        and position.y >= NORTHSHIRE.top
        and position.y < NORTHSHIRE.top + NORTHSHIRE.size
end

-- The client names maps in its own language: world.mapNames[mapID] is a map's name
-- there, when it isn't MAPS' English one (a French client's "Marche de l'Ouest").
world.mapNames = {}

local function GetMapInfo(uiMapID)
    local map = MAPS[uiMapID]
    if map then
        return {
            mapID = uiMapID,
            name = world.mapNames[uiMapID] or map.name,
            mapType = map.mapType,
            parentMapID = map.parentMapID,
        }
    end
end

local function IsDescendant(uiMapID, ancestorID)
    local parentID = MAPS[uiMapID].parentMapID
    while parentID ~= 0 do
        if parentID == ancestorID then
            return true
        end
        parentID = MAPS[parentID].parentMapID
    end
    return false
end

local INSTANCES_WITHOUT_MAP = { [34] = true }

-- Every instance is a 5-player dungeon on map 3. Outside one, the client
-- names the continent.
function IsInInstance()
    if world.position.instanceID then
        return true, "party"
    end
    return false, "none"
end

function GetInstanceInfo()
    local position = world.position
    if position.instanceID then
        return MAPS[3].name, "party", 1, "Normal", 5, 0, false, position.instanceID
    end
    local continent = position.continentID == 1 and MAPS[11] or MAPS[10]
    return continent.name, "none", 0, "", 0, 0, false, position.continentID
end

-- Where `unit` is: world.position for the player, a party member's own `position`
-- (same shape) for "partyN"; nil for a member without one.
local function UnitPositionOf(unit)
    if unit == nil or unit == "player" then
        return world.position
    end
    local index = unit:match("^party(%d)$")
    local member = index and world.partyMembers[tonumber(index)]
    return member and member.position
end

C_Map = {
    -- Nothing in an instance without a map (the Stockade, 34, on build 70888);
    -- the continent for a moment after a loading screen (world.onContinentMap).
    GetBestMapForUnit = function(unit)
        local position = UnitPositionOf(unit)
        if not position then
            return nil
        end
        if position.instanceID then
            if INSTANCES_WITHOUT_MAP[position.instanceID] then
                return nil
            end
            return 3
        end
        if world.onContinentMap then
            return position.continentID == 1 and 11 or 10
        end
        if InNorthshire(position) then
            return 4
        end
        return position.continentID == 1 and 2 or 1
    end,
    GetMapInfo = GetMapInfo,
    -- Forever's client has no art for dungeon maps: the world map shows the zone around
    -- the entrance in there (MapUtil.GetDisplayableMapForPlayer).
    MapHasArt = function(uiMapID)
        return MAPS[uiMapID] ~= nil and MAPS[uiMapID].mapType ~= Enum.UIMapType.Dungeon
    end,
    GetFallbackWorldMapID = function()
        return 947
    end,
    -- Sorted by map ID; direct children only unless allDescendants.
    GetMapChildrenInfo = function(uiMapID, mapType, allDescendants)
        local children = {}
        for childID, map in pairs(MAPS) do
            local related = map.parentMapID == uiMapID or (allDescendants and IsDescendant(childID, uiMapID))
            if related and (mapType == nil or map.mapType == mapType) then
                table.insert(children, GetMapInfo(childID))
            end
        end
        table.sort(children, function(a, b)
            return a.mapID < b.mapID
        end)
        return children
    end,
    CanSetUserWaypointOnMap = function(uiMapID)
        return MAPS[uiMapID] ~= nil and MAPS[uiMapID].mapType ~= Enum.UIMapType.Dungeon
    end,
    -- Nil off the player's continent and in an instance, like the client.
    GetPlayerMapPosition = function(uiMapID, unit)
        local position = UnitPositionOf(unit)
        if not position then
            return nil
        end
        if not position.instanceID and MAP_CONTINENTS[uiMapID] == position.continentID then
            return { x = position.x / MAP_SIZE, y = position.y / MAP_SIZE }
        end
        if uiMapID == 4 and InNorthshire(position) then
            return {
                x = (position.x - NORTHSHIRE.left) / NORTHSHIRE.size,
                y = (position.y - NORTHSHIRE.top) / NORTHSHIRE.size,
            }
        end
    end,
    SetUserWaypoint = function(point)
        world.waypoint = point
        world:Fire("USER_WAYPOINT_UPDATED")
        return true
    end,
    -- (super tracking left as it is: Blizzard's callers clear it themselves)
    ClearUserWaypoint = function()
        world.waypoint = nil
        world:Fire("USER_WAYPOINT_UPDATED")
    end,
    HasUserWaypoint = function()
        return world.waypoint ~= nil
    end,
    GetUserWaypoint = function()
        return world.waypoint
    end,
    GetUserWaypointHyperlink = function()
        local waypoint = world.waypoint
        return ("|cffffff00|Hworldmap:%d:%d:%d|h[Map Pin Location]|h|r"):format(
            waypoint.uiMapID,
            waypoint.position.x * 10000,
            waypoint.position.y * 10000
        )
    end,
    GetWorldPosFromMapPos = function(uiMapID, position)
        local continentID = MAP_CONTINENTS[uiMapID]
        if continentID then
            return continentID, { x = position.x * MAP_SIZE, y = position.y * MAP_SIZE }
        end
    end,
}

UiMapPoint = {
    CreateFromCoordinates = function(uiMapID, x, y)
        return { uiMapID = uiMapID, position = { x = x, y = y } }
    end,
}

MAP_PIN_INVALID_MAP = "Map pins can't be placed on this map."

-- World coordinates in yards, in the order of the matching world position
-- fields (x, y); nothing in an instance, like the client.
function UnitPosition(unit)
    assert(unit == "player", "only the player is modelled")
    local position = world.position
    if not position.instanceID then
        return position.x, position.y, 0, position.continentID
    end
end

function UnitOnTaxi()
    return world.onTaxi
end

-- The map position of a world position (yards on a continent), like the
-- client: outside 0..1 when it's off the map, nil when the map is elsewhere.
C_Map.GetMapPosFromWorldPos = function(continentID, worldPosition, uiMapID)
    if MAP_CONTINENTS[uiMapID] == continentID then
        return uiMapID, { x = worldPosition.x / MAP_SIZE, y = worldPosition.y / MAP_SIZE }
    end
    if uiMapID == 4 and continentID == 0 then
        return uiMapID,
            {
                x = (worldPosition.x - NORTHSHIRE.left) / NORTHSHIRE.size,
                y = (worldPosition.y - NORTHSHIRE.top) / NORTHSHIRE.size,
            }
    end
end

-- Map art and places on Azeroth's map: MAPS' rect, every map's art MAP_ART in tiles.

-- The map's rect on topMapID's (left, right, top, bottom); an error for a map that has no place there.
C_Map.GetMapRectOnMap = function(uiMapID, topMapID)
    local rect = MAPS[uiMapID] and MAPS[uiMapID].rect
    local top = MAPS[topMapID] and MAPS[topMapID].rect
    if not rect or not top then
        error(("map %s isn't on map %s"):format(tostring(uiMapID), tostring(topMapID)))
    end
    local width, height = top[2] - top[1], top[4] - top[3]
    return (rect[1] - top[1]) / width,
        (rect[2] - top[1]) / width,
        (rect[3] - top[3]) / height,
        (rect[4] - top[3]) / height
end

-- The child map of uiMapID at (x, y) on it (the smallest), or uiMapID itself.
C_Map.GetMapInfoAtPosition = function(uiMapID, x, y)
    local top = MAPS[uiMapID].rect
    if not top then
        return GetMapInfo(uiMapID) -- (a dungeon: no child maps)
    end
    local u, v = top[1] + x * (top[2] - top[1]), top[3] + y * (top[4] - top[3])
    local best, bestArea
    for childID, map in pairs(MAPS) do
        local rect = map.rect
        if map.parentMapID == uiMapID and rect and u >= rect[1] and u <= rect[2] and v >= rect[3] and v <= rect[4] then
            local area = (rect[2] - rect[1]) * (rect[4] - rect[3])
            if not bestArea or area < bestArea then
                best, bestArea = childID, area
            end
        end
    end
    return GetMapInfo(best or uiMapID)
end

-- One art layer per map; world.mapMaxScale[uiMapID] sets how far in its view zooms
-- (1, the default: one zoom level, the map fitting the view).
world.mapMaxScale = {}

C_Map.GetMapArtLayers = function(uiMapID)
    if MAPS[uiMapID] then
        return {
            {
                layerWidth = MAP_ART.width,
                layerHeight = MAP_ART.height,
                tileWidth = MAP_ART.tile,
                tileHeight = MAP_ART.tile,
                minScale = 1,
                maxScale = world.mapMaxScale[uiMapID] or 1,
                additionalZoomSteps = 0,
            },
        }
    end
end

-- Measured in game: from addon code, out of combat, it opens the map like the player
-- would, without taint (Blizzard's code runs it: ShowUIPanel if the map is closed,
-- then SetMapID, which shows the map's widest view). In combat the game refuses it
-- (ADDON_ACTION_BLOCKED) and the map doesn't change. world.openWorldMapCalls lists
-- the calls: { mapID, hardware } (whether from a click or a key press).
world.openWorldMapCalls = {}

C_Map.OpenWorldMap = function(uiMapID)
    if world.inCombat then
        table.insert(world.forbidden, "OpenWorldMap")
        return
    end
    table.insert(world.openWorldMapCalls, { mapID = uiMapID, hardware = world.hardware > 0 })
    RunSecurely(function()
        if not WorldMapFrame:IsShown() then
            ShowUIPanel(WorldMapFrame)
        end
        if uiMapID then
            WorldMapFrame:SetMapID(uiMapID)
        end
    end)
end

-- The art's tiles, row-major: file IDs uiMapID * 100 + 1, + 2, ...
C_Map.GetMapArtLayerTextures = function(uiMapID)
    local files = {}
    local count = math.ceil(MAP_ART.width / MAP_ART.tile) * math.ceil(MAP_ART.height / MAP_ART.tile)
    for i = 1, count do
        files[i] = uiMapID * 100 + i
    end
    return files
end

-- Each map's art: uiMapID * 10.
C_Map.GetMapArtID = function(uiMapID)
    return uiMapID * 10
end

-- world.areaNames[areaID]: an area's name (AreaTable), in the client's language.
world.areaNames = {}
C_Map.GetAreaInfo = function(areaID)
    return world.areaNames[areaID]
end

-- world.exploredMapTextures[uiMapID]: the explored-area pieces the client lists for the
-- map, { fileDataIDs, offsetX, offsetY, textureWidth, textureHeight, isShownByMouseOver }.
world.exploredMapTextures = {}
-- world.exploredAreas[uiMapID]: the areas the player has explored on the map, where they
-- lie on it, { areaID, left, right, top, bottom } (normalized, like MAPS' rects).
world.exploredAreas = {}
C_MapExplorationInfo = {
    GetExploredMapTextures = function(uiMapID)
        return world.exploredMapTextures[uiMapID] or {}
    end,
    -- The explored areas at a point of the map, nil when none (Blizzard's code checks for nil).
    GetExploredAreaIDsAtPosition = function(uiMapID, position)
        local x, y = position:GetXY()
        local areaIDs = {}
        for _, area in ipairs(world.exploredAreas[uiMapID] or {}) do
            local areaID, left, right, top, bottom = table.unpack(area)
            if x >= left and x <= right and y >= top and y <= bottom then
                table.insert(areaIDs, areaID)
            end
        end
        return #areaIDs > 0 and areaIDs or nil
    end,
}

-- The world map's own: its quest objectives filter (questPOI), its map pin rule, its
-- cursor (world.mapCursor), the corpse (world.corpse: mapID -> { x, y }), a map's level
-- range (world.mapLevels: mapID -> { low, high }), and the quest the quest log's hovered
-- entry lights up (world.logHighlight).
world.cvars.questpoi = "1"
world.corpse = {}
world.mapLevels = {}

function GetCVarBool(name)
    return C_CVar.GetCVar(name) == "1"
end

Enum.GameRule = { WorldMapTrackingPinDisabled = 1 }
C_GameRules = {
    IsGameRuleActive = function()
        return false
    end,
}

function SetCursor(cursor)
    world.mapCursor = cursor
end

function ResetCursor()
    world.mapCursor = nil
end

C_DeathInfo = {
    GetCorpseMapPosition = function(mapID)
        local corpse = world.corpse[mapID]
        return corpse and CreateVector2D(corpse.x, corpse.y)
    end,
}

C_Map.GetMapLevels = function(mapID)
    local levels = world.mapLevels[mapID]
    if levels then
        return levels[1], levels[2], 0, 0
    end
    return 0, 0, 0, 0
end

MapUtil = {
    -- Blizzard's (MapUtil.lua): the first explored area at the point with a name, else nil.
    FindBestAreaNameAtMouse = function(mapID, normalizedCursorX, normalizedCursorY)
        local exploredAreaIDs = C_MapExplorationInfo.GetExploredAreaIDsAtPosition(
            mapID,
            CreateVector2D(normalizedCursorX, normalizedCursorY)
        )
        if exploredAreaIDs then
            for _, areaID in ipairs(exploredAreaIDs) do
                local name = C_Map.GetAreaInfo(areaID)
                if name then
                    return name
                end
            end
        end
        return nil
    end,
    -- The map the world map opens on (Blizzard's MapUtil): the player's best map, else
    -- the nearest of its parents with art, else the fallback world map.
    GetDisplayableMapForPlayer = function()
        local mapID = C_Map.GetBestMapForUnit("player")
        while mapID and mapID ~= 0 do
            if C_Map.MapHasArt(mapID) then
                return mapID
            end
            local info = C_Map.GetMapInfo(mapID)
            mapID = info and info.parentMapID or 0
        end
        return C_Map.GetFallbackWorldMapID()
    end,
}

-- The zone name above the minimap; hovering it fills GameTooltip through
-- Minimap_SetTooltip, like Blizzard_Minimap.
MinimapCluster = { ZoneTextButton = CreateFrame("Button") }

function Minimap_SetTooltip()
    if GameTooltip:IsOwned(MinimapCluster.ZoneTextButton) then
        GameTooltip:SetText(GetRealZoneText())
        GameTooltip:Show()
    end
end

-- The lines of the zone name's tooltip.
function world:HoverZoneText()
    self.tooltipOwner = MinimapCluster.ZoneTextButton
    Minimap_SetTooltip()
    self.tooltipOwner = nil
    return self.tooltipLines
end

client.MAP_SIZE = MAP_SIZE
client.MAPS = MAPS

-- Where an entry is: the details pane's Places section, and our own pins on
-- the world map.
--
-- The section lists each map the entry's spawns are on, how many there, the
-- one the player is on first and marked nearest; inside a dungeon, the row
-- names the dungeon, and where its entrance is (the map its spawns are on).
-- A map's row opens the world map on it with a pin on every spawn of the
-- entry. A dungeon's own page has an Entrance section instead: each way in,
-- the zone it is in and where on its map, a row opening that map with the
-- entrances pinned. An item's Fished in section lists the zones it is fished
-- in, by chance, each row opening its map.
-- The pins are our own (a data provider on WorldMapFrame, as map.friends'):
-- they follow the map shown, on any map holding a spawn, and go once the
-- map closes or on a pin's Right Click; a pin's Left Click opens the entry
-- in the encyclopedia, in the tab it was pinned from. Its Ctrl Click, the
-- game's own to place a map pin, puts the map pin on it, tracked
-- (ns:PlaceMapPin, core/tracker.lua): the game's arrow to it, which
-- stays once the map closes. Pinning a quest's giver (Show on map,
-- actions/showonmap.lua), the pins bear the quest's mark, name it first and
-- open it. A quest's mark is drawn as the game's quest markers on its map:
-- in their disc. The map opens from our click, out of combat only (the game
-- refuses it in combat).
--
-- Spawns on the world (AddWorldPoint, GetWorldPoints, GetNearestPoint,
-- GetNearestSpawn, on core/world.lua's coordinates) measure distances to the
-- player: Show on map's, the Quests tab's and Target by name's NPCs'.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

local Places = {}
Encyclopedia.Places = Places

local PIN_TEMPLATE = "ForeverEnhancedEncyclopediaPinTemplate"
local ROW_HEIGHT = 20
-- Spawns closer than this on the shown map (a share of its width: about a
-- pin's on a zone's map) are one pin.
local CLUSTER_DISTANCE = 0.03

-- The record whose spawns are pinned, until the map closes, and the quest
-- it gives, when pinned for it; the window's tab they were pinned from.
local pinned, pinnedQuest, pinnedTab
-- Our data provider on the world map (Pins, below).
local provider

-- Maps ------------------------------------------------------------------------------

-- The player's map and position on it (0 to 100), if any.
local function PlayerMapPosition()
    local mapID = C_Map.GetBestMapForUnit("player")
    local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
    if position then
        return mapID, position.x * 100, position.y * 100
    end
    return mapID
end

-- The maps the spawns are on: { { mapID, name, dungeon, count, nearest } },
-- the player's first (nearest: the distance to its closest spawn), then by
-- count. dungeon: the dungeon the spawns are in, its entrance on the map (a
-- group's spawns each carry their own, Sources:GetGroup): a map holding the
-- entrances of two dungeons is two rows.
function Places:GetMaps(record)
    local byMap, maps = {}, {}
    local playerMap, playerX, playerY = PlayerMapPosition()
    for _, spawn in ipairs(record.spawns or {}) do
        local dungeon = spawn.dungeon or record.dungeon
        local key = spawn.mapID .. "/" .. (dungeon or "")
        local map = byMap[key]
        if not map then
            local info = C_Map.GetMapInfo(spawn.mapID)
            local name = info and info.name or tostring(spawn.mapID)
            map = { mapID = spawn.mapID, name = name, dungeon = dungeon, count = 0 }
            byMap[key] = map
            table.insert(maps, map)
        end
        map.count = map.count + #spawn.points
        if spawn.mapID == playerMap then
            for _, point in ipairs(spawn.points) do
                local distance = playerX and (point[1] - playerX) ^ 2 + (point[2] - playerY) ^ 2 or 0
                if not map.nearest or distance < map.nearest then
                    map.nearest = distance
                end
            end
        end
    end
    table.sort(maps, function(a, b)
        if (a.nearest ~= nil) ~= (b.nearest ~= nil) then
            return a.nearest ~= nil
        end
        if a.count ~= b.count then
            return a.count > b.count
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return (a.dungeon or 0) < (b.dungeon or 0)
    end)
    return maps
end

-- Opens the world map on `mapID`, every spawn of the entry pinned. `quest`
-- (a quest record, optional): the entry is its giver, the pins drawn as the
-- quest's and opening it. Returns whether the map opened (in combat, the
-- game's error instead).
function Places:ShowOnMap(record, mapID, quest)
    if InCombatLockdown() then
        ns:Error(ERR_NOT_IN_COMBAT)
        return false
    end
    pinned, pinnedQuest = record, quest
    -- From the details pane or an action under it: the tab shown.
    pinnedTab = Encyclopedia.Window:GetSelectedTab()
    C_Map.OpenWorldMap(mapID)
    provider:RefreshAllData()
    return true
end

-- The world ------------------------------------------------------------------------

-- Adds a spawn at `x`, `y` (percent) on the map to world points: four numbers
-- a spawn, { continentID, x, y, mapID, ... } (ns:MapPointToWorld's, and the
-- map it is on), as GetNearestPoint reads them; nothing for a map on no
-- continent.
function Places:AddWorldPoint(points, mapID, x, y)
    local continentID, worldX, worldY = ns:MapPointToWorld(mapID, x, y)
    if continentID then
        points[#points + 1] = continentID
        points[#points + 1] = worldX
        points[#points + 1] = worldY
        points[#points + 1] = mapID
    end
end

-- An entry's spawns as world points (AddWorldPoint's); none inside a dungeon
-- (its spawns are its entrance's).
function Places:GetWorldPoints(record)
    local points = {}
    for _, spawn in ipairs(record.spawns or {}) do
        if not (spawn.dungeon or record.dungeon) then
            for _, point in ipairs(spawn.points) do
                self:AddWorldPoint(points, spawn.mapID, point[1], point[2])
            end
        end
    end
    return points
end

-- Of world points (AddWorldPoint's), the one nearest `position`
-- (ns:GetPlayerWorldPosition's) on its continent: its squared distance, and the map
-- it is on; nil for none there.
function Places:GetNearestPoint(points, position)
    if not position then
        return nil
    end
    local nearest, nearestMap
    for index = 1, #points, 4 do
        if points[index] == position.continentID then
            local dx, dy = points[index + 1] - position.x, points[index + 2] - position.y
            local distance = dx * dx + dy * dy
            if not nearest or distance < nearest then
                nearest, nearestMap = distance, points[index + 3]
            end
        end
    end
    return nearest, nearestMap
end

-- The squared distance from `position` (ns:GetPlayerWorldPosition's) to the
-- entry's nearest spawn on its continent, nil for none there (inside a
-- dungeon, none): GetNearestPoint's of GetWorldPoints, without building
-- them, for searches measuring many entries (Encyclopedia:GetNPCResults).
function Places:GetNearestSpawn(record, position)
    if not (position and record.spawns) or record.dungeon then
        return nil
    end
    local continentID, playerX, playerY = position.continentID, position.x, position.y
    local nearest
    for _, spawn in ipairs(record.spawns) do
        if not spawn.dungeon then
            for _, point in ipairs(spawn.points) do
                local spawnContinent, x, y = ns:MapPointToWorld(spawn.mapID, point[1], point[2])
                if spawnContinent == continentID then
                    local dx, dy = x - playerX, y - playerY
                    local distance = dx * dx + dy * dy
                    if not nearest or distance < nearest then
                        nearest = distance
                    end
                end
            end
        end
    end
    return nearest
end

-- The details pane's section ----------------------------------------------------------

-- A map's row: its name and how many spots, a link like the sections' rows;
-- its tooltip says the click shows them on the map.
local function OnRowEnter(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.mapName, 1, 1, 1)
    if row.mapID then
        GameTooltip_AddInstructionLine(GameTooltip, L["interface.encyclopedia.placeShow"])
    end
    GameTooltip:Show()
end

local function OnRowClick(row)
    if row.mapID then
        Places:ShowOnMap(Encyclopedia.Details:GetShown(), row.mapID)
    end
end

-- A row without an icon, its count on the right small and grey.
local function CreateRow(parent)
    local row = ns.EntryRows:CreateEntryRow(parent)
    row.Value:SetFontObject("GameFontHighlightSmall")
    row.Value:SetTextColor(ns.EntryRows.SUBTITLE_COLOR:GetRGB())
    row:SetScript("OnClick", OnRowClick)
    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- The rows drawn last, in order (for tests).
local drawnRows = {}

-- A row opening `mapID` (none: a place on no map), named `mapName` in its tooltip.
local function DrawRow(layout, mapID, mapName, name, value)
    local row = layout:Row("place", CreateRow, ROW_HEIGHT)
    row.mapID, row.mapName = mapID, mapName
    row.Name:SetText(name)
    row.Subtitle:SetText("")
    row.Value:SetText(value)
    row.Note:SetText("")
    ns.EntryRows:LayOutEntryRow(row)
    table.insert(drawnRows, row)
end

-- A dungeon's Entrance section: each way in (its spawns: source.lua), the zone it is in
-- and where on its map; a row opens that map, every entrance pinned.
local function DrawEntrances(layout, record)
    local entrances = {}
    for _, spawn in ipairs(record.spawns) do
        local info = C_Map.GetMapInfo(spawn.mapID)
        local name = info and info.name or tostring(spawn.mapID)
        for _, point in ipairs(spawn.points) do
            table.insert(entrances, { mapID = spawn.mapID, name = name, point = point })
        end
    end
    entrances = layout:Filter(entrances, function(entrance)
        return layout:Finds(entrance.name)
    end)
    if #entrances == 0 then
        return
    end
    layout:Section(L["interface.encyclopedia.entranceTitle"])
    for _, entrance in ipairs(entrances) do
        local name, point = entrance.name, entrance.point
        layout:Record(name)
        DrawRow(layout, entrance.mapID, name, name, L["interface.encyclopedia.coordinates"]:format(point[1], point[2]))
    end
end

-- The rows of a page searched (the details pane's search box) are those
-- naming what is typed: a map, the dungeon whose entrance is there, a zone
-- fished in (layout:Filter).
function Places:Draw(layout, record)
    wipe(drawnRows)
    if record.kind == "dungeon" then
        if record.spawns then
            DrawEntrances(layout, record)
        end
        return
    end
    -- Inside a dungeon, its spawns are its entrance's: the row names the
    -- dungeon, and where its entrance is.
    local maps = self:GetMaps(record)
    for _, map in ipairs(maps) do
        map.dungeonName = map.dungeon and Describe:GetPlaceName({ dungeon = map.dungeon }) or nil
    end
    maps = layout:Filter(maps, function(map)
        return layout:Finds(map.dungeonName, map.name)
    end)
    if #maps == 0 then
        return
    end
    layout:Section(L["interface.encyclopedia.placesTitle"], #maps)
    for _, map in ipairs(maps) do
        local dungeon = map.dungeonName
        local name = dungeon or map.name
        layout:Record(name)
        if map.nearest then
            name = name .. " " .. GREEN_FONT_COLOR:WrapTextInColorCode(L["interface.encyclopedia.nearest"])
        end
        local value = dungeon and L["interface.encyclopedia.entrance"]:format(map.name)
            or L["interface.encyclopedia.spawnCount"]:format(map.count)
        DrawRow(layout, map.mapID, map.name, name, value)
    end
end

-- The zones an item is fished in: its subzones (each with its own chance)
-- joined by the map they are on, { name, mapID, low, high }, most likely first.
local function FishingZones(record)
    local zones, byKey = {}, {}
    for _, place in ipairs(record.fishedIn) do
        local key = place.mapID and ("m" .. place.mapID) or ("a" .. place.area)
        local zone = byKey[key]
        if not zone then
            local info = place.mapID and C_Map.GetMapInfo(place.mapID)
            local name = info and info.name or C_Map.GetAreaInfo(place.area)
            zone = { name = name ~= "" and name or tostring(place.area), mapID = place.mapID }
            byKey[key] = zone
            table.insert(zones, zone)
        end
        zone.low = math.min(zone.low or place.chance, place.chance)
        zone.high = math.max(zone.high or place.chance, place.chance)
    end
    table.sort(zones, function(a, b)
        if a.high ~= b.high then
            return a.high > b.high
        end
        return a.name < b.name
    end)
    return zones
end

-- An item's Fished in section: each zone by name, the chance a catch there
-- is the item on the right (a range when its parts differ); a click opens its map.
function Places:DrawFishing(layout, record)
    if not record.fishedIn then
        return
    end
    local zones = layout:Filter(FishingZones(record), function(zone)
        return layout:Finds(zone.name)
    end)
    if #zones == 0 then
        return
    end
    layout:Section(L["interface.encyclopedia.fishedIn"], #zones)
    for _, zone in ipairs(zones) do
        layout:Record(zone.name)
        DrawRow(layout, zone.mapID, zone.name, zone.name, Describe:GetChanceRange(zone.low, zone.high))
    end
end

function Places:GetRows()
    return drawnRows
end

-- Pins --------------------------------------------------------------------------------

provider = CreateFromMixins(MapCanvasDataProviderMixin)

-- Normalized coordinates of a spawn's point on the shown map, or nil off it.
local function ToShownMap(mapID, x, y, shownMapID)
    if mapID == shownMapID then
        return x, y
    end
    local continentID, worldPosition = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x, y))
    if not continentID then
        return nil
    end
    local _, mapPosition = C_Map.GetMapPosFromWorldPos(continentID, worldPosition, shownMapID)
    if not mapPosition or mapPosition.x < 0 or mapPosition.x > 1 or mapPosition.y < 0 or mapPosition.y > 1 then
        return nil
    end
    return mapPosition.x, mapPosition.y
end

function provider:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(PIN_TEMPLATE)
end

function provider:RefreshAllData()
    if not self:GetMap() then
        return
    end
    self:RemoveAllData()
    if not pinned then
        return
    end
    local map = self:GetMap()
    local shownMapID = map:GetMapID()
    -- Spawns closer than a pin's width are one pin, counting them, at their middle.
    local clusters = {}
    for _, spawn in ipairs(pinned.spawns or {}) do
        for _, point in ipairs(spawn.points) do
            local x, y = ToShownMap(spawn.mapID, point[1] / 100, point[2] / 100, shownMapID)
            if x then
                -- (the spawn itself, on its own map: where a map pin goes)
                local spot = { mapID = spawn.mapID, x = point[1], y = point[2] }
                local joined
                for _, cluster in ipairs(clusters) do
                    local dx, dy = cluster.x - x, cluster.y - y
                    if not joined and dx * dx + dy * dy < CLUSTER_DISTANCE * CLUSTER_DISTANCE then
                        cluster.x = (cluster.x * cluster.count + x) / (cluster.count + 1)
                        cluster.y = (cluster.y * cluster.count + y) / (cluster.count + 1)
                        cluster.count = cluster.count + 1
                        table.insert(cluster.spots, spot)
                        joined = true
                    end
                end
                if not joined then
                    table.insert(clusters, { x = x, y = y, count = 1, mapID = spawn.mapID, spots = { spot } })
                end
            end
        end
    end
    for _, cluster in ipairs(clusters) do
        map:AcquirePin(
            PIN_TEMPLATE,
            pinned,
            cluster.mapID,
            cluster.x,
            cluster.y,
            cluster.count,
            pinnedQuest,
            cluster.spots
        )
    end
end

-- Of a marker's spawns ({ mapID, x, y }, percent on their own map), the one
-- a map pin goes on: the nearest the player, on the player's continent; else
-- the first. Never their middle, where a marker standing for several is
-- drawn: nothing stands there.
local function SpotToTrack(spots)
    local position = ns:GetPlayerWorldPosition()
    local nearest, nearestSpot
    for _, spot in ipairs(position and spots or {}) do
        local continentID, x, y = ns:MapPointToWorld(spot.mapID, spot.x, spot.y)
        if continentID == position.continentID then
            local dx, dy = x - position.x, y - position.y
            local distance = dx * dx + dy * dy
            if not nearest or distance < nearest then
                nearest, nearestSpot = distance, spot
            end
        end
    end
    return nearestSpot or spots[1]
end

-- Puts the map pin on a marker's spawn (a pin's Ctrl Click), tracked: the
-- player's own pin, if any, replaced, as by a Ctrl Click on the map. Never in
-- combat, where it has Blizzard's open map put its pin up from our code,
-- which the game blocks there (map.seamless' waypoint.lua); on a map taking
-- no pin, the game's error (ns:PlaceMapPin's).
function Places:TrackSpot(spots)
    if InCombatLockdown() then
        ns:Error(ERR_NOT_IN_COMBAT)
        return
    end
    local spot = SpotToTrack(spots)
    ns:PlaceMapPin(spot.mapID, spot.x / 100, spot.y / 100, true)
end

-- The map closed: the pins go with it.
function provider:OnHide()
    pinned, pinnedQuest = nil, nil
end

-- Removes every marker (a pin's Right Click).
function Places:ClearPins()
    pinned, pinnedQuest = nil, nil
    GameTooltip:Hide()
    provider:RefreshAllData()
end

function Places:Enable()
    WorldMapFrame:AddDataProvider(provider)
end

function Places:Disable()
    pinned, pinnedQuest = nil, nil
    WorldMapFrame:RemoveDataProvider(provider)
end

-- The record pinned, and the quest it was pinned for (for tests).
function Places:GetPinned()
    return pinned, pinnedQuest
end

-- A pin: the entry's icon (an NPC's round portrait), or the quest's mark
-- for a quest's giver, named in its tooltip with the map it is on. pins.xml
-- mixes it into the template.
local PinMixin = CreateFromMixins(MapCanvasPinMixin)
Places.PinMixin = PinMixin

-- The icon in the Adventure Guide's gold ring, as the game's boss pins.
local PIN_ICON_SIZE = 22
-- A quest's mark, in Blizzard's quest marker (its POI button,
-- Blizzard_POIButton), drawn by us: its disc and the glow lighting it up
-- under the cursor, each at its atlas's own size, as Blizzard's (the pin
-- scales as its quest pins do). In the disc, a quest of the log bears
-- Blizzard's own marks, made for it: in progress, or ready to turn in. The
-- game has no "!" made for the disc: the quest's own mark, as tall as those.
local MARKER = {
    disc = "UI-QuestPoi-QuestNumber",
    highlight = "UI-QuestPoi-InnerGlow",
    inProgress = "Quest-In-Progress-Icon-yellow",
    turnIn = "UI-QuestIcon-TurnIn-Normal",
}
local MARKER_MARK_SIZE = 16

function PinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_GROUP_MEMBER")
    self:SetScalingLimits(1, 1.0, 1.2)
    ns.EntryRows:CreateFramedIcon(self, PIN_ICON_SIZE)
    self.markSize = MARKER_MARK_SIZE
    self.Disc = self:CreateTexture(nil, "BORDER")
    self.Disc:SetPoint("CENTER")
    self.Disc:SetAtlas(MARKER.disc, true)
    self.Highlight = self:CreateTexture(nil, "OVERLAY")
    self.Highlight:SetPoint("CENTER")
    self.Highlight:SetAtlas(MARKER.highlight, true)
    self.Highlight:SetBlendMode("ADD")
    self.Highlight:Hide()
    self.Count = self:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    self.Count:SetPoint("BOTTOMRIGHT", 3, -3)
end

-- Right clicks stay on the pin (they remove the markers) rather than going
-- on to the map. The canvas sets the buttons a pin lets through as it puts
-- it up, which the game refuses in combat from our code (see map.friends);
-- a frame lets none through until told, so ours is never told.
function PinMixin:CheckMouseButtonPassthrough() end

-- `count`: the spawns this pin stands for (a number on it past one), `spots`
-- (Places:TrackSpot's); `quest`: the quest `record` gives, when pinned for it.
function PinMixin:OnAcquired(record, mapID, x, y, count, quest, spots)
    self.record = record
    self.quest = quest
    self.mapID = mapID
    self.count = count or 1
    self.spots = spots
    self:SetPosition(x, y)
    local status = quest and Encyclopedia.Available:GetQuestStatus(quest)
    if quest then
        Describe:DrawFramedIcon(self, "quest", quest, nil, status)
    else
        Describe:DrawFramedIcon(self, record.kind, record, true)
    end
    -- A quest's mark (its giver's, or an object giving quests): in the disc.
    self.Disc:SetShown(self.Mark:IsShown())
    self.Highlight:Hide()
    if status == "inLog" then
        self.Mark:SetAtlas(C_QuestLog.IsComplete(quest.id) and MARKER.turnIn or MARKER.inProgress, true)
        self.Mark:SetDesaturated(false)
    end
    self.Count:SetText(self.count > 1 and tostring(self.count) or "")
end

-- Left Click opens the entry (the quest, for its giver) in the encyclopedia,
-- in the tab the markers were placed from, Ctrl Click puts the map pin on it,
-- Right Click removes every marker.
function PinMixin:OnMouseUpAction(button, upInside)
    if upInside == false then
        return
    end
    if button == "RightButton" then
        Places:ClearPins()
    elseif button == "LeftButton" and IsControlKeyDown() then
        Places:TrackSpot(self.spots)
    elseif button == "LeftButton" and Encyclopedia:IsActive() then
        local record = self.quest or self.record
        Encyclopedia.Window:Open(record.kind, record.id, record.ids, false, pinnedTab)
    end
end

-- As the game's own map pins: the name, what it is in gold, a blank line,
-- then what clicks do in green. A quest's giver: the quest's name first,
-- then the giver's in gold.
function PinMixin:OnMouseEnter()
    local record, quest = self.record, self.quest
    self.Highlight:SetShown(self.Disc:IsShown())
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    if quest then
        GameTooltip:SetText(Describe:GetName(quest), Describe:GetColor(quest))
        GameTooltip:AddLine(Describe:GetName(record), r, g, b)
    else
        GameTooltip:SetText(Describe:GetName(record), Describe:GetColor(record))
    end
    if record.subName then
        GameTooltip:AddLine(("<%s>"):format(record.subName), r, g, b)
    end
    local service = record.kind == "object" and Describe:GetServiceName(record)
    if service then
        GameTooltip:AddLine(service, r, g, b)
    end
    local info = C_Map.GetMapInfo(self.mapID)
    if info then
        GameTooltip:AddLine(info.name, r, g, b)
    end
    if self.count > 1 then
        GameTooltip:AddLine(L["interface.encyclopedia.spawnCount"]:format(self.count), r, g, b)
    end
    GameTooltip:AddLine(" ")
    GameTooltip_AddInstructionLine(GameTooltip, L["interface.encyclopedia.pinOpen"])
    GameTooltip_AddInstructionLine(GameTooltip, L["interface.encyclopedia.pinTrack"])
    GameTooltip_AddInstructionLine(GameTooltip, L["interface.encyclopedia.pinRemove"])
    GameTooltip:Show()
end

function PinMixin:OnMouseLeave()
    self.Highlight:Hide()
    GameTooltip:Hide()
end

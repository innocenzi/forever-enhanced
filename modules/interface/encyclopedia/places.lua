-- Where an entry is: the details pane's Places section, and our own pins on
-- the world map.
--
-- The section lists each map the entry's spawns are on, how many there, the
-- one the player is on first and marked nearest; inside a dungeon, the row
-- names the dungeon, and where its entrance is (the map its spawns are on).
-- A map's row opens the world map on it with a pin on every spawn of the
-- entry. An item's Fished in section lists the zones it is fished in, by
-- chance, each row opening its map.
-- The pins are our own (a data provider on WorldMapFrame, as map.friends'):
-- they follow the map shown, on any map holding a spawn, and go once the
-- map closes or on a pin's Right Click; a pin's Left Click opens the entry
-- in the encyclopedia. The map opens from our click, out of combat only (the
-- game refuses it in combat).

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

-- The record whose spawns are pinned, until the map closes.
local pinned
-- Our data provider on the world map (Pins, below).
local provider

-- Maps ------------------------------------------------------------------------------

-- The player's map and position on it (0 to 100), if any.
local function PlayerPosition()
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
    local playerMap, playerX, playerY = PlayerPosition()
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

-- Opens the world map on `mapID`, every spawn of the entry pinned.
function Places:ShowOnMap(record, mapID)
    if InCombatLockdown() then
        ns:Error(ERR_NOT_IN_COMBAT)
        return
    end
    pinned = record
    C_Map.OpenWorldMap(mapID)
    provider:RefreshAllData()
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
    local row = Describe:CreateEntryRow(parent)
    row.Value:SetFontObject("GameFontHighlightSmall")
    row.Value:SetTextColor(Describe.SUBTITLE_COLOR:GetRGB())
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
    Describe:LayOutEntryRow(row)
    table.insert(drawnRows, row)
end

function Places:Draw(layout, record)
    wipe(drawnRows)
    local maps = self:GetMaps(record)
    if #maps == 0 then
        return
    end
    layout:Section(L["interface.encyclopedia.placesTitle"], #maps)
    for _, map in ipairs(maps) do
        -- Inside a dungeon, its spawns are its entrance's: the row names the
        -- dungeon, and where its entrance is.
        local dungeon = map.dungeon and Describe:GetPlaceName({ dungeon = map.dungeon })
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
    local zones = FishingZones(record)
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
                local joined
                for _, cluster in ipairs(clusters) do
                    local dx, dy = cluster.x - x, cluster.y - y
                    if not joined and dx * dx + dy * dy < CLUSTER_DISTANCE * CLUSTER_DISTANCE then
                        cluster.x = (cluster.x * cluster.count + x) / (cluster.count + 1)
                        cluster.y = (cluster.y * cluster.count + y) / (cluster.count + 1)
                        cluster.count = cluster.count + 1
                        joined = true
                    end
                end
                if not joined then
                    table.insert(clusters, { x = x, y = y, count = 1, mapID = spawn.mapID })
                end
            end
        end
    end
    for _, cluster in ipairs(clusters) do
        map:AcquirePin(PIN_TEMPLATE, pinned, cluster.mapID, cluster.x, cluster.y, cluster.count)
    end
end

-- The map closed: the pins go with it.
function provider:OnHide()
    pinned = nil
end

-- Removes every marker (a pin's Right Click).
function Places:ClearPins()
    pinned = nil
    GameTooltip:Hide()
    provider:RefreshAllData()
end

function Places:Enable()
    WorldMapFrame:AddDataProvider(provider)
end

function Places:Disable()
    pinned = nil
    WorldMapFrame:RemoveDataProvider(provider)
end

-- The record pinned (for tests).
function Places:GetPinned()
    return pinned
end

-- A pin: the entry's icon (an NPC's round portrait), named in its tooltip
-- with the map it is on. pins.xml mixes it into the template.
local PinMixin = CreateFromMixins(MapCanvasPinMixin)
Places.PinMixin = PinMixin

-- The icon in the Adventure Guide's gold ring, as the game's boss pins.
local PIN_ICON_SIZE = 22

function PinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_GROUP_MEMBER")
    self:SetScalingLimits(1, 1.0, 1.2)
    Describe:CreateFramedIcon(self, PIN_ICON_SIZE)
    self.Count = self:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    self.Count:SetPoint("BOTTOMRIGHT", 3, -3)
end

-- Right clicks stay on the pin (they remove the markers) rather than going
-- on to the map. The canvas sets the buttons a pin lets through as it puts
-- it up, which the game refuses in combat from our code (see map.friends);
-- a frame lets none through until told, so ours is never told.
function PinMixin:CheckMouseButtonPassthrough() end

-- `count`: the spawns this pin stands for (a number on it past one).
function PinMixin:OnAcquired(record, mapID, x, y, count)
    self.record = record
    self.mapID = mapID
    self.count = count or 1
    self:SetPosition(x, y)
    Describe:DrawFramedIcon(self, record.kind, record, true)
    self.Count:SetText(self.count > 1 and tostring(self.count) or "")
end

-- Left Click opens the entry in the encyclopedia, Right Click removes every marker.
function PinMixin:OnMouseUpAction(button, upInside)
    if upInside == false then
        return
    end
    if button == "RightButton" then
        Places:ClearPins()
    elseif button == "LeftButton" then
        local record = self.record
        Encyclopedia:Open(record.kind, record.id, record.ids)
    end
end

-- As the game's own map pins: the name, what it is in gold, a blank line,
-- then what clicks do in green.
function PinMixin:OnMouseEnter()
    local record = self.record
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(Describe:GetName(record), Describe:GetColor(record))
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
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
    GameTooltip_AddInstructionLine(GameTooltip, L["interface.encyclopedia.pinRemove"])
    GameTooltip:Show()
end

function PinMixin:OnMouseLeave()
    GameTooltip:Hide()
end

-- Show on map, under a quest's page in every tab (an entry action,
-- window.lua): shown while one of the givers starting the quest (its
-- startedBy NPCs and objects) stands somewhere, whatever the quest's
-- status. It opens the world map on the giver's spawn nearest the player,
-- of all its givers (on the player's continent, as the Quests tab's
-- distances: Places:GetNearestPoint), else on the first giver's map Places
-- lists first (the player's, else the one with most spawns), that giver's
-- spawns pinned with the quest's mark (Places:ShowOnMap). The map in front,
-- the encyclopedia closes; in combat, the game's error, the window left open.
--
-- It reads the quest's record alone, not the Quests tab's catalog: it works
-- with that tab off or not built yet.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Places = Encyclopedia.Places
local Window = Encyclopedia.Window

local ShowOnMap = { id = "showOnMap", order = 2 }

-- The givers of the quest standing somewhere (NPCs and objects with spawns,
-- a dungeon's at its entrance), their records in order.
local function PlacedGivers(quest)
    local givers = {}
    for _, link in ipairs(quest.links and quest.links.startedBy or {}) do
        if link.kind ~= "item" then
            local record = Encyclopedia.Sources:Get(link.kind, link.id)
            if record and record.spawns then
                table.insert(givers, record)
            end
        end
    end
    return givers
end

-- The giver to show and the map: its spawn nearest the player, of every
-- giver's, on the player's continent; else the first giver's first map.
local function GiverPlace(quest)
    local givers = PlacedGivers(quest)
    local position = ns:GetPlayerWorldPosition()
    local nearest, nearestGiver, nearestMap
    for _, giver in ipairs(givers) do
        local distance, mapID = Places:GetNearestPoint(Places:GetWorldPoints(giver), position)
        if distance and (not nearest or distance < nearest) then
            nearest, nearestGiver, nearestMap = distance, giver, mapID
        end
    end
    if nearestGiver then
        return nearestGiver, nearestMap
    end
    local first = givers[1]
    local map = first and Places:GetMaps(first)[1]
    if map then
        return first, map.mapID
    end
end

function ShowOnMap:text()
    return L["interface.encyclopedia.showOnMap"]
end

function ShowOnMap:IsShown(record)
    return record.kind == "quest" and #PlacedGivers(record) > 0
end

function ShowOnMap:OnClick(record)
    local giver, mapID = GiverPlace(record)
    if giver and Places:ShowOnMap(giver, mapID, record) then
        Window:Close()
    end
end

Window:RegisterAction(ShowOnMap)

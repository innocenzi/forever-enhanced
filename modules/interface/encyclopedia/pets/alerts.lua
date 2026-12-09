-- The wishlist's alerts (part "petAlerts"), on hunters only: a beast of the hunter's
-- wishlist (wishlist.lua) seen, or a place where one stands come near.
--
-- Seen: a creature is read as its nameplate shows, as it is targeted and as the mouse goes
-- over it (and those in view as the part starts), the way map.layers reads them
-- (map/layers/reader.lua); its GUID gives its NPC ID (ns:GetNPCID). One of the wishlist,
-- alive and nobody's pet, outside instances (where GUIDs are secret), is said in the
-- middle of the screen as the game's notices are, with the raid warning's sound
-- ("petAlertsSound"); once for each of its spawns (by GUID) a session, so one going in
-- and out of nameplate range isn't said again. Nameplates are the player's to show: with
-- enemy nameplates off, only the target and the mouseover are read. GUIDs, names and
-- deaths are readable in combat (modules/combat/AGENTS.md), so it alerts there too.
-- The last one seen is the target key's (targetbutton.lua).
--
-- Near a spawn ("petAlertsSpawns"): every TICK_SECONDS while the wishlist holds a beast
-- (no ticker otherwise), the player's place on the world
-- (ns:GetPlayerWorldPosition, none in an instance) against the spawns the wishlist keeps.
-- Within SPAWN_YARDS of one of a beast's, a chat line says so, like the game's system
-- messages, once: said again only after the player went twice as far from them all, so
-- wandering among a common beast's spawns doesn't repeat it. Whether the beast is up there
-- now, the game doesn't say.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Wishlist = Encyclopedia.Wishlist
local Places = Encyclopedia.Places

local PetAlerts = {}
Encyclopedia.PetAlerts = PetAlerts

local MAX_PLATES = 40
local TICK_SECONDS = 2
local SPAWN_YARDS = 100
local NEAR = SPAWN_YARDS * SPAWN_YARDS
local FAR = (2 * SPAWN_YARDS) * (2 * SPAWN_YARDS)

-- GUIDs said this session; the beasts whose spawns the player is near ({ [npcID] = true }).
local alerted, near = {}, {}
local ticker
-- The name of the last beast of the wishlist seen, for the target key.
local lastSeen
local seenCallbacks = {}

local function IsActive()
    return Encyclopedia:IsPartActive("petAlerts") and Wishlist:IsHunter()
end

-- The beast the unit is, if one of the wishlist to say: its NPC ID.
local function WishedBeast(unit)
    local guid = UnitGUID(unit)
    local npcID = ns:GetNPCID(guid)
    if not npcID or not Wishlist:IsWished(npcID) or alerted[guid] then
        return nil
    end
    local dead, controlled = UnitIsDead(unit), UnitPlayerControlled(unit)
    if ns:IsAnySecret(dead, controlled) or dead or controlled then
        return nil
    end
    return npcID, guid
end

local function Observe(unit)
    if not IsActive() or IsInInstance() then
        return
    end
    local npcID, guid = WishedBeast(unit)
    if not npcID then
        return
    end
    alerted[guid] = true
    local name = UnitName(unit)
    if name == nil or ns:IsAnySecret(name) then
        name = Wishlist:GetAll()[npcID].name
    end
    ns:Warning(L["interface.encyclopedia.petAlerts.seen"]:format(name))
    if Encyclopedia.db.petAlertsSound then
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
    lastSeen = name
    for _, callback in ipairs(seenCallbacks) do
        securecallfunction(callback, name)
    end
end

local function Scan()
    for index = 1, MAX_PLATES do
        Observe("nameplate" .. index)
    end
    Observe("target")
    Observe("mouseover")
end

-- The wishlist's spawns against where the player is.
local function CheckSpawns()
    if not IsActive() or not Encyclopedia.db.petAlertsSpawns then
        return
    end
    local position = ns:GetPlayerWorldPosition()
    for npcID, entry in pairs(Wishlist:GetAll()) do
        local distance = Places:GetNearestPoint(entry.points, position)
        if distance and distance <= NEAR then
            if not near[npcID] then
                near[npcID] = true
                ns:Print(L["interface.encyclopedia.petAlerts.nearSpawn"]:format(entry.name))
            end
        elseif near[npcID] and (not distance or distance > FAR) then
            near[npcID] = nil
        end
    end
end

local listener = ns:CreateEventListener({
    NAME_PLATE_UNIT_ADDED = function(_, unit)
        Observe(unit)
    end,
    PLAYER_TARGET_CHANGED = function()
        Observe("target")
    end,
    UPDATE_MOUSEOVER_UNIT = function()
        Observe("mouseover")
    end,
})

-- The name of the last beast of the wishlist seen this session, nil for none.
function PetAlerts:GetLastSeen()
    return lastSeen
end

-- callback(name): a beast of the wishlist was seen (and said).
function PetAlerts:OnSeen(callback)
    table.insert(seenCallbacks, callback)
end

-- The spawns watched while there's one to watch: the part on a hunter, "petAlertsSpawns"
-- on, a beast on the wishlist.
local function SyncTicker()
    local watching = IsActive() and Encyclopedia.db.petAlertsSpawns and next(Wishlist:GetAll()) ~= nil
    if watching and not ticker then
        ticker = C_Timer.NewTicker(TICK_SECONDS, CheckSpawns)
        CheckSpawns()
    elseif not watching and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

function PetAlerts:Enable()
    listener:Start()
    Scan()
    SyncTicker()
    Encyclopedia.PetTarget:Enable()
end

function PetAlerts:Disable()
    listener:Stop()
    SyncTicker()
    alerted, near = {}, {}
    lastSeen = nil
    Encyclopedia.PetTarget:Disable()
end

-- "petAlertsSpawns" changed.
function PetAlerts:Refresh()
    SyncTicker()
end

-- A beast added: those in view read again (it may stand there). A beast removed: said
-- again once added back.
Wishlist:OnChange(function(npcID)
    near[npcID] = nil
    if IsActive() then
        Scan()
    end
    SyncTicker()
end)

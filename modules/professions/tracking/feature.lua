-- Tracking after death: dying ends the tracking spell the minimap had on (Find
-- Herbs, Find Minerals, a hunter's tracking); coming back to life turns it
-- back on.
--
-- Minimap tracking, measured in game:
--   * Forever's minimap has the retail tracking menu: its entries of type
--     "spell" (C_Minimap.GetTrackingInfo: Find Herbs) are casts, kept through
--     a reload and lost on death (the others are filters the game keeps);
--   * C_Minimap.SetTracking(index, true) from our code, from an event
--     (PLAYER_UNGHOST), casts one: it is on about 0.1 s later
--     (UNIT_SPELLCAST_SUCCEEDED, MINIMAP_UPDATE_TRACKING), nothing blocked;
--   * dying fires PLAYER_DEAD, then MINIMAP_UPDATE_TRACKING with it off, in
--     the same frame, UnitIsDeadOrGhost true at both; releasing the spirit
--     fires PLAYER_ALIVE as a ghost, coming back from one PLAYER_UNGHOST,
--     alive;
--   * Blizzard's menu calls SetTracking for every entry with its current
--     state at each MINIMAP_UPDATE_TRACKING.
--
-- What was on is read at each change of tracking while alive (the player
-- counts as dead before death ends it), and kept per character, so a reload
-- or a logout while dead doesn't forget it.
--
-- Unmeasured: whether a tracking spell waits for the global cooldown, whether
-- two can be on at once, and a resurrection on the spot (PLAYER_ALIVE is
-- taken for it). Turning them on is tried again a few times, so the first
-- two don't matter.
--
-- Files of this slice:
--   feature.lua  registration, lifecycle, what was on and turning it back on (this file)
--   locales.lua  strings

local _, ns = ...

local Tracking = ns:RegisterFeature("professions", "tracking", {
    page = "professions",
    order = 6,
})

-- Turning tracking back on is tried this often, this many times at most.
local RETRY_SECONDS = 2
local MAX_ATTEMPTS = 5

local retryTicker
local attempts = 0

-- Calls func(index, info) for each tracking spell of the minimap's menu.
local function ForEachTrackingSpell(func)
    for index = 1, C_Minimap.GetNumTrackingTypes() do
        local info = C_Minimap.GetTrackingInfo(index)
        if info and info.type == "spell" and info.spellID then
            func(index, info)
        end
    end
end

-- Keeps the tracking spells that are on, as a set of spell IDs.
local function Remember()
    if UnitIsDeadOrGhost("player") then
        return
    end
    local spells = {}
    ForEachTrackingSpell(function(_, info)
        if info.active then
            spells[info.spellID] = true
        end
    end)
    Tracking:GetCharacterStore().spells = spells
end

-- The menu indices of the remembered tracking spells that are off.
local function GetMissing()
    local spells = Tracking:GetCharacterStore().spells or {}
    local missing = {}
    ForEachTrackingSpell(function(index, info)
        if spells[info.spellID] and not info.active then
            table.insert(missing, index)
        end
    end)
    return missing
end

local function StopRestoring()
    if retryTicker then
        retryTicker:Cancel()
        retryTicker = nil
    end
end

local function Restore()
    attempts = attempts + 1
    -- Nothing to turn on for a ghost: PLAYER_ALIVE fires when the spirit is released too.
    local missing = UnitIsDeadOrGhost("player") and {} or GetMissing()
    for _, index in ipairs(missing) do
        C_Minimap.SetTracking(index, true)
    end
    if #missing == 0 or attempts >= MAX_ATTEMPTS then
        StopRestoring()
    end
end

local function StartRestoring()
    StopRestoring()
    attempts = 0
    retryTicker = C_Timer.NewTicker(RETRY_SECONDS, Restore)
    Restore()
end

local listener = ns:CreateEventListener({
    MINIMAP_UPDATE_TRACKING = function()
        if not retryTicker then
            Remember()
        elseif not UnitIsDeadOrGhost("player") and #GetMissing() == 0 then
            -- All back on. Until then, what is on isn't what the player chose.
            StopRestoring()
        end
    end,
    -- Resurrected on the spot, or the spirit released.
    PLAYER_ALIVE = StartRestoring,
    -- Back from being a ghost.
    PLAYER_UNGHOST = StartRestoring,
})

function Tracking:OnEnable()
    listener:Start()
    Remember()
end

function Tracking:OnDisable()
    listener:Stop()
    StopRestoring()
end

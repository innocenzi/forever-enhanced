-- Which dungeons the character has completed, from the game's legacy challenges
-- (Novice, Experienced and Master Spelunker): ordinary achievements whose criteria
-- are each a dungeon's last boss killed (its NPC), a wing's for a dungeon of several
-- (Scarlet Monastery, Dire Maul, Stratholme). A dungeon is completed once every
-- criterion of it is, and its icon is then checked wherever it is drawn (Describe);
-- raids have none. The game holds each challenge twice, with the
-- same dungeons (ACHIEVEMENTS; which it shows a character isn't known): both are read,
-- the further along kept.
--
-- A criterion's NPC is told to its dungeon by map.dungeons' bosses, else by the
-- dungeon our database files the NPC under. Two criteria name no NPC (EITHER,
-- ENCOUNTERS), by their criteria ID and encounter, from the client's Criteria and
-- CriteriaTree tables (build 1.60.1.71139).
--
-- Unmeasured in game: that GetAchievementCriteriaInfo gives the NPC as its asset and
-- the CriteriaTree row as its criteria ID on this client (retail's do); a criterion
-- it can't place marks nothing.
--
-- While the part is on, criteria progress draws the window again when a dungeon's
-- completion changed (Progress).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Completion = {}
Encyclopedia.DungeonCompletion = Completion

local ACHIEVEMENTS = { 62031, 62032, 62033, 64016, 64017, 64018 }
-- Criteria types (Criteria.Type): an NPC killed, a dungeon encounter defeated.
local KILL_NPC, DEFEAT_ENCOUNTER = 0, 165
local RAGEFIRE_CHASM, HALL_OF_THANES, STRATHOLME = 389, 3065, 329
-- "Ragefire Chasm or Hall of Thanes": one criterion for both.
local EITHER = {
    [230766] = { RAGEFIRE_CHASM, HALL_OF_THANES },
    [234135] = { RAGEFIRE_CHASM, HALL_OF_THANES },
}
-- A dungeon encounter's instance ("Stratholme: Live").
local ENCOUNTERS = { [478] = STRATHOLME }

local function Dungeons()
    return ns:GetFeature("map", "dungeons")
end

local byNPC

-- The instance whose boss the NPC is, else the one it is filed under, or nil.
local function InstanceOfNPC(npcID)
    local dungeons = Dungeons()
    if not byNPC then
        byNPC = {}
        for _, instanceID in ipairs(dungeons:GetInstances()) do
            for _, boss in ipairs(dungeons:GetInstance(instanceID).bosses) do
                for _, bossNPC in ipairs(boss.npcs) do
                    byNPC[bossNPC] = instanceID
                end
            end
        end
    end
    if byNPC[npcID] then
        return byNPC[npcID]
    end
    local npc = Encyclopedia.Database:IsAvailable() and Encyclopedia.Sources:Get("npc", npcID)
    return npc and npc.dungeon and dungeons:GetInstanceByArea(npc.dungeon) or nil
end

-- The instances a criterion is about: a list, empty when it can't be told.
local function InstancesOf(criteriaType, assetID, criteriaID)
    if EITHER[criteriaID] then
        return EITHER[criteriaID]
    elseif criteriaType == DEFEAT_ENCOUNTER then
        return { ENCOUNTERS[assetID] }
    elseif criteriaType == KILL_NPC and assetID and assetID > 0 then
        return { InstanceOfNPC(assetID) }
    end
    return {}
end

-- { [instanceID] = { done, total } }: its criteria completed, of how many; nil
-- until read.
local counts

local function Read()
    local read = {}
    for _, achievementID in ipairs(ACHIEVEMENTS) do
        local own = {}
        local valid = C_AchievementInfo.IsValidAchievement(achievementID)
        for index = 1, valid and GetAchievementNumCriteria(achievementID) or 0 do
            local _, criteriaType, completed, _, _, _, _, assetID, _, criteriaID =
                GetAchievementCriteriaInfo(achievementID, index)
            for _, instanceID in pairs(InstancesOf(criteriaType, assetID, criteriaID)) do
                local count = own[instanceID] or { 0, 0 }
                own[instanceID] = count
                count[1] = count[1] + (completed and 1 or 0)
                count[2] = count[2] + 1
            end
        end
        -- (the further along of the two holding the same dungeons)
        for instanceID, count in pairs(own) do
            local best = read[instanceID]
            if not best or count[1] / count[2] > best[1] / best[2] then
                read[instanceID] = count
            end
        end
    end
    return read
end

local function Signature(read)
    local parts = {}
    for _, instanceID in ipairs(Dungeons():GetInstances()) do
        local count = read[instanceID]
        if count then
            parts[#parts + 1] = instanceID .. ":" .. count[1]
        end
    end
    return table.concat(parts, ",")
end

-- Queries -----------------------------------------------------------------------------

-- How many of the dungeon's challenge criteria the character completed, of how
-- many (one, or one a wing); nil for a dungeon without any.
function Completion:Get(instanceID)
    counts = counts or Read()
    local count = counts[instanceID]
    if count then
        return count[1], count[2]
    end
    return nil
end

function Completion:IsCompleted(instanceID)
    local done, total = self:Get(instanceID)
    return done ~= nil and done >= total
end

-- "2/4" for a dungeon partly completed, else nil.
function Completion:GetPartial(instanceID)
    local done, total = self:Get(instanceID)
    if done and done > 0 and done < total then
        return ns.L["interface.encyclopedia.dungeonWings"]:format(done, total)
    end
    return nil
end

-- Following progress -------------------------------------------------------------------

local queued = false

-- Criteria progress comes with every kill: read again on the next frame, once, and
-- only what changed a dungeon's completion draws the window again.
local function Check()
    queued = false
    if not Encyclopedia:IsPartActive("dungeons") then
        return
    end
    local read = Read()
    local changed = not counts or Signature(read) ~= Signature(counts)
    counts = read
    if changed then
        Encyclopedia.Progress:Changed("dungeons")
    end
end

local function OnProgress()
    if not Encyclopedia.Window:IsShown() then
        -- Read as the window opens.
        counts = nil
        Encyclopedia.Progress:Changed("dungeons")
    elseif not queued then
        queued = true
        C_Timer.After(0, Check)
    end
end

local listener = ns:CreateEventListener({
    CRITERIA_UPDATE = OnProgress,
    ACHIEVEMENT_EARNED = OnProgress,
})

function Completion:Enable()
    counts = nil
    listener:Start()
end

function Completion:Disable()
    listener:Stop()
    counts = nil
end

-- Our database or map.dungeons' data changed (tests).
function Completion:Reset()
    counts, byNPC = nil, nil
end

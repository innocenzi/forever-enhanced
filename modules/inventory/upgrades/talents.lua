-- The talent tree the character follows: the one it spent the most points in,
-- else (no point spent, or a tie) its class's usual tree (weights.lua).
--
-- Forever's talents are traits: the active config has one trait tree, whose
-- three groups are the classic trees (measured, build 71346: a hunter's tree
-- 1091 holds Beast Mastery, Marksmanship and Survival with orderIndex 0 to 2,
-- a rogue's Assassination, Combat and Subtlety, named in the client's
-- language). Points spent per group are read the way Forever's own talent
-- frame shows them over each tree (Blizzard_PlayerSpells/Camelot/ClassTalents/
-- Blizzard_ClassTalentsFrame.lua, RefreshTreeHeaders: the spent of the group's
-- first currency: measured, a level 53 rogue's 5, 7 and 32 points, each
-- currency's quantity the 44 points less those spent); with no point spent
-- the client gives no group at all (measured). Switching between dual specs
-- fires ACTIVE_TALENT_GROUP_CHANGED (measured), learning a talent
-- TRAIT_CONFIG_UPDATED; the config read after a switch is unmeasured.

local _, ns = ...

local Upgrades = ns:GetFeature("inventory", "upgrades")
local Weights = Upgrades.Weights

local Talents = {}
Upgrades.Talents = Talents

-- The tree read last and its name, until the talents change; nil: read again.
local tree, treeName

-- The class's trees, in the talent frame's order: { groupID, displayName }.
local function GetGroups(configID)
    local config = C_Traits.GetConfigInfo(configID)
    local treeID = config and config.treeIDs[1]
    local groups = {}
    for _, info in ipairs(treeID and C_Traits.GetGroupDisplayInfoByTreeID(treeID) or {}) do
        table.insert(groups, info)
    end
    table.sort(groups, function(a, b)
        return a.orderIndex < b.orderIndex
    end)
    return groups
end

-- { [groupID] = points spent }.
local function GetSpent(configID, groups)
    local groupIDs = {}
    for index, group in ipairs(groups) do
        groupIDs[index] = group.groupID
    end
    local spent = {}
    for _, info in ipairs(C_Traits.GetGroupCurrencyInfo(configID, groupIDs) or {}) do
        local currency = info.currencyInfos and info.currencyInfos[1]
        spent[info.traitNodeGroupID] = currency and currency.spent or 0
    end
    return spent
end

local function Read()
    local _, classFile = UnitClass("player")
    tree = Weights:GetDefaultTree(classFile)
    treeName = nil
    local configID = C_ClassTalents.GetActiveConfigID()
    local groups = configID and GetGroups(configID) or {}
    if #groups > 0 then
        local spent = GetSpent(configID, groups)
        local most = 0
        for index, group in ipairs(groups) do
            local points = spent[group.groupID] or 0
            if points > most then
                tree, most = index, points
            elseif points == most and points > 0 then
                -- A tie: neither tree is followed more than the other.
                tree = Weights:GetDefaultTree(classFile)
            end
        end
        treeName = groups[tree] and groups[tree].displayName
    end
end

-- The index (1 to 3) of the tree the character follows.
function Talents:GetTree()
    if not tree then
        Read()
    end
    return tree
end

-- The followed tree's name, in the client's language (the class's when the
-- client names no tree).
function Talents:GetName()
    self:GetTree()
    return treeName or (UnitClass("player"))
end

-- The talents changed: read them again when next asked.
function Talents:Forget()
    tree, treeName = nil, nil
end

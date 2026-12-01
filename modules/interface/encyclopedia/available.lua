-- Whether the player can take a quest, and if not why: its status for pages
-- (the Status fact, the quest's mark) and lists of quests.
--
-- A quest is, the first that applies deciding:
--   inLog      in the quest log;
--   completed  turned in (a repeatable one done before is neither);
--   never      not for this character, ever: the other faction's ("Horde
--              only"), other races' ("Races: Human, Dwarf"), other classes'
--              ("Classes: Mage"), one of a choice whose other quest was taken
--              ("You chose <quest>"), a breadcrumb whose quest was taken ("No
--              longer needed"), past its maximum level ("Up to level 40"), or
--              asking for less reputation than the player has ("Requires
--              <faction> - <standing> or lower");
--   notYet     not available yet, the first thing missing said: a level
--              ("Requires level 14"), quests ("Requires <quest> first", the
--              first of previous missing, or how many of them; of
--              previousAny, the lowest ID), a profession's skill ("Requires
--              Blacksmithing (225)"), reputation ("Requires <faction> -
--              Friendly");
--   available  otherwise.
--
-- What decides it is read once per pass (ReadPlayer): the level, faction,
-- race and class, the quests completed (one GetAllCompletedQuestIDs, and
-- those turned in moments ago the client may not count yet), the
-- professions, and factions as asked, each read once (its standing, and its
-- name for a reason; one the client doesn't know is Neutral, 0). A check
-- reads nothing but the quest's own record, so a pass over every quest costs
-- one snapshot: quests named in reasons are named through
-- player.questName(questID), the record's name (Sources keeps it) unless the
-- pass sets its own (names it already holds), and only for the reasons
-- naming one.
--
-- The record read is a database quest record (database.lua), or a compact
-- one of the same shape, nested links included: id, requiredLevel, side
-- ("A", "H"), races (a mask), classMask, breadcrumbFor (a quest ID),
-- maxLevel, skill = { line, rank }, minRep and maxRep = { faction, points },
-- links.previous, links.previousAny and links.exclusive = { { id }, ... }.
-- Any of them may be missing (nothing asked).
--
-- Pages and rows ask one quest at a time (GetQuestStatus): their snapshot
-- reads the quests completed one by one, as asked, live.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Available = {}
Encyclopedia.Available = Available

-- Forever's race IDs go up to 34 (bits 32 and 33 of the races' mask).
local MAX_RACE_ID = 34

-- The player ---------------------------------------------------------------------

-- Whether bit `index` (from 0) of `mask` is set. Masks pass 2^32 (races):
-- bit.band is 32-bit, plain arithmetic is exact up to 2^53.
local function HasBit(mask, index)
    return math.floor(mask / 2 ^ index) % 2 == 1
end

-- { [skillLine] = rank } of the professions the player has learned.
local function ReadProfessions()
    local professions = {}
    -- Primary, secondary, First Aid, Fishing and Cooking slots; nil when empty.
    for _, index in pairs({ GetProfessions() }) do
        local _, _, rank, _, _, _, skillLine = GetProfessionInfo(index)
        if skillLine then
            professions[skillLine] = rank or 0
        end
    end
    return professions
end

-- The name of a quest a reason names, its record's.
local function QuestName(questID)
    local record = Encyclopedia.Sources:Get("quest", questID)
    return record and record.name or ("#" .. questID)
end

-- { [questID] = true }: every quest completed, read at once, those turned in
-- moments ago included (Progress:IsJustTurnedIn).
local function ReadCompleted()
    local completed = {}
    for _, questID in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do
        completed[questID] = true
    end
    for _, questID in ipairs(Encyclopedia.Progress:GetJustTurnedIn()) do
        completed[questID] = true
    end
    return completed
end

-- The same, each quest read when asked for (a page asks a handful).
local function LiveCompleted()
    return setmetatable({}, {
        __index = function(_, questID)
            return C_QuestLog.IsQuestFlaggedCompleted(questID) or Encyclopedia.Progress:IsJustTurnedIn(questID)
        end,
    })
end

local function Snapshot(completed)
    local faction = UnitFactionGroup("player")
    local _, _, raceID = UnitRace("player")
    local _, _, classID = UnitClass("player")
    -- { [factionID] = the client's data, or false when it doesn't know it }.
    local factions = {}
    local function Faction(factionID)
        local data = factions[factionID]
        if data == nil then
            data = C_Reputation.GetFactionDataByID(factionID) or false
            factions[factionID] = data
        end
        return data
    end
    return {
        level = UnitLevel("player"),
        side = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil,
        raceID = raceID,
        classBit = classID and 2 ^ (classID - 1) or 0,
        completed = completed,
        professions = ReadProfessions(),
        -- The player's reputation points with a faction (QuestieDB's, the
        -- game's raw standing).
        standing = function(factionID)
            local data = Faction(factionID)
            return data and data.currentStanding or 0
        end,
        factionName = function(factionID)
            local data = Faction(factionID)
            return data and data.name or UNKNOWN
        end,
        questName = QuestName,
    }
end

-- What decides availability, read once for a pass over many quests:
-- { level, side ("A", "H"), raceID, classBit, completed = { [questID] =
-- true }, professions = { [skillLine] = rank }, standing(factionID) ->
-- points, factionName(factionID) -> name, questName(questID) -> name }.
function Available:ReadPlayer()
    return Snapshot(ReadCompleted())
end

-- Reasons ------------------------------------------------------------------------------

local function InLog(questID)
    return C_QuestLog.GetLogIndexForQuestID(questID) ~= nil
end

local function Taken(questID, player)
    return player.completed[questID] or InLog(questID)
end

-- The races a mask names, in the client's language; nil when it knows none of them.
local function RaceNames(mask)
    local names = {}
    for raceID = 1, MAX_RACE_ID do
        local info = HasBit(mask, raceID - 1) and C_CreatureInfo.GetRaceInfo(raceID)
        if info and info.raceName then
            names[#names + 1] = info.raceName
        end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

-- Why the quest is never for this character, if it isn't: reason, kind.
local function Never(record, player)
    local side = record.side
    if (side == "A" or side == "H") and player.side and side ~= player.side then
        local faction = side == "A" and FACTION_ALLIANCE or FACTION_HORDE
        return L["interface.encyclopedia.reason.side"]:format(faction), "side"
    end
    local races = record.races
    if races and races > 0 and player.raceID and not HasBit(races, player.raceID - 1) then
        local names = RaceNames(races)
        if not names then
            return L["interface.encyclopedia.reason.otherRaces"], "race"
        end
        return L["interface.encyclopedia.reason.races"]:format(names), "race"
    end
    local classes = record.classMask
    if classes and classes > 0 and player.classBit > 0 and bit.band(classes, player.classBit) == 0 then
        local names = Encyclopedia.Describe:GetClasses(record)
        return L["interface.encyclopedia.reason.classes"]:format(names or UNKNOWN), "class"
    end
    for _, link in ipairs(record.links and record.links.exclusive or {}) do
        if Taken(link.id, player) then
            return L["interface.encyclopedia.reason.chose"]:format(player.questName(link.id)), "exclusive"
        end
    end
    if record.breadcrumbFor and Taken(record.breadcrumbFor, player) then
        return L["interface.encyclopedia.reason.breadcrumb"], "breadcrumb"
    end
    if record.maxLevel and record.maxLevel > 0 and player.level > record.maxLevel then
        return L["interface.encyclopedia.reason.maxLevel"]:format(record.maxLevel), "maxLevel"
    end
    local maxRep = record.maxRep
    if maxRep and player.standing(maxRep.faction) >= maxRep.points then
        -- Less than the maximum: the standing just under it.
        local standing = Encyclopedia.Describe:GetStanding(maxRep.points - 1)
        return L["interface.encyclopedia.reason.maxReputation"]:format(player.factionName(maxRep.faction), standing),
            "maxRep"
    end
end

-- The quests of `links` not completed yet.
local function Missing(links, player)
    local missing = {}
    for _, link in ipairs(links or {}) do
        if not player.completed[link.id] then
            missing[#missing + 1] = link.id
        end
    end
    return missing
end

-- Why the quest isn't available yet, if it isn't: reason, kind.
local function NotYet(record, player)
    if record.requiredLevel and player.level < record.requiredLevel then
        return L["interface.encyclopedia.reason.level"]:format(record.requiredLevel), "level"
    end
    local links = record.links or {}
    local missing = Missing(links.previous, player)
    if #missing > 1 then
        return L["interface.encyclopedia.reason.quests"]:format(#missing), "quests"
    elseif #missing == 1 then
        return L["interface.encyclopedia.reason.quest"]:format(player.questName(missing[1])), "quest"
    end
    local any = links.previousAny
    missing = Missing(any, player)
    if any and #any > 0 and #missing == #any then
        table.sort(missing)
        return L["interface.encyclopedia.reason.quest"]:format(player.questName(missing[1])), "quest"
    end
    local skill = record.skill
    if skill and (player.professions[skill.line] or 0) < skill.rank then
        local name = Encyclopedia.Describe:GetProfessionName(skill.line) or UNKNOWN
        if skill.rank > 1 then
            return L["interface.encyclopedia.reason.skill"]:format(name, skill.rank), "skill"
        end
        return L["interface.encyclopedia.reason.profession"]:format(name), "skill"
    end
    local minRep = record.minRep
    if minRep and player.standing(minRep.faction) < minRep.points then
        local standing = Encyclopedia.Describe:GetStanding(minRep.points)
        return L["interface.encyclopedia.reason.reputation"]:format(player.factionName(minRep.faction), standing),
            "reputation"
    end
end

-- Statuses ------------------------------------------------------------------------------

-- The status of a quest's record (a database record, or a compact one of the
-- same shape: the fields in this file's header) for `player` (ReadPlayer's):
-- "inLog", "completed", "never", "notYet" or "available"; for "never" and
-- "notYet", the reason in the player's language and its kind ("side",
-- "race", "class", "exclusive", "breadcrumb", "maxLevel", "maxRep"; "level",
-- "quest", "quests", "skill", "reputation").
function Available:GetStatus(record, player)
    if InLog(record.id) then
        return "inLog"
    elseif player.completed[record.id] then
        return "completed"
    end
    local reason, kind = Never(record, player)
    if reason then
        return "never", reason, kind
    end
    reason, kind = NotYet(record, player)
    if reason then
        return "notYet", reason, kind
    end
    return "available"
end

-- The same for one quest, read now (a page, a row).
function Available:GetQuestStatus(record)
    return self:GetStatus(record, Snapshot(LiveCompleted()))
end

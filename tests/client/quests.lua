-- The fake client's quests: the quest log, watches, the quest window, quest tooltips.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The quest log (world.questLog: entries with a distance to the player and
-- objectives) and the quest watch list (world.watches).

local world, client = ...
local NoOp = client.NoOp
local ItemLink = client.ItemLink
local MAP_SIZE = client.MAP_SIZE

-- Quests ----------------------------------------------------------------------------------
-- world.questLog entries: { questID, title, distance (yards, nil = no location),
-- offContinent, onMap (true, or its position { x, y, mapID }: on that map only, or on any map
-- without mapID; 0.5, 0.5 on any map for true), waypoint (where the game sends the player
-- next: { x, y, mapID }, likewise), isMapIndicatorQuest,
-- isHeader, isHidden, isTask, isBounty, isWorldQuest,
-- tagID (Enum.QuestTag, nil = untagged),
-- objectives = { { text, finished, numFulfilled, numRequired }, ... } }.

local function FindQuest(questID)
    for _, quest in ipairs(world.questLog) do
        if quest.questID == questID then
            return quest
        end
    end
end

local function WatchIndex(questID)
    for index, watched in ipairs(world.watches) do
        if watched == questID then
            return index
        end
    end
end

-- A quest's classification: the log's quest.classification, else Normal.
C_QuestInfoSystem = {
    GetQuestClassification = function(questID)
        for _, quest in ipairs(world.questLog) do
            if quest.questID == questID then
                return quest.classification or Enum.QuestClassification.Normal
            end
        end
        return Enum.QuestClassification.Normal
    end,
}

C_QuestLog = {
    -- Only the soft interact object is modelled (see Soft interact below).
    UnitIsRelatedToActiveQuest = function(unit)
        assert(unit == "softinteract", "only the soft interact object is modelled")
        return world.softInteract ~= nil and world.softInteract.quest == true
    end,
    GetNumQuestLogEntries = function()
        return #world.questLog, #world.questLog
    end,
    GetInfo = function(index)
        return world.questLog[index]
    end,
    -- Nil for a header (unmeasured: the client may return 0).
    GetQuestIDForLogIndex = function(index)
        local quest = world.questLog[index]
        return quest and not quest.isHeader and quest.questID or nil
    end,
    IsWorldQuest = function(questID)
        return FindQuest(questID).isWorldQuest == true
    end,
    -- Nil for an untagged quest. The tag name stands in for the client's localized one.
    GetQuestTagInfo = function(questID)
        local quest = FindQuest(questID)
        if quest and quest.tagID then
            return { tagID = quest.tagID, tagName = tostring(quest.tagID) }
        end
    end,
    -- Nothing in an instance, whatever the quest (measured in the Stockade).
    GetDistanceSqToQuest = function(questID)
        local quest = FindQuest(questID)
        if quest and quest.distance and not world.position.instanceID then
            return quest.distance * quest.distance, not quest.offContinent
        end
    end,
    -- Returns nothing while the client has no quest data for the map (seen
    -- after a zone change on a boat).
    GetQuestsOnMap = function(uiMapID)
        if world.mapQuestsUnavailable then
            return
        end
        local pois = {}
        for _, quest in ipairs(world.questLog) do
            local position = type(quest.onMap) == "table" and quest.onMap or { x = 0.5, y = 0.5 }
            if quest.onMap and (not position.mapID or position.mapID == uiMapID) then
                table.insert(pois, {
                    questID = quest.questID,
                    x = position.x,
                    y = position.y,
                    isMapIndicatorQuest = quest.isMapIndicatorQuest,
                })
            end
        end
        return pois
    end,
    GetQuestWatchType = function(questID)
        return WatchIndex(questID) and 0 or nil
    end,
    GetNumQuestWatches = function()
        return #world.watches
    end,
    GetQuestIDForQuestWatchIndex = function(index)
        return world.watches[index]
    end,
    -- Like the client, watch changes fire QUEST_WATCH_LIST_CHANGED synchronously,
    -- and a newly watched quest goes to the top of the list (measured in game).
    AddQuestWatch = function(questID)
        assert(not WatchIndex(questID), "quest already watched")
        assert(#world.watches < Constants.QuestWatchConsts.MAX_QUEST_WATCHES, "too many watches")
        table.insert(world.watches, 1, questID)
        world:Fire("QUEST_WATCH_LIST_CHANGED", questID, true)
        return true
    end,
    RemoveQuestWatch = function(questID)
        table.remove(world.watches, assert(WatchIndex(questID), "quest not watched"))
        world:Fire("QUEST_WATCH_LIST_CHANGED", questID, false)
        -- Blizzard's super tracking (Blizzard_QuestSuperTracking.lua) stops
        -- super-tracking a quest when it is untracked.
        if world.superTracked == questID then
            world.superTracked = 0
            world:Fire("SUPER_TRACKING_CHANGED")
        end
        return true
    end,
    SortQuestWatches = function()
        world.questSorts = world.questSorts + 1
    end,
    -- Nothing for a quest that isn't in the log or whose data hasn't loaded.
    GetQuestObjectives = function(questID)
        local quest = FindQuest(questID)
        return quest and quest.objectives
    end,
    GetTitleForQuestID = function(questID)
        local quest = FindQuest(questID)
        return quest and quest.title
    end,
    IsComplete = function(questID)
        local quest = FindQuest(questID)
        return quest and quest.isComplete or false
    end,
    GetLogIndexForQuestID = function(questID)
        for index, quest in ipairs(world.questLog) do
            if not quest.isHeader and quest.questID == questID then
                return index
            end
        end
    end,
    -- Quests in world.completedQuests; repeatable quests never are.
    IsQuestFlaggedCompleted = function(questID)
        return world.completedQuests[questID] == true
    end,
    -- The same quests, as a list (in no particular order).
    GetAllCompletedQuestIDs = function()
        local questIDs = {}
        for questID, completed in pairs(world.completedQuests) do
            if completed then
                table.insert(questIDs, questID)
            end
        end
        return questIDs
    end,
}

-- The quest window (world.questFrame = { questID, title, required, choice, reward },
-- the last three lists of item IDs): what the NPC shows, details, turn-in
-- progress or rewards. A choice or reward { currency = currencyID } is a currency.
function GetQuestID()
    return world.questFrame and world.questFrame.questID or 0
end

function GetTitleText()
    return world.questFrame and world.questFrame.title or ""
end

function GetNumQuestItems()
    return world.questFrame and #(world.questFrame.required or {}) or 0
end

-- An item (not a currency) the quest takes ("required"), offers to choose from
-- ("choice") or gives ("reward"), by its index among those.
local function RewardLink(items, index)
    local itemID = items and items[index]
    return type(itemID) == "string" and ItemLink(itemID) or nil
end

function GetQuestItemLink(itemType, index)
    return RewardLink(world.questFrame[itemType], index)
end

-- The quest log's details window (world.questLogDetail: the questID it shows):
-- the log entry's choice and reward lists, like the quest window's.
function GetQuestLogItemLink(itemType, index)
    return RewardLink(FindQuest(world.questLogDetail)[itemType], index)
end

-- Blizzard's quest text and rewards (QuestInfo.lua, mainline, on the `forever`
-- branch): QuestInfo_Display lays a template out in its window, the rewards on
-- QuestInfoRewardsFrame.RewardButtons, created as needed: the choices, then the
-- fixed rewards, each button with its `type`, `objectType` ("item",
-- "currency") and its index among its type as ID, the unused ones hidden.
-- Templates read from the quest log (questLog) show the details window's
-- quest. The world map's rewards (MapQuestInfoRewardsFrame) aren't modelled.
QuestInfoFrame = CreateFrame("Frame", "QuestInfoFrame", UIParent)
QuestInfoFrame:Hide()
QuestInfoRewardsFrame = CreateFrame("Frame", "QuestInfoRewardsFrame", QuestInfoFrame)
QuestInfoFrame.rewardsFrame = QuestInfoRewardsFrame

local function RewardButton()
    local button = CreateFrame("Button", nil, QuestInfoRewardsFrame)
    button:Hide()
    return button
end
QuestInfoRewardsFrame.RewardButtons = { RewardButton() }

QUEST_TEMPLATE_DETAIL = {}
QUEST_TEMPLATE_LOG = { questLog = true }
QUEST_TEMPLATE_REWARD = { chooseItems = true }

function QuestInfo_Display(template)
    QuestInfoFrame.questLog = template.questLog
    QuestInfoFrame:Show()
    local quest = template.questLog and FindQuest(world.questLogDetail) or world.questFrame
    local buttons = QuestInfoRewardsFrame.RewardButtons
    local count = 0
    for _, itemType in ipairs({ "choice", "reward" }) do
        for index, entry in ipairs(quest[itemType] or {}) do
            count = count + 1
            buttons[count] = buttons[count] or RewardButton()
            local button = buttons[count]
            button.type = itemType
            button.objectType = type(entry) == "table" and "currency" or "item"
            button:SetID(index)
            button:Show()
        end
    end
    for index = count + 1, #buttons do
        buttons[index]:Hide()
    end
end

-- A quest of the log's description and objectives' summary (quest.description,
-- quest.objectivesText), by its log index, as the game's tooltips read them.
function GetQuestLogQuestText(logIndex)
    local quest = world.questLog[logIndex]
    if quest and not quest.isHeader then
        return quest.description or "", quest.objectivesText or ""
    end
end

function GetQuestLink(questID)
    local quest = FindQuest(questID)
    if quest and quest.title then
        return ("|cffffff00|Hquest:%d:10|h[%s]|h|r"):format(questID, quest.title)
    end
end

-- Difficulty colours by level against the player's, as DifficultyUtil's (enough to tell apart).
QuestDifficultyColors = {
    impossible = CreateColor(1, 0.1, 0.1),
    difficult = CreateColor(1, 0.82, 0),
    standard = CreateColor(0.25, 0.75, 0.25),
    trivial = CreateColor(0.5, 0.5, 0.5),
}
function GetQuestDifficultyColor(level)
    local difference = level - world.player.level
    if difference >= 5 then
        return QuestDifficultyColors.impossible
    elseif difference >= -2 then
        return QuestDifficultyColors.difficult
    elseif difference >= -8 then
        return QuestDifficultyColors.standard
    end
    return QuestDifficultyColors.trivial
end

function RGBTableToColorCode(color)
    local r, g, b = color:GetRGB()
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

FONT_COLOR_CODE_CLOSE = "|r"

POIButtonHighlightManager = {
    GetQuestID = function()
        return world.logHighlight
    end,
}

-- Quest tooltips (QuestPinMixin's lines): world.questLog entries' `waypoint` ({ x, y } on
-- any map: where the game sends the player next) and `waypointText`; `noData` (its data
-- not loaded), `isBonus` (a bonus objective).
function HaveQuestData(questID)
    local quest = FindQuest(questID)
    return quest ~= nil and not quest.noData
end

function QuestUtils_IsQuestBonusObjective(questID)
    local quest = FindQuest(questID)
    return quest ~= nil and quest.isBonus == true
end

function QuestUtils_IsQuestWatched(questID)
    return WatchIndex(questID) ~= nil
end

function SetQuestTitleLevelAndDifficultyColor(_, title)
    return title
end

QuestUtils_AddQuestTypeToTooltip = NoOp
GameTooltip_CheckAddQuestTimeToTooltip = NoOp

C_QuestLog.GetNextWaypointText = function(questID)
    local quest = FindQuest(questID)
    return quest and quest.waypointText
end

C_QuestLog.GetNextWaypointForMap = function(questID, uiMapID)
    local quest = FindQuest(questID)
    if quest and quest.waypoint and (not quest.waypoint.mapID or quest.waypoint.mapID == uiMapID) then
        return quest.waypoint.x, quest.waypoint.y
    end
end

function GetNumQuestItemDrops()
    return 0
end

function GetNumQuestLeaderBoards(logIndex)
    local quest = world.questLog[logIndex]
    return quest and quest.objectives and #quest.objectives or 0
end

function GetQuestLogLeaderBoard(index, logIndex)
    local objective = world.questLog[logIndex].objectives[index]
    return objective.text, "monster", objective.finished
end

GetQuestLogItemDrop = GetQuestLogLeaderBoard

QUEST_DASH = "- "
GREEN_FONT_COLOR = CreateColor(0.1, 1, 0.1)
MAP_PIN_SHARING = "Map Pin"
MAP_PIN_SHARING_TOOLTIP = "<Shift Click to Share>"
MAP_PIN_REMOVE = "<Ctrl Click to Remove>"
FLIGHT_MAP_CLICK_TO_ZOOM_IN = "<Click to Zoom In>"
CORPSE_RED = "|cffff2020Corpse|r"
MAX_PARTY_MEMBERS = 4
MAX_RAID_MEMBERS = 40

function GameTooltip_SetTitle(tooltip, text)
    tooltip:SetText(text)
end

function GameTooltip_AddColoredLine(tooltip, text)
    tooltip:AddLine(text)
end

function UnitInSubgroup()
    return true
end

QuestUtil = {
    CanRemoveQuestWatch = function()
        return true
    end,
}

-- Replaces the quest log: { { questID = 1, distance = 100, ... }, ... } (see Quests above).
-- A header with an `areaID` is filed under that area: its sort key holds the
-- area ID with bit 30 set, like the client's.
function world:SetQuests(quests)
    for _, quest in ipairs(quests) do
        if quest.isHeader and quest.areaID then
            quest.headerSortKey = 2 ^ 30 + quest.areaID
        end
    end
    self.questLog = quests
end

-- Places the map pin at (x, y) yards on map 1 (or uiMapID), like a Ctrl Click on the map.
function world:SetWaypoint(x, y, uiMapID)
    C_Map.SetUserWaypoint({ uiMapID = uiMapID or 1, position = { x = x / MAP_SIZE, y = y / MAP_SIZE } })
end

-- Moves the player to (x, y) yards on continent 0 (or continentID), or into an instance.
function world:StandAt(x, y, continentID, instanceID)
    self.position = { x = x, y = y, continentID = continentID or 0, instanceID = instanceID }
end

-- The player moved: { [questID] = new distance }.
function world:MoveTo(distances)
    for questID, distance in pairs(distances) do
        FindQuest(questID).distance = distance
    end
end

-- The player tracks or untracks a quest from the quest log or the tracker.
function world:TrackQuest(questID)
    C_QuestLog.AddQuestWatch(questID)
end

function world:UntrackQuest(questID)
    C_QuestLog.RemoveQuestWatch(questID)
end

-- The player accepts a quest: Blizzard's autoQuestWatch watches it from its
-- own QUEST_ACCEPTED handler, which runs before ours.
function world:AcceptQuest(quest)
    table.insert(self.questLog, quest)
    C_QuestLog.AddQuestWatch(quest.questID)
    self:Fire("QUEST_ACCEPTED", quest.questID)
end

-- An NPC shows a quest's details ({ questID, title, choice, reward }), as
-- before accepting it: QuestFrame's QUEST_DETAIL handler shows its detail
-- panel, which lays the quest out.
function world:ShowQuestDetail(quest)
    self.questFrame = { questID = quest.questID, title = quest.title, choice = quest.choice, reward = quest.reward }
    self:Fire("QUEST_DETAIL")
    QuestInfo_Display(QUEST_TEMPLATE_DETAIL)
end

-- An NPC shows a quest's turn-in progress, with the items it takes.
function world:ShowQuestProgress(quest, required)
    self.questFrame = { questID = quest.questID, title = quest.title, required = required }
    self:Fire("QUEST_PROGRESS")
end

-- An NPC shows a quest's rewards ({ questID, title, choice, reward }), to turn
-- it in: QuestFrame's QUEST_COMPLETE handler shows its reward panel, which
-- lays them out.
function world:ShowQuestReward(quest)
    self.questFrame = { questID = quest.questID, title = quest.title, choice = quest.choice, reward = quest.reward }
    self:Fire("QUEST_COMPLETE")
    QuestInfo_Display(QUEST_TEMPLATE_REWARD)
end

-- The quest window closes (accepting or declining hides it first, like the client).
function world:CloseQuestFrame()
    self.questFrame = nil
    QuestInfoFrame:Hide()
    self:Fire("QUEST_FINISHED")
end

-- The player opens a quest of the log in its details window (QuestLogPopupDetailFrame).
function world:ShowQuestLogDetails(questID)
    self.questLogDetail = questID
    QuestInfo_Display(QUEST_TEMPLATE_LOG)
end

-- The player turns a quest in: it leaves the log, completed.
function world:TurnInQuest(questID)
    for index, quest in ipairs(self.questLog) do
        if quest.questID == questID then
            table.remove(self.questLog, index)
            break
        end
    end
    self.completedQuests[questID] = true
    self:Fire("QUEST_TURNED_IN", questID, 0, 0)
    self:Fire("QUEST_REMOVED", questID)
    self:Fire("QUEST_LOG_UPDATE")
end

-- The player abandons a quest: it leaves the log and the watch list, not completed.
function world:AbandonQuest(questID)
    if C_QuestLog.GetQuestWatchType(questID) then
        C_QuestLog.RemoveQuestWatch(questID)
    end
    for index, quest in ipairs(self.questLog) do
        if quest.questID == questID then
            table.remove(self.questLog, index)
            break
        end
    end
    self:Fire("QUEST_REMOVED", questID)
    self:Fire("QUEST_LOG_UPDATE")
end

-- An objective's text as the client words it, from QUEST_ITEMS_NEEDED: "3/10
-- Crispy Bat Wing", "Steak de loup : 3/10". WoW's format takes positional
-- arguments ("%2$d"), Lua's doesn't: substitute them here.
local function ObjectiveText(name, numFulfilled, numRequired)
    local args, nextArg = { name, numFulfilled, numRequired }, 0
    return (
        QUEST_ITEMS_NEEDED:gsub("%%(%d*)%$?[sd]", function(position)
            nextArg = nextArg + 1
            return tostring(args[tonumber(position) or nextArg])
        end)
    )
end

-- Objective `index` of a quest now has `numFulfilled` (and the objective text
-- `text`, if given; it stays in sync with the count otherwise), then the
-- client fires QUEST_WATCH_UPDATE for the quest and QUEST_LOG_UPDATE, like
-- the retail client (unmeasured on Forever).
function world:Progress(questID, index, numFulfilled, text)
    local objective = FindQuest(questID).objectives[index]
    if not text and objective.name then
        text = ObjectiveText(objective.name, numFulfilled, objective.numRequired)
    end
    objective.numFulfilled = numFulfilled
    objective.finished = numFulfilled >= objective.numRequired
    objective.text = text or objective.text
    self:Fire("QUEST_WATCH_UPDATE", questID)
    self:Fire("UNIT_QUEST_LOG_CHANGED", "player")
    self:Fire("QUEST_LOG_UPDATE")
end

-- A counted objective, like the client's: "0/8 Kobold Vermin slain" ("Kobold
-- Vermin slain : 0/8" in French). `type` is the client's objective type
-- ("item", "monster", "object"...), "item" by default.
function world:Objective(name, numRequired, numFulfilled, type)
    numFulfilled = numFulfilled or 0
    return {
        name = name,
        type = type or "item",
        text = ObjectiveText(name, numFulfilled, numRequired),
        finished = numFulfilled >= numRequired,
        numFulfilled = numFulfilled,
        numRequired = numRequired,
    }
end

-- Watched quest IDs, sorted: "1 3 4".
function world:Watched()
    local watched = {}
    for index, questID in ipairs(self.watches) do
        watched[index] = questID
    end
    table.sort(watched)
    return table.concat(watched, " ")
end

-- Watched quest IDs in watch list order, the order the tracker shows: "4 1 3".
function world:WatchOrder()
    return table.concat(self.watches, " ")
end

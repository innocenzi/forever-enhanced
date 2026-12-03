-- The player's progress, for pages to say what's left: a quest completed, in
-- the quest log or not started; a spell (a recipe too) known; how many of an
-- item the player has, bank included. Read as entries are drawn, never kept in
-- their records.
--
-- While the feature is on, what changes it (a quest accepted, turned in or
-- abandoned, a spell learned, the bags, a level, a profession's skill, a
-- reputation) draws the window again on the next frame, once however many
-- events came: the tab's rows and the entry shown, where it was scrolled to.
-- Plain objective progress is skipped (the quest log's signature), but for
-- a quest's objectives becoming complete (its mark turns gold). With the
-- window closed, the entry shown is drawn again when it opens.
--
-- Others follow the same changes (the Quests tab, listing quests by what the
-- player can take): Progress:OnChange(callback) calls callback(changed) as
-- the window is drawn again, `changed` saying what did ({ quests, spells,
-- items, level, skills, reputation, dungeons }, each true or nil).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Progress = {}
Encyclopedia.Progress = Progress

-- Queries ----------------------------------------------------------------------

-- Quests turned in moments ago: { [questID] = when that ends }. The client
-- may not count one completed yet on the frame after QUEST_TURNED_IN
-- (unmeasured), so it counts as completed meanwhile, and lists are drawn
-- again once that ends, from the client's own word.
local TURN_IN_GRACE = 5
local turnedIn = {}

-- Whether the quest was turned in moments ago (see turnedIn).
function Progress:IsJustTurnedIn(questID)
    local ends = turnedIn[questID]
    if ends and ends <= GetTime() then
        turnedIn[questID] = nil
        return false
    end
    return ends ~= nil
end

-- The quests turned in moments ago, as a list.
function Progress:GetJustTurnedIn()
    local questIDs = {}
    for questID in pairs(turnedIn) do
        if self:IsJustTurnedIn(questID) then
            questIDs[#questIDs + 1] = questID
        end
    end
    return questIDs
end

-- "inLog" (a repeatable quest done before included), "completed", or nil
-- (not started).
function Progress:GetQuestState(questID)
    if C_QuestLog.GetLogIndexForQuestID(questID) then
        return "inLog"
    elseif C_QuestLog.IsQuestFlaggedCompleted(questID) or self:IsJustTurnedIn(questID) then
        return "completed"
    end
    return nil
end

-- Whether the player knows the spell, or the recipe (IsPlayerSpell knows
-- spells outside the spellbook too).
function Progress:IsSpellKnown(spellID)
    return IsPlayerSpell(spellID)
end

-- Whether the player knows a rank of the spell (`record`, its ranks in
-- links.ranks), for a result standing for every rank.
function Progress:IsAnyRankKnown(record)
    if self:IsSpellKnown(record.id) then
        return true
    end
    for _, link in ipairs(record.links.ranks or {}) do
        if self:IsSpellKnown(link.id) then
            return true
        end
    end
    return false
end

-- How many of the item the player has, bank included, and how many of them
-- are in the bank.
function Progress:GetItemCount(itemID)
    local total = C_Item.GetItemCount(itemID, true)
    return total, total - C_Item.GetItemCount(itemID)
end

-- Redrawing --------------------------------------------------------------------

local signature
-- The quests of the log whose objectives are complete (their mark turns gold).
local completeSignature
local queued = false
-- What changed since the window was last drawn: { quests, spells, items,
-- level, skills, reputation }.
local changed = {}
-- Progress:OnChange's callbacks.
local observers = {}

local function Redraw()
    queued = false
    if not Encyclopedia:IsActive() or not Encyclopedia.Window:IsShown() then
        return
    end
    local changes = {}
    for what in pairs(changed) do
        changes[what] = true
    end
    wipe(changed)
    -- Item counts are only on an item's page.
    local onlyItems = changes.items and next(changes, next(changes)) == nil
    if onlyItems then
        local shown = Encyclopedia.Details:GetShown()
        if shown and shown.kind == "item" then
            Encyclopedia.Details:Redraw()
        end
    else
        Encyclopedia.Window:Redraw()
        Encyclopedia.Details:Redraw()
    end
    for _, callback in ipairs(observers) do
        securecallfunction(callback, changes)
    end
end

local function Changed(what)
    changed[what] = true
    if not queued and Encyclopedia.Window:IsShown() then
        queued = true
        C_Timer.After(0, Redraw)
    end
end

-- The quests of the log complete, as a string ("" for none).
local function CompleteSignature()
    local complete = {}
    for index = 1, C_QuestLog.GetNumQuestLogEntries() do
        local questID = C_QuestLog.GetQuestIDForLogIndex(index)
        if questID and questID > 0 and C_QuestLog.IsComplete(questID) then
            complete[#complete + 1] = questID
        end
    end
    return table.concat(complete, ",")
end

-- The log's signatures kept in step, for the QUEST_LOG_UPDATE after it.
local function QuestsChanged()
    signature = ns:GetQuestLogSignature()
    completeSignature = CompleteSignature()
    Changed("quests")
end

local function SpellsChanged()
    Changed("spells")
end

local function LevelChanged()
    Changed("level")
end

local listener = ns:CreateEventListener({
    QUEST_ACCEPTED = QuestsChanged,
    QUEST_TURNED_IN = function(_, questID)
        if questID then
            turnedIn[questID] = GetTime() + TURN_IN_GRACE
            C_Timer.After(TURN_IN_GRACE, function()
                if Encyclopedia:IsActive() then
                    Changed("quests")
                end
            end)
        end
        QuestsChanged()
    end,
    QUEST_REMOVED = QuestsChanged,
    -- Quests entering or leaving the log otherwise (the log read at login),
    -- or one's objectives complete (or no longer: an item lost).
    QUEST_LOG_UPDATE = function()
        if ns:GetQuestLogSignature() ~= signature or CompleteSignature() ~= completeSignature then
            QuestsChanged()
        end
    end,
    SPELLS_CHANGED = SpellsChanged,
    LEARNED_SPELL_IN_SKILL_LINE = SpellsChanged,
    NEW_RECIPE_LEARNED = SpellsChanged,
    BAG_UPDATE_DELAYED = function()
        Changed("items")
    end,
    -- What quests ask of the character beyond quests: a level (both
    -- events: UnitLevel may give the new one only by PLAYER_LEVEL_CHANGED,
    -- unmeasured), a profession's skill, reputation.
    PLAYER_LEVEL_UP = LevelChanged,
    PLAYER_LEVEL_CHANGED = LevelChanged,
    SKILL_LINES_CHANGED = function()
        Changed("skills")
    end,
    UPDATE_FACTION = function()
        Changed("reputation")
    end,
})

function Progress:Enable()
    signature = ns:GetQuestLogSignature()
    completeSignature = CompleteSignature()
    listener:Start()
end

function Progress:Disable()
    listener:Stop()
    wipe(changed)
    wipe(turnedIn)
end

-- Something else of the player's progress changed (`what`: a dungeon
-- completed, "dungeons"), followed by who reads it: the window is drawn again
-- like for the rest.
function Progress:Changed(what)
    Changed(what)
end

-- callback(changed): the player's progress changed while the window shows
-- (see the header), called on the frame after, once however many events came.
function Progress:OnChange(callback)
    table.insert(observers, callback)
end

-- The window opens: true when what it showed may have changed while it was
-- closed (then forgotten).
function Progress:TakeChanges()
    local any = next(changed) ~= nil
    wipe(changed)
    return any
end

-- The player's progress, for pages to say what's left: a quest completed, in
-- the quest log or not started; a spell (a recipe too) known; how many of an
-- item the player has, bank included. Read as entries are drawn, never kept in
-- their records.
--
-- While the feature is on, what changes it (a quest accepted, turned in or
-- abandoned, a spell learned, the bags) draws the window again on the next
-- frame, once however many events came: its results and the entry shown,
-- where it was scrolled to. Plain objective progress is skipped (the quest
-- log's signature). With the window closed, the entry shown is drawn again
-- when it opens.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Progress = {}
Encyclopedia.Progress = Progress

-- Queries ----------------------------------------------------------------------

-- "inLog" (a repeatable quest done before included), "completed", or nil
-- (not started).
function Progress:GetQuestState(questID)
    if C_QuestLog.GetLogIndexForQuestID(questID) then
        return "inLog"
    elseif C_QuestLog.IsQuestFlaggedCompleted(questID) then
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
local queued = false
-- What changed since the window was last drawn: { quests, spells, items }.
local changed = {}

local function Redraw()
    queued = false
    if not Encyclopedia:IsActive() or not Encyclopedia.Window:IsShown() then
        return
    end
    -- Item counts are only on an item's page.
    local shown = Encyclopedia.Details:GetShown()
    local onlyItems = not changed.quests and not changed.spells
    wipe(changed)
    if onlyItems then
        if shown and shown.kind == "item" then
            Encyclopedia.Details:Redraw()
        end
        return
    end
    Encyclopedia.Window:RedrawRows()
    Encyclopedia.Details:Redraw()
end

local function Changed(what)
    changed[what] = true
    if not queued and Encyclopedia.Window:IsShown() then
        queued = true
        C_Timer.After(0, Redraw)
    end
end

-- The log's signature kept in step, for the QUEST_LOG_UPDATE after it.
local function QuestsChanged()
    signature = ns:GetQuestLogSignature()
    Changed("quests")
end

local function SpellsChanged()
    Changed("spells")
end

local listener = ns:CreateEventListener({
    QUEST_ACCEPTED = QuestsChanged,
    QUEST_TURNED_IN = QuestsChanged,
    QUEST_REMOVED = QuestsChanged,
    -- Quests entering or leaving the log otherwise (the log read at login).
    QUEST_LOG_UPDATE = function()
        if ns:GetQuestLogSignature() ~= signature then
            QuestsChanged()
        end
    end,
    SPELLS_CHANGED = SpellsChanged,
    LEARNED_SPELL_IN_SKILL_LINE = SpellsChanged,
    NEW_RECIPE_LEARNED = SpellsChanged,
    BAG_UPDATE_DELAYED = function()
        Changed("items")
    end,
})

function Progress:Enable()
    signature = ns:GetQuestLogSignature()
    listener:Start()
end

function Progress:Disable()
    listener:Stop()
    wipe(changed)
end

-- The window opens: true when what it showed may have changed while it was
-- closed (then forgotten).
function Progress:TakeChanges()
    local any = next(changed) ~= nil
    wipe(changed)
    return any
end

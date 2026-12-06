-- The Quest log plugin ("!" by default): the quests in the player's quest
-- log, each with the gossip window's question mark (grey until its
-- objectives are complete, gold then, as the encyclopedia marks a quest in
-- the log), its zone (the log's header it is under) as its grey line, and
-- its level on the right, colored by difficulty, "Complete" under it once it
-- is. After its prefix alone, every quest in the log's order; in every
-- search, those matching.
-- A quest is found by its title, and just below by its text: its
-- description, its objectives, each objective's line ("Enchanted Skyleaper
-- slain: 6/8"). Found by an objective's line alone, that line is its grey
-- line instead, saying why it's listed.
--
-- Enter opens its details in the quest log: the objective tracker's header of the
-- quest clicked through the palette's secure button (Blizzard's code then
-- runs from the key press, untainted, as a click on the tracker), or, when
-- the tracker doesn't show it, the map of its zone (C_Map.OpenWorldMap from
-- the key press). Its other actions: track or untrack it (kept away from the
-- tracker, ns:ShieldObjectiveTracker), and what other features add to
-- quests (Link to chat, Open in encyclopedia).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Quests = {}
Palette.Quests = Quests

-- A quest in the log, as the gossip window marks a quest to turn in.
local IN_LOG_MARK = "Interface\\GossipFrame\\ActiveQuestIcon"

local function OpenAction(questID)
    local action = { id = "open", title = ns.L["interface.palette.actions.questLog"] }
    local header = ns:GetQuestTrackerHeader(questID)
    if header then
        action.clickButton = header
    else
        action.run = function()
            local mapID = GetQuestUiMapID(questID)
            C_Map.OpenWorldMap(mapID and mapID > 0 and mapID or nil)
        end
    end
    return action
end

local function TrackAction(questID)
    local tracked = C_QuestLog.GetQuestWatchType(questID) ~= nil
    return {
        id = "track",
        title = ns.L[tracked and "interface.palette.actions.untrack" or "interface.palette.actions.track"],
        keepOpen = true,
        run = function()
            ns:ShieldObjectiveTracker(function()
                if C_QuestLog.GetQuestWatchType(questID) then
                    C_QuestLog.RemoveQuestWatch(questID)
                else
                    C_QuestLog.AddQuestWatch(questID)
                end
            end)
        end,
    }
end

-- Each quest's description and objectives, folded, read once (they don't
-- change; not kept while the client has no text for it yet): { [questID] =
-- { description, objectives } }.
local texts = {}

-- What a quest is found by besides its title (ns:ScoreSearchWithAliases):
-- its description, its objectives and their lines, folded; and its
-- objectives' lines as written, in the same order after the first two.
local function GetAliases(logIndex, questID)
    local text = texts[questID]
    if not text then
        local description, objectives = GetQuestLogQuestText(logIndex)
        text = { ns:FoldSearchText(description or ""), ns:FoldSearchText(objectives or "") }
        if text[1] ~= "" or text[2] ~= "" then
            texts[questID] = text
        end
    end
    local aliases, lines = { text[1], text[2] }, {}
    for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
        if objective.text and objective.text ~= "" then
            table.insert(aliases, ns:FoldSearchText(objective.text))
            table.insert(lines, objective.text)
        end
    end
    return aliases, lines
end

-- The first objective's line `prepared` finds, as written; nil for none.
local function MatchingLine(prepared, aliases, lines)
    for index, line in ipairs(lines) do
        if ns:ScoreSearch(prepared, aliases[index + 2], false) > 0 then
            return line
        end
    end
end

local function Result(info, header, score)
    local questID = info.questID
    local complete = C_QuestLog.IsComplete(questID) == true
    local level = info.level and info.level > 0 and info.level or nil
    return {
        id = questID,
        title = info.title,
        titleColor = NORMAL_FONT_COLOR,
        subtitle = header,
        markTexture = IN_LOG_MARK,
        markDesaturated = not complete,
        value = level and tostring(level),
        valueColor = level and GetQuestDifficultyColor(level),
        note = complete and ns.L["interface.palette.quests.complete"] or nil,
        noteColor = GREEN_FONT_COLOR,
        score = score,
        subject = { kind = "quest", id = questID, link = GetQuestLink(questID) },
        GetActions = function()
            return { OpenAction(questID), TrackAction(questID) }
        end,
    }
end

-- The quests in the log matching folded `query` (every one for ""), in the
-- log's order.
function Quests:Search(query)
    local found = {}
    local header
    local prepared = query ~= "" and ns:PrepareSearch(query)
    for index = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(index)
        if info and info.isHeader then
            header = info.title
        elseif info and info.questID and info.title and not info.isHidden then
            local score, line = 0, nil
            if prepared then
                local name = ns:FoldSearchText(info.title)
                local aliases, lines = GetAliases(index, info.questID)
                score = ns:ScoreSearchWithAliases(prepared, name, aliases, true)
                -- Found by its text alone: an objective's line says why.
                if score > 0 and ns:ScoreSearch(prepared, name, true) == 0 then
                    line = MatchingLine(prepared, aliases, lines)
                end
            end
            if not prepared or score > 0 then
                table.insert(found, Result(info, line or header, score))
            end
        end
    end
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "quests",
    order = 30,
    prefix = "!",
    Search = function(query)
        return Quests:Search(query)
    end,
})

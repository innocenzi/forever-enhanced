-- The Quests plugin: the quests in the player's quest log, each with the
-- gossip window's question mark (grey until its objectives are complete,
-- gold then, as the encyclopedia marks a quest in the log), its zone (the
-- log's header it is under) as its grey line, and its level on the right,
-- colored by difficulty, "Complete" under it once it is. After its prefix
-- alone, every quest in the log's order; in every search, those matching.
--
-- Enter opens it in the quest log: the objective tracker's header of the
-- quest clicked through the palette's secure button (Blizzard's code then
-- runs from the key press, untainted, as a click on the tracker), or, when
-- the tracker doesn't show it, the map of its zone (C_Map.OpenWorldMap from
-- the key press). Its other actions: track or untrack it (kept away from the
-- tracker, ns:ShieldObjectiveTracker), and what other features add to
-- quests (Link in chat, Open in encyclopedia).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Quests = {}
Palette.Quests = Quests

-- A quest in the log, as the gossip window marks a quest to turn in.
local IN_LOG_MARK = "Interface\\GossipFrame\\ActiveQuestIcon"

-- The tracker's header of the quest, while it shows it.
local function TrackerHeader(questID)
    for _, tracker in ipairs({ QuestObjectiveTracker, CampaignQuestObjectiveTracker }) do
        local block = tracker:GetExistingBlock(questID)
        local header = block and block.HeaderButton
        if header and header:IsVisible() then
            return header
        end
    end
    return nil
end

local function OpenAction(questID)
    local action = { id = "open", title = ns.L["interface.palette.actions.questLog"] }
    local header = TrackerHeader(questID)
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

-- The quests in the log matching folded `query` (every one for "", in the
-- log's order), the best first, then the log's order.
function Quests:Search(query)
    local found, scores, order = {}, {}, {}
    local header
    local prepared = query ~= "" and ns:PrepareSearch(query)
    for index = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(index)
        if info and info.isHeader then
            header = info.title
        elseif info and info.questID and info.title and not info.isHidden then
            local score = prepared and ns:ScoreSearch(prepared, ns:FoldSearchText(info.title), true) or 0
            if not prepared or score > 0 then
                local result = Result(info, header, score)
                scores[result], order[result] = score, index
                table.insert(found, result)
            end
        end
    end
    table.sort(found, function(a, b)
        if scores[a] ~= scores[b] then
            return scores[a] > scores[b]
        end
        return order[a] < order[b]
    end)
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "quests",
    order = 30,
    prefix = "!",
    Search = function(query, context)
        if query == "" and context.root then
            return {}
        end
        return Quests:Search(query)
    end,
})

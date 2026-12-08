-- The command palette's Encyclopedia plugin (core/palette.lua): the
-- encyclopedia's best entries for the typed text, drawn as the Encyclopedia
-- tab lists them (icon, name in its color, grey line, level); Enter opens the
-- window on one. After its prefix alone: the entries viewed lately, as the
-- tab lists them before a search. After its prefix ("?" by default) only; in every search
-- too if the player wants. The search index starts building the first time
-- the plugin searches after the palette opened, the palette saying it's
-- loading until it's built.
--
-- Other plugins' items, quests, spells, NPCs and objects (bag items, the quest
-- log's quests, the spellbook's spells, Nearby's NPCs and mailboxes) get Open
-- in encyclopedia among their actions. Other features' plugins list NPCs
-- the way this one does with Encyclopedia:GetNPCResults (combat.targeting).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local MAX_ENTRIES = 30
-- NPCs spawning this close to the player (yards, about two minutes' run) are
-- listed first by GetNPCResults.
local NEARBY_YARDS = 1000
-- Open in encyclopedia, added to other plugins' items, quests, spells, NPCs
-- and objects below: an entry's own Enter stands for it (the same id), so it
-- isn't listed twice.
local OPEN_ACTION = Encyclopedia:GetLocaleKey("actions.open")

local function OpenAction(kind, id, ids)
    return {
        id = OPEN_ACTION,
        title = ns.L["interface.encyclopedia.open"],
        run = function()
            Encyclopedia:Open(kind, id, ids)
        end,
    }
end

-- It draws itself (Draw): its subtitle, icon and portrait are only what the
-- palette's list of hidden results shows it with (what kind of entry it is,
-- its kind's icon when it has none of its own, an NPC's face).
local function Result(entry, record)
    return {
        id = entry.kind .. "." .. entry.id,
        title = record.name,
        subtitle = Encyclopedia.Kinds:GetName(entry.kind),
        icon = record.icon or Encyclopedia.Kinds:Get(entry.kind).icon,
        portrait = record.displayID,
        score = entry.score,
        subject = { kind = entry.kind, id = entry.id, name = record.name },
        actions = { OpenAction(entry.kind, entry.id, entry.ids) },
        Draw = function(row)
            Encyclopedia.SearchTab:DrawRow(row, entry)
        end,
        OnEnter = function(row)
            Encyclopedia.Describe:SetEntryTooltip(row, entry.kind, entry.id)
        end,
    }
end

ns:AddPalettePlugin(Encyclopedia, {
    id = "encyclopedia",
    order = 20,
    prefix = "?",
    root = false,
    Prepare = function()
        Encyclopedia.Index:Build()
    end,
    Search = function(query)
        if query == "" then
            local found = {}
            for _, entry in ipairs(Encyclopedia.SearchTab:GetRecentEntries()) do
                local record = Encyclopedia.Sources:Get(entry.kind, entry.id)
                if record and record.name then
                    table.insert(found, Result(entry, record))
                end
            end
            return found
        end
        if not Encyclopedia.Index:IsReady() then
            return nil
        end
        local entries = Encyclopedia.Index:Search(query)
        if not entries then
            return nil -- searching over frames (OnSearched below)
        end
        local found = {}
        for index = 1, math.min(#entries, MAX_ENTRIES) do
            local entry = entries[index]
            local record = Encyclopedia.Sources:Get(entry.kind, entry.id)
            if record and record.name then
                table.insert(found, Result(entry, record))
            end
        end
        return found
    end,
})

-- Of the index's NPCs (Index:Search's, best first), those spawning within
-- NEARBY_YARDS of the player first, nearest first, then the others as they
-- were; as they were without a position (inside an instance). A new list:
-- the index's results are kept for later searches.
local function NearestFirst(entries)
    local position = ns:GetPlayerWorldPosition()
    if not position then
        return entries
    end
    local radius = NEARBY_YARDS * NEARBY_YARDS
    local nearby, others, distances, places = {}, {}, {}, {}
    for index, entry in ipairs(entries) do
        local record = Encyclopedia.Sources:GetGroup(entry.kind, entry.ids or { entry.id })
        local distance = record and Encyclopedia.Places:GetNearestSpawn(record, position)
        if distance and distance <= radius then
            distances[entry], places[entry] = distance, index
            nearby[#nearby + 1] = entry
        else
            others[#others + 1] = entry
        end
    end
    table.sort(nearby, function(a, b)
        if distances[a] ~= distances[b] then
            return distances[a] < distances[b]
        end
        return places[a] < places[b]
    end)
    for _, entry in ipairs(others) do
        nearby[#nearby + 1] = entry
    end
    return nearby
end

-- For other features' plugins (combat.targeting): the NPCs whose names match
-- `text`, at most `limit`, as this plugin lists them (drawn as the
-- Encyclopedia tab lists them, the NPC's name in their subject): those
-- spawning near the player first, nearest first, then the best matches
-- (NearestFirst); nil while the index builds (this starts it) or the search
-- goes on over frames: the palette searches again once it's done. None while
-- the feature is off.
function Encyclopedia:GetNPCResults(text, limit)
    if not self:IsActive() then
        return {}
    end
    if not self.Index:IsReady() then
        self.Index:Build()
        return nil
    end
    local entries = self.Index:Search(text, "npc")
    if not entries then
        return nil
    end
    entries = NearestFirst(entries)
    local found = {}
    for index = 1, math.min(#entries, limit) do
        local entry = entries[index]
        local record = self.Sources:Get(entry.kind, entry.id)
        if record and record.name then
            table.insert(found, Result(entry, record))
        end
    end
    return found
end

-- Built, or a search done over frames: the palette lists what it finds.
local function Refresh()
    if Encyclopedia:IsActive() then
        ns:RefreshPalettePlugins()
    end
end
Encyclopedia.Index:OnReady(Refresh)
Encyclopedia.Index:OnSearched(Refresh)

-- Open in encyclopedia, among the actions of other plugins' items, quests and
-- spells (one our database doesn't list still has the client's page: its
-- name, rank and what it does), NPCs and objects (Nearby's trainers and
-- mailboxes, all from our database).
ns:AddPaletteAction(Encyclopedia, {
    id = "open",
    order = 30,
    text = "interface.encyclopedia.open",
    kinds = { item = true, quest = true, spell = true, npc = true, object = true },
    IsShown = function(subject)
        return type(subject.id) == "number"
    end,
    run = function(subject)
        Encyclopedia:Open(subject.kind, subject.id)
    end,
})

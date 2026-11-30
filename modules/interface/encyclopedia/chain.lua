-- A quest's chain, for its page (details.lua): the quests before it and after
-- it, step by step, from the first to the last.
--
-- The chain is walked for a faction and classes (the lens): the player's, or
-- the quest's own when the player can't take it, so that another faction's or
-- class's chain reads whole. Quests outside the lens are skipped: the other
-- faction's, other classes' (variants of one quest, class quests a quest opens).
-- Back, a step is what the one after it needs (previous, previousAny); forward,
-- what the one before it opens (unlocks). A step's quests sharing a name (the
-- same quest for each faction or class) are one, its row the variant the
-- player has in the quest log, else completed, else the lowest ID. A step of
-- several quests is a group: all of them needed (the quest after them lists
-- them in previous) or one of them (previousAny). The walk goes on past a group
-- whose quests each come from the same quest (back) or each lead to the same
-- one (forward), and stops on it otherwise; a group needed by a group stops it
-- too. Forward, a quest opening several follows its next, the chain's own;
-- without one, they are what the chain leads to, after its last step. Any
-- quest met twice ends the walk (hand-made data could loop).
--
-- Each step reads its quests' records (a lookup each in the QUESTS text): the
-- longest chains read about 60. The walk of the last quest asked for is kept,
-- its variants picked again each time (the player's progress changes them).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Chain = {}
Encyclopedia.Chain = Chain

-- Steps walked each way at most.
local MAX_STEPS = 50

local function Record(id)
    return Encyclopedia.Sources:Get("quest", id)
end

-- Lens ---------------------------------------------------------------------------------

local function PlayerClassBit()
    local _, _, classID = UnitClass("player")
    return classID and 2 ^ (classID - 1) or 0
end

-- The faction ("A", "H", or nil for any) and classes (a mask, 0 for any) the
-- chain of `record` is walked for.
local function LensOf(record)
    local faction = UnitFactionGroup("player")
    local lens = {
        side = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil,
        classes = PlayerClassBit(),
    }
    if (record.side == "A" or record.side == "H") and record.side ~= lens.side then
        lens.side = record.side
    end
    local mask = record.classMask
    if mask and mask ~= 0 and bit.band(mask, lens.classes) == 0 then
        lens.classes = mask
    end
    return lens
end

local function Fits(record, lens)
    local side = record.side
    if lens.side and (side == "A" or side == "H") and side ~= lens.side then
        return false
    end
    local mask = record.classMask
    return not mask or mask == 0 or lens.classes == 0 or bit.band(mask, lens.classes) ~= 0
end

-- Walking ------------------------------------------------------------------------------
-- A step: { entries = { { ids, name, level }, ... } (one per name, by level
-- then name), group = "all" | "any" | nil }.

local function Contains(links, ids)
    for _, link in ipairs(links or {}) do
        for _, id in ipairs(ids) do
            if link.id == id then
                return true
            end
        end
    end
    return false
end

-- Every quest ID of a step.
local function IDs(step)
    local ids = {}
    for _, entry in ipairs(step.entries) do
        for _, id in ipairs(entry.ids) do
            ids[#ids + 1] = id
        end
    end
    return ids
end

-- The quests the step's quests link to in `sections` that fit the lens, one
-- entry per name.
local function Linked(step, sections, lens)
    local byName, entries, seen = {}, {}, {}
    for _, id in ipairs(IDs(step)) do
        local record = Record(id)
        for _, section in ipairs(sections) do
            for _, link in ipairs(record and record.links[section] or {}) do
                local linked = not seen[link.id] and Record(link.id)
                seen[link.id] = true
                if linked and Fits(linked, lens) then
                    local name = linked.name or ("#" .. link.id)
                    local entry = byName[name]
                    if not entry then
                        entry = { ids = {}, name = name, level = linked.level or 0 }
                        byName[name] = entry
                        entries[#entries + 1] = entry
                    end
                    table.insert(entry.ids, link.id)
                end
            end
        end
    end
    for _, entry in ipairs(entries) do
        table.sort(entry.ids)
    end
    table.sort(entries, function(a, b)
        if a.level ~= b.level then
            return a.level < b.level
        elseif a.name ~= b.name then
            return a.name < b.name
        end
        return a.ids[1] < b.ids[1]
    end)
    return entries
end

local BACK = { "previous", "previousAny" }
local FORWARD = { "unlocks" }

-- Whether any of the entries' quests was met before; else marks them met.
local function MeetAll(entries, met)
    for _, entry in ipairs(entries) do
        for _, id in ipairs(entry.ids) do
            if met[id] then
                return false
            end
        end
    end
    for _, entry in ipairs(entries) do
        for _, id in ipairs(entry.ids) do
            met[id] = true
        end
    end
    return true
end

-- A group's kind, by how `needer` (the record of the quest after it) lists it.
local function GroupKind(needer, entries)
    local ids = IDs({ entries = entries })
    return needer and Contains(needer.links.previous, ids) and "all" or "any"
end

-- What every one of the entries links to in `sections`, when it is the
-- same for all of them: {} (nothing) or { entry } (one quest); else nil.
local function Shared(entries, sections, lens)
    local shared, name
    for _, entry in ipairs(entries) do
        local linked = Linked({ entries = { entry } }, sections, lens)
        local linkedName = linked[1] and linked[1].name or false
        if #linked > 1 or (shared and linkedName ~= name) then
            return nil
        end
        shared, name = shared or linked, linkedName
    end
    return shared
end

local function WalkBack(steps, met, lens)
    local current = steps[1]
    for _ = 1, MAX_STEPS do
        local entries = Linked(current, BACK, lens)
        if #entries == 0 or (#entries > 1 and #current.entries > 1) or not MeetAll(entries, met) then
            return
        end
        local step = { entries = entries }
        table.insert(steps, 1, step)
        if #entries > 1 then
            step.group = GroupKind(Record(current.entries[1].ids[1]), entries)
            -- Past a group only when its quests all come from one.
            local from = Shared(entries, BACK, lens)
            if not from or #from ~= 1 then
                return
            end
        end
        current = step
    end
end

-- The entry among `entries` holding the next of the step's quest, if any.
local function NextEntry(step, entries)
    if #step.entries ~= 1 then
        return nil
    end
    for _, id in ipairs(step.entries[1].ids) do
        local record = Record(id)
        for _, link in ipairs(record and record.links["next"] or {}) do
            for _, entry in ipairs(entries) do
                if Contains({ link }, entry.ids) then
                    return entry
                end
            end
        end
    end
end

-- Returns what the chain leads to past its last step, if anything.
local function WalkForward(steps, met, lens)
    local current = steps[#steps]
    for _ = 1, MAX_STEPS do
        local entries = Linked(current, FORWARD, lens)
        if #entries > 1 then
            local main = NextEntry(current, entries)
            entries = main and { main } or entries
        end
        if #entries == 0 then
            return nil
        end
        local step = { entries = entries }
        if #entries > 1 then
            -- A group only when its quests all lead to one, the walk going on with it.
            local after = #current.entries == 1 and Shared(entries, FORWARD, lens)
            if not after or #after ~= 1 then
                return entries
            end
            step.group = GroupKind(Record(after[1].ids[1]), entries)
        end
        if not MeetAll(entries, met) then
            return nil
        end
        steps[#steps + 1] = step
        current = step
    end
end

-- Walks of the last quest asked for:{ id, side, classes, data (the QUESTS
-- text walked), steps, leadsTo, position }.
local last

local function Walk(record)
    local lens = LensOf(record)
    local data = Encyclopedia.Data.QUESTS
    if
        last
        and last.id == record.id
        and last.side == lens.side
        and last.classes == lens.classes
        and last.data == data
    then
        return last
    end
    local own = { entries = { { ids = { record.id } } } }
    local steps, met = { own }, { [record.id] = true }
    WalkBack(steps, met, lens)
    local leadsTo = WalkForward(steps, met, lens)
    local position
    for index, step in ipairs(steps) do
        if step == own then
            position = index
        end
    end
    last = {
        id = record.id,
        side = lens.side,
        classes = lens.classes,
        data = data,
        steps = steps,
        leadsTo = leadsTo,
        position = position,
    }
    return last
end

-- Queries ------------------------------------------------------------------------------

-- The variant a row stands for: the one in the quest log, else completed,
-- else the lowest ID.
local function Pick(ids)
    local completed
    for _, id in ipairs(ids) do
        local state = Encyclopedia.Progress:GetQuestState(id)
        if state == "inLog" then
            return id
        end
        completed = completed or (state == "completed" and id) or nil
    end
    return completed or ids[1]
end

local function Picked(entries)
    local quests = {}
    for _, entry in ipairs(entries) do
        quests[#quests + 1] = Pick(entry.ids)
    end
    return quests
end

-- The chain of a quest's record, or nil when it has none: { steps = { {
-- quests = { questID, ... }, group = "all" | "any" | nil }, ... }, position
-- (the step holding the quest), leadsTo = { questID, ... } or nil (quests
-- the last step opens, by level then name) }.
function Chain:Get(record)
    if not record or record.kind ~= "quest" then
        return nil
    end
    local walked = Walk(record)
    if #walked.steps < 2 and not walked.leadsTo then
        return nil
    end
    local steps = {}
    for index, step in ipairs(walked.steps) do
        steps[index] = { quests = Picked(step.entries), group = step.group }
    end
    return {
        steps = steps,
        position = walked.position,
        leadsTo = walked.leadsTo and Picked(walked.leadsTo),
    }
end

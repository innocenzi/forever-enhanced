-- The search index: every entry the sources name, folded (core/search.lua),
-- built on first use over frames (BATCH names a frame, from a coroutine) and
-- kept until the feature goes off or the sources change.
--
-- An entry matches by its name, or by its alias (an NPC's subname) just
-- below, from a prefix down to the text held anywhere (letters in order
-- aside: over tens of thousands of names they find too much). A search that
-- extends the previous one ("vanc" after "van") only looks through what that
-- one found. Results: the best MAX_RESULTS, by match, then kind, then the
-- entries of the other faction only (its quests) after the player's, then
-- the shortest name.
--
-- Entries of a grouped kind (NPCs, objects, spells: Kinds) sharing a name
-- (and the group a source gives, a spell's skill line) are one result, every
-- ID of the name in it: thirty "Cooking Fire", six "Scarlet Priest" or eleven
-- ranks of Frostbolt read as one entry.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Index = {}
Encyclopedia.Index = Index

local BATCH = 500
local MAX_RESULTS = 200
local CODE_SLOTS = Encyclopedia.Kinds.CODE_SLOTS

-- Parallel arrays, one slot per entry: kind code, ID, folded name, folded
-- alias (false: none), and the side it is only for ("A", "H"; false: both).
local codes, ids, names, aliases, sides = {}, {}, {}, {}, {}
local slots = {} -- [EntryKey] = slot
-- Grouped kinds: [code][folded name, and group] = the slot of the name;
-- [slot] = every ID of the name, in the order found (nil: one).
local byName, groups = {}, {}
local state = "idle" -- "building", "ready"
local worker, driver
local readyCallbacks = {}
-- The previous search: its folded text, kind and matching slots.
local last

-- An entry's key, one number for its kind and ID.
local function EntryKey(code, id)
    return id * CODE_SLOTS + code
end

-- Adds an entry a source names (none for a call only pacing the build); the
-- first name given stays.
local function Add(kind, id, name, alias, group, side)
    if state == "idle" or not name or name == "" then
        return
    end
    local kindInfo = Encyclopedia.Kinds:Get(kind)
    local code = kindInfo.code
    local key = EntryKey(code, id)
    if slots[key] then
        return
    end
    local folded = ns:FoldSearchText(name)
    local groupKey = group and (folded .. "\n" .. group) or folded
    local named = kindInfo.grouped and byName[code] and byName[code][groupKey]
    if named then
        groups[named] = groups[named] or { ids[named] }
        table.insert(groups[named], id)
        slots[key] = named
        return
    end
    local slot = #codes + 1
    codes[slot], ids[slot] = code, id
    names[slot] = folded
    aliases[slot] = alias and alias ~= "" and ns:FoldSearchText(alias) or false
    sides[slot] = side or false
    slots[key] = slot
    if kindInfo.grouped then
        byName[code] = byName[code] or {}
        byName[code][groupKey] = slot
    end
    last = nil
end

local function Build()
    local count = 0
    for _, kind in ipairs(Encyclopedia.Kinds:List()) do
        for _, source in ipairs(Encyclopedia.Sources:List(kind.id)) do
            if source.ForEachName then
                source:ForEachName(kind.id, function(id, name, alias, group, side)
                    Add(kind.id, id, name, alias, group, side)
                    count = count + 1
                    if count % BATCH == 0 then
                        coroutine.yield()
                    end
                end)
            end
        end
    end
end

local function Finish()
    state = "ready"
    worker = nil
    driver:Hide()
    last = nil
    for _, callback in ipairs(readyCallbacks) do
        securecallfunction(callback)
    end
end

local function Step()
    local ok, err = coroutine.resume(worker)
    if not ok then
        geterrorhandler()(err)
        Finish()
    elseif coroutine.status(worker) == "dead" then
        Finish()
    end
end

-- Starts building the index, if it isn't built or building.
function Index:Build()
    if state ~= "idle" then
        return
    end
    state = "building"
    worker = coroutine.create(Build)
    driver:Show()
end

function Index:IsReady()
    return state == "ready"
end

function Index:IsBuilding()
    return state == "building"
end

-- callback(): the index is built (searches find everything).
function Index:OnReady(callback)
    table.insert(readyCallbacks, callback)
end

-- Forgets everything, a build included: the next use builds it again.
function Index:Reset()
    state = "idle"
    worker = nil
    if driver then
        driver:Hide()
    end
    codes, ids, names, aliases, sides, slots = {}, {}, {}, {}, {}, {}
    byName, groups = {}, {}
    last = nil
end

-- The side of the other faction than the player's ("A", "H"), for the search
-- running; nil for neither.
local otherSide

local function CompareSlots(a, b)
    if codes[a] ~= codes[b] then
        return Encyclopedia.Kinds:FromCode(codes[a]).order < Encyclopedia.Kinds:FromCode(codes[b]).order
    end
    local aOther, bOther = sides[a] == otherSide, sides[b] == otherSide
    if aOther ~= bOther then
        return bOther
    end
    if #names[a] ~= #names[b] then
        return #names[a] < #names[b]
    end
    if names[a] ~= names[b] then
        return names[a] < names[b]
    end
    return ids[a] < ids[b]
end

-- The entries matching `text` (of `kind` only, if given), best first:
-- { { kind, id, ids, score }, ... } (at most MAX_RESULTS; ids: every ID of
-- a grouped name, nil for one; score: how well it matches, ns:ScoreSearch),
-- and how many match in all.
function Index:Search(text, kind)
    local query = ns:FoldSearchText(text)
    if query == "" then
        return {}, 0
    end
    local code = kind and Encyclopedia.Kinds:Get(kind).code
    local prepared = ns:PrepareSearch(query)
    otherSide = Encyclopedia.Describe:GetOtherSide()

    -- What to look through: what the previous search found, if this one extends it.
    local candidates
    if last and last.code == code and query:sub(1, #last.query) == last.query then
        candidates = last.slots
    end

    local matching, byScore = {}, {}
    local function Consider(slot)
        if code and codes[slot] ~= code then
            return
        end
        local score = ns:ScoreSearchWithAliases(prepared, names[slot], aliases[slot] or nil, false)
        if score > 0 then
            table.insert(matching, slot)
            local bucket = byScore[score]
            if not bucket then
                bucket = {}
                byScore[score] = bucket
            end
            table.insert(bucket, slot)
        end
    end
    if candidates then
        for _, slot in ipairs(candidates) do
            Consider(slot)
        end
    else
        for slot = 1, #codes do
            Consider(slot)
        end
    end
    last = { query = query, code = code, slots = matching }

    -- The best buckets first, each sorted only if it is reached.
    local scores = {}
    for score in pairs(byScore) do
        table.insert(scores, score)
    end
    table.sort(scores, function(a, b)
        return a > b
    end)
    local results = {}
    for _, score in ipairs(scores) do
        local bucket = byScore[score]
        table.sort(bucket, CompareSlots)
        for _, slot in ipairs(bucket) do
            if #results == MAX_RESULTS then
                return results, #matching
            end
            table.insert(results, {
                kind = Encyclopedia.Kinds:FromCode(codes[slot]).id,
                id = ids[slot],
                ids = groups[slot],
                score = score,
            })
        end
    end
    return results, #matching
end

driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", Step)

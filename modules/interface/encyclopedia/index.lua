-- The search index: every entry the sources name, folded (core/search.lua),
-- built on first use over frames and kept until the feature goes off or the
-- sources change.
--
-- An entry matches by its name, or by its alias (an NPC's subname) just
-- below, from a prefix down to the text held anywhere (letters in order
-- aside: over tens of thousands of names they find too much); one whose
-- keyword is typed (a dungeon's, ns:MatchesKeyword) before them all. Results: the
-- best MAX_RESULTS, by match, then kind, then the entries of the other
-- faction only (its quests) after the player's, then the shortest name.
--
-- Entries of a grouped kind (NPCs, objects, spells: Kinds) sharing a name
-- (and the group a source gives, a spell's skill line) are one result, every
-- ID of the name in it: thirty "Cooking Fire", six "Scarlet Priest" or eleven
-- ranks of Frostbolt read as one entry.
--
-- Nothing freezes a frame: the build (a coroutine) yields once it has used
-- its share of a frame (ns:CreateFrameBudget, core/pacing.lua), whatever the
-- sources do between names. A search runs its first share at once and,
-- when it looks through too much for one frame (a single letter matches
-- most of the index), goes on over the next frames: Search returns nil until
-- it's done, then the OnSearched callbacks run (search again: it's cached).
-- The last few searches are kept (backspacing finds them at once), and a
-- search extending a kept one ("vanc" after "van") only looks through what
-- that one found.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Index = {}
Encyclopedia.Index = Index

local MAX_RESULTS = 200
-- How many finished searches are kept.
local KEPT_SEARCHES = 8
local CODE_SLOTS = Encyclopedia.Kinds.CODE_SLOTS

-- Parallel arrays, one slot per entry: kind code, ID, folded name, folded
-- alias (false: none), and the side it is only for ("A", "H"; false: both).
local codes, ids, names, aliases, sides = {}, {}, {}, {}, {}
local slots = {} -- [EntryKey] = slot
-- The few entries with keywords: [slot] = them, and their slots in order.
local keywords, keywordSlots = {}, {}
-- Grouped kinds: [code][folded name, and group] = the slot of the name;
-- [slot] = every ID of the name, in the order found (nil: one).
local byName, groups = {}, {}
-- Each kind's place among the kinds, by code (results' order).
local kindOrders = {}
local state = "idle" -- "building", "ready"
local worker, driver
local readyCallbacks, searchedCallbacks = {}, {}
-- Bumped by every entry added: searches kept from before are stale.
local generation = 0
-- The finished searches, latest first: { query, code, generation, side
-- (the other faction then: results are ordered by it), slots (matching),
-- results, total }.
local kept = {}
-- The search going on over frames: { query, code, generation, prepared,
-- candidates (nil: every slot), position, matching, byScore }.
local pending

-- An entry's key, one number for its kind and ID.
local function EntryKey(code, id)
    return id * CODE_SLOTS + code
end

-- Adds an entry a source names (none for a call only pacing the build); the
-- first name given stays.
local function Add(kind, id, name, alias, group, side, entryKeywords)
    if state == "idle" or not name or name == "" then
        return
    end
    local kindInfo = Encyclopedia.Kinds:Get(kind)
    local code = kindInfo.code
    local key = EntryKey(code, id)
    if slots[key] then
        return
    end
    generation = generation + 1
    kindOrders[code] = kindInfo.order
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
    if entryKeywords then
        keywords[slot] = entryKeywords
        keywordSlots[#keywordSlots + 1] = slot
    end
    if kindInfo.grouped then
        byName[code] = byName[code] or {}
        byName[code][groupKey] = slot
    end
end

-- Building ------------------------------------------------------------------------

local function Build()
    -- The sources' data first (our database's addon loads, in one go): a
    -- frame of its own, the names read from the next one on.
    for _, kind in ipairs(Encyclopedia.Kinds:List()) do
        Encyclopedia.Sources:List(kind.id)
    end
    coroutine.yield()
    local budget = ns:CreateFrameBudget()
    -- Every name given, and every call only pacing the build (a source's
    -- slow step): a yield past the frame's share.
    local function OnName(kind, ...)
        Add(kind, ...)
        if budget:Spent() then
            coroutine.yield()
            budget:Start()
        end
    end
    for _, kind in ipairs(Encyclopedia.Kinds:List()) do
        for _, source in ipairs(Encyclopedia.Sources:List(kind.id)) do
            if source.ForEachName then
                source:ForEachName(kind.id, function(...)
                    OnName(kind.id, ...)
                end)
            end
        end
    end
end

local function Finish()
    state = "ready"
    worker = nil
    for _, callback in ipairs(readyCallbacks) do
        securecallfunction(callback)
    end
end

local function StepBuild()
    local ok, err = coroutine.resume(worker)
    if not ok then
        geterrorhandler()(err)
        Finish()
    elseif coroutine.status(worker) == "dead" then
        Finish()
    end
end

-- Searching -----------------------------------------------------------------------

-- The side of the other faction than the player's ("A", "H"), for the search
-- running; nil for neither.
local otherSide

-- Results' order within a match: their kind, the player's side before the
-- other's, the shortest name, then the name and the ID. The first three make
-- a group's key (GroupKey); names and IDs order a group.
local MAX_NAME_LENGTH = 1000

local function GroupKey(slot)
    local other = sides[slot] == otherSide and 1 or 0
    return (kindOrders[codes[slot]] * 2 + other) * MAX_NAME_LENGTH + math.min(#names[slot], MAX_NAME_LENGTH - 1)
end

local function ByNameThenID(a, b)
    if names[a] ~= names[b] then
        return names[a] < names[b]
    end
    return ids[a] < ids[b]
end

-- Adds the first of `bucket`'s slots, in results' order, to `results` until
-- it holds MAX_RESULTS. A bucket holds thousands for a short query: they are
-- grouped in one pass, and only the groups reached are sorted (a comparator
-- over them all would take a frame's share many times over).
local function AddBest(results, bucket, score)
    local byKey, keys = {}, {}
    for _, slot in ipairs(bucket) do
        local key = GroupKey(slot)
        local group = byKey[key]
        if not group then
            group = {}
            byKey[key] = group
            keys[#keys + 1] = key
        end
        group[#group + 1] = slot
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local group = byKey[key]
        table.sort(group, ByNameThenID)
        for _, slot in ipairs(group) do
            if #results == MAX_RESULTS then
                return
            end
            results[#results + 1] = {
                kind = Encyclopedia.Kinds:FromCode(codes[slot]).id,
                id = ids[slot],
                ids = groups[slot],
                score = score,
            }
        end
    end
end

-- The kept search of `query` and `code` still current, if any.
local function FindKept(query, code)
    local side = Encyclopedia.Describe:GetOtherSide()
    for _, search in ipairs(kept) do
        if
            search.query == query
            and search.code == code
            and search.generation == generation
            and search.side == side
        then
            return search
        end
    end
end

-- What a search of `query` looks through: what the narrowest kept search it
-- extends found ("van" for "vanc"), else every slot (nil).
local function FindCandidates(query, code)
    local best
    for _, search in ipairs(kept) do
        if
            search.code == code
            and search.generation == generation
            and query:sub(1, #search.query) == search.query
            and (not best or #search.query > #best.query)
        then
            best = search
        end
    end
    return best and best.slots
end

-- Looks through the search's candidates from where it stopped, until done
-- (returns true) or past a frame's share.
local function Scan(search)
    local candidates, code, prepared = search.candidates, search.code, search.prepared
    local matching, byScore = search.matching, search.byScore
    local last = candidates and #candidates or #codes
    local budget = ns:CreateFrameBudget()
    -- Keywords first, whatever the candidates: what a shorter search found
    -- doesn't hold an entry found by a keyword alone ("ub" before "ubrs").
    if not search.byKeyword then
        search.byKeyword = {}
        local squeezed = ns:SqueezeSearchText(search.query)
        for _, slot in ipairs(keywordSlots) do
            if (not code or codes[slot] == code) and ns:MatchesKeyword(squeezed, keywords[slot]) then
                search.byKeyword[slot] = true
                matching[#matching + 1] = slot
                local bucket = byScore[ns.SEARCH_MATCH.keyword] or {}
                byScore[ns.SEARCH_MATCH.keyword] = bucket
                bucket[#bucket + 1] = slot
            end
        end
    end
    local byKeyword = search.byKeyword
    for position = search.position, last do
        local slot = candidates and candidates[position] or position
        if byKeyword[slot] then
            -- (already found)
        elseif not code or codes[slot] == code then
            local score = ns:ScoreSearchWithAliases(prepared, names[slot], aliases[slot] or nil, false)
            if score > 0 then
                matching[#matching + 1] = slot
                local bucket = byScore[score]
                if not bucket then
                    bucket = {}
                    byScore[score] = bucket
                end
                bucket[#bucket + 1] = slot
            end
        end
        if budget:Spent() then
            search.position = position + 1
            return false
        end
    end
    return true
end

-- The search's best MAX_RESULTS, kept with it: { { kind, id, ids, score } }.
local function Conclude(search)
    otherSide = Encyclopedia.Describe:GetOtherSide()
    search.side = otherSide
    local scores = {}
    for score in pairs(search.byScore) do
        table.insert(scores, score)
    end
    table.sort(scores, function(a, b)
        return a > b
    end)
    -- The best buckets first, each read only if it is reached.
    local results = {}
    for _, score in ipairs(scores) do
        if #results == MAX_RESULTS then
            break
        end
        AddBest(results, search.byScore[score], score)
    end
    search.results, search.total = results, #search.matching
    search.prepared, search.candidates, search.byScore, search.byKeyword = nil, nil, nil, nil
    table.insert(kept, 1, search)
    kept[KEPT_SEARCHES + 1] = nil
end

local function FinishPending()
    local search = pending
    pending = nil
    Conclude(search)
    for _, callback in ipairs(searchedCallbacks) do
        securecallfunction(callback)
    end
end

-- Driving ---------------------------------------------------------------------------

-- Each frame: the build's share, then the pending search's.
local function OnUpdate()
    if worker then
        StepBuild()
    end
    if pending and pending.generation ~= generation then
        -- The build added entries: looked through again.
        pending = nil
        for _, callback in ipairs(searchedCallbacks) do
            securecallfunction(callback)
        end
    elseif pending and Scan(pending) then
        FinishPending()
    end
    if not worker and not pending then
        driver:Hide()
    end
end

-- Public ------------------------------------------------------------------------------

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

-- callback(): a search that went on over frames is done (Search finds it).
function Index:OnSearched(callback)
    table.insert(searchedCallbacks, callback)
end

-- Forgets everything, a build or a search included: the next use builds it again.
function Index:Reset()
    state = "idle"
    worker, pending = nil, nil
    if driver then
        driver:Hide()
    end
    codes, ids, names, aliases, sides, slots = {}, {}, {}, {}, {}, {}
    keywords, keywordSlots = {}, {}
    byName, groups, kept = {}, {}, {}
    generation = generation + 1
end

-- The entries matching `text` (of `kind` only, if given), best first:
-- { { kind, id, ids, score }, ... } (at most MAX_RESULTS; ids: every ID of
-- a grouped name, nil for one; score: how well it matches, ns:ScoreSearch),
-- and how many match in all; nil while the search goes on over frames
-- (OnSearched says when it's done). Shared: read them, don't change them.
function Index:Search(text, kind)
    local query = ns:FoldSearchText(text)
    if query == "" then
        return {}, 0
    end
    local code = kind and Encyclopedia.Kinds:Get(kind).code
    local found = FindKept(query, code)
    if found then
        return found.results, found.total
    end
    if not (pending and pending.query == query and pending.code == code and pending.generation == generation) then
        pending = {
            query = query,
            code = code,
            generation = generation,
            prepared = ns:PrepareSearch(query),
            candidates = FindCandidates(query, code),
            position = 1,
            matching = {},
            byScore = {},
        }
    end
    -- Its first share now: most searches are done with it.
    if Scan(pending) then
        local search = pending
        pending = nil
        Conclude(search)
        return search.results, search.total
    end
    driver:Show()
    return nil
end

driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", OnUpdate)
